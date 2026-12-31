@testable import AgenticDeveloperHubSDKClaudeAccounts
@testable import AgenticDeveloperHubSDKClaudeAccountsCLI
import AgenticDeveloperHubSDK
import Foundation

/// The account command over the in-process transport and fakes, for the tests
/// of the unattended mark. Each `run` is a new command with a new engine over
/// the same vault, as a later process would be.
struct UnattendedWorld {
    struct Started: Equatable {
        let path: String
        let token: String
        let account: String
        let arguments: [String]
    }

    struct Ran {
        let code: Int32
        let stdout: String
        let stderr: String
        /// The requests sent, in order.
        let requests: [ClaudeAccountsWire.ClaudeAccountRequestDTO]
        let started: [Started]
        /// Every question put to a person.
        let prompts: [String]
        /// The path of the `claude` that would be started.
        let claude: String

        var operations: [ClaudeAccountsWire.ClaudeAccountOperation] { requests.map(\.operation) }
        var output: String { stdout + stderr }
    }

    /// A program with an app, as the host CLI's is: it offers no unattended use.
    static let hosted = ClaudeCommandProgram(
        name: "host claude", shellFunction: "host", commandWords: ["claude"], shellInitVariable: "HOST_SHELL_INIT",
        clearedVariable: "HOST_CLEARED", appName: "Host", accountFingerprintsPath: nil)

    let log: FakeLog
    let vault: FakeVault
    let live: FakeLiveLogin
    let refresher: FakeRefresher
    let lock: FakeLock

    init(_ accounts: [ClaudeSavedAccount], live identity: ClaudeLoginIdentity = ClaudeLoginIdentity()) {
        log = FakeLog()
        vault = FakeVault(accounts, log: log)
        live = FakeLiveLogin(
            identity: identity,
            // Nobody named is nobody logged in, unless a test says otherwise.
            credential: identity.isEmpty
                ? nil : ClaudeOAuthCredential(accessToken: "live-access", refreshToken: "live-refresh"),
            accountBlock: "live-block", log: log)
        refresher = FakeRefresher(log: log)
        lock = FakeLock(log: log)
    }

    var engine: ClaudeAccountEngine {
        FakeAccounts.engine(
            vault: vault, live: live, refresher: refresher, lock: lock, lockTimeout: .milliseconds(200))
    }

    var transport: ClaudeInProcessTransport {
        ClaudeInProcessTransport(engine: engine, program: .claudeAccounts, send: StandInProbe().send)
    }

    /// The mark of one record, as stored.
    func isMarked(_ itemKey: String) -> Bool? { vault.account(itemKey)?.unattended }

    /// The records written since the world was made, in order.
    var writes: [String] { log.all.filter { $0.hasPrefix("write") || $0.hasPrefix("delete") } }

    func run(
        _ arguments: [String], atTerminal: Bool = true, program: ClaudeCommandProgram = .claudeAccounts,
        pinnedToken: String? = nil, passes: Bool = true, saysYes: Bool = false, terminalLogin: String = "",
        beforeToken: (@Sendable () async -> Void)? = nil
    ) async throws -> Ran {
        let out = FakeLog(), err = FakeLog()
        let claude = try StandInClaude.one(passes: passes)
        let recorder = RecordingTransport(transport, beforeToken: beforeToken)
        let person = Person(hasControllingTerminal: atTerminal, pinnedToken: pinnedToken, saysYes: saysYes,
            machineLogin: terminalLogin)
        let code = await ClaudeCommandRun.run(
            arguments: arguments, program: program, transport: recorder, terminal: person,
            stdout: ClaudeOutput { out.append($0) }, stderr: ClaudeOutput { err.append($0) },
            now: { FakeAccounts.now }, programCheck: claude.check)
        return Ran(
            code: code, stdout: out.all.joined(), stderr: err.all.joined(), requests: recorder.requests,
            started: person.started, prompts: person.prompts, claude: claude.path)
    }

    /// `list --json` from a new run: each row's `unattended`, by item key.
    func listed() async throws -> [String: Bool] {
        let ran = try await run(["list", "--json"])
        let rows = try JSONSerialization.jsonObject(with: Data(ran.stdout.utf8)) as? [[String: Any]] ?? []
        // A row without the key is left out, so a comparison with every row fails.
        return Dictionary(uniqueKeysWithValues: rows.compactMap { row in
            guard let key = row["item_key"] as? String ?? row["itemKey"] as? String,
                  let mark = row["unattended"] as? Bool else { return nil }
            return (key, mark)
        })
    }
}

/// The in-process transport, with every request written down.
private final class RecordingTransport: ClaudeAccountsTransport, @unchecked Sendable {
    private let base: ClaudeInProcessTransport
    private let beforeToken: (@Sendable () async -> Void)?
    private let lock = NSLock()
    private var sent: [ClaudeAccountsWire.ClaudeAccountRequestDTO] = []
    var requests: [ClaudeAccountsWire.ClaudeAccountRequestDTO] { lock.withLock { sent } }

    init(_ base: ClaudeInProcessTransport, beforeToken: (@Sendable () async -> Void)?) {
        self.base = base
        self.beforeToken = beforeToken
    }

    func send(
        _ request: ClaudeAccountsWire.ClaudeAccountRequestDTO
    ) async -> Result<ClaudeAccountsWire.ClaudeAccountResponseDTO, ClaudeAccountsTransportError> {
        lock.withLock { sent.append(request) }
        if request.operation == .token { await beforeToken?() }
        return await base.send(request)
    }

    /// Asked apart from a usage request, as the command does, so it measures nothing.
    func accountStates()
        async -> Result<ClaudeAccountsWire.ClaudeAccountResponseDTO, ClaudeAccountsTransportError> {
        await base.accountStates()
    }

    func owner(ofToken token: String) async -> ClaudeTokenOwner { await base.owner(ofToken: token) }

    func machineLoginIdentity() async throws -> ClaudeLoginIdentity { try await base.machineLoginIdentity() }

    func setUnattended(
        _ marked: Bool, account: String
    ) async -> Result<ClaudeAccountsWire.ClaudeAccountResponseDTO, ClaudeAccountsTransportError> {
        await base.setUnattended(marked, account: account)
    }
}

/// Someone who answers no to every question unless `saysYes`, or nobody at all.
private final class Person: ClaudeTerminal, @unchecked Sendable {
    let hasControllingTerminal: Bool
    let pinnedToken: String?
    private let lock = NSLock()
    private var starts: [UnattendedWorld.Started] = []
    private var asked: [String] = []
    var started: [UnattendedWorld.Started] { lock.withLock { starts } }
    var prompts: [String] { lock.withLock { asked } }

    private let saysYes: Bool

    let machineLogin: String

    init(hasControllingTerminal: Bool, pinnedToken: String?, saysYes: Bool, machineLogin: String) {
        self.machineLogin = machineLogin
        self.saysYes = saysYes
        self.hasControllingTerminal = hasControllingTerminal
        self.pinnedToken = pinnedToken
    }

    var stdinIsTTY: Bool { hasControllingTerminal }
    var stdoutIsTTY: Bool { false }
    var hasShellWrapper: Bool { false }
    func accountName(forToken token: String) -> String { "" }
    func readLine(prompt: String) -> String? { ask(prompt); return nil }
    func confirm(prompt: String) -> Bool { ask(prompt); return saysYes }
    func readSecret(prompt: String) -> String? { ask(prompt); return nil }
    func readStdin() -> String { ask("stdin"); return "" }
    func execClaude(path: String, token: String, account: String, arguments: [String]) -> String {
        lock.withLock { starts.append(.init(path: path, token: token, account: account, arguments: arguments)) }
        return "not started in a test"
    }

    private func ask(_ prompt: String) { lock.withLock { asked.append(prompt) } }
}
