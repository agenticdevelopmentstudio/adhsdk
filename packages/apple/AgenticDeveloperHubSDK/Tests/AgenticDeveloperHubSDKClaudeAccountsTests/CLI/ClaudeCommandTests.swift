@testable import AgenticDeveloperHubSDKClaudeAccounts
@testable import AgenticDeveloperHubSDKClaudeAccountsCLI
import AgenticDeveloperHubSDKCore
import Foundation
import XCTest

/// `steno claude` against a scripted daemon and a scripted terminal: name
/// resolution, what reaches stdout (the only stream the shell wrapper
/// captures), and which request each subcommand sends.
final class ClaudeCommandTests: XCTestCase {

    /// The program Stenographer's `steno claude` passes the library.
    private static let steno = ClaudeCommandProgram(
        name: "steno claude", shellFunction: "steno", commandWords: ["claude"],
        shellInitVariable: "STENO_SHELL_INIT", clearedVariable: "STENO_CLAUDE_CLEARED",
        appName: "Stenographer", accountFingerprintsPath: AccountFingerprints.defaultPath)

    private let now = Date(timeIntervalSince1970: 1_800_000_000)

    private let accounts = Sessions.ClaudeAccountsDTO(
        tokens: [
            Sessions.ClaudeAccountTokenStatusDTO(
                account: "me@work.example", credentialKind: "oauth", itemKey: "oauth:me@work.example",
                state: .usable, expiresAt: 1_800_003_600),
            Sessions.ClaudeAccountTokenStatusDTO(
                account: "me@work.example", credentialKind: "long-lived", itemKey: "long-lived:me@work.example",
                state: .unknown),
            Sessions.ClaudeAccountTokenStatusDTO(
                account: "me@home.example", credentialKind: "oauth", itemKey: "oauth:me@home.example",
                state: .spent, detail: "logged in elsewhere")
        ],
        quotas: [Sessions.AccountQuotaReadingDTO(
            account: "me@work.example", credentialKind: "oauth", fiveHourPct: 42, fiveHourResetsAt: 1_800_007_200,
            sevenDayPct: 12)],
        measuredAt: 1_799_999_940)

    // MARK: - Resolution

    func testResolutionPrefersExactThenUniqueSubstringThenTheSetupToken() throws {
        let refs = ClaudeAccountsPresentation.refs(from: accounts)
        let work = try ClaudeAccountsPresentation.resolve("work", among: refs).get()
        XCTAssertEqual(work.itemKey, "long-lived:me@work.example")
        let login = try ClaudeAccountsPresentation.resolve("me@work.example", among: refs, kind: .oauth).get()
        XCTAssertEqual(login.itemKey, "oauth:me@work.example")
        XCTAssertThrowsError(try ClaudeAccountsPresentation.resolve("me@", among: refs).get())
        XCTAssertThrowsError(try ClaudeAccountsPresentation.resolve("nobody", among: refs).get())
        XCTAssertThrowsError(try ClaudeAccountsPresentation.resolve("home", among: refs, kind: .longLived).get())
    }

    // MARK: - Commands

    func testUsageMarksThisTerminalAndShowsQuotaAndTokenState() async {
        let terminal = FakeTerminal(pinnedToken: "pinned", names: ["pinned": "me@work.example"])
        let result = await run([], terminal: terminal)
        XCTAssertEqual(result.code, 0)
        XCTAssertTrue(result.stdout.contains("👈 me@work.example"), result.stdout)
        XCTAssertTrue(result.stdout.contains("42% ↻2h0m"), result.stdout)
        XCTAssertTrue(result.stdout.contains("spent — logged in elsewhere"), result.stdout)
    }

    func testUsageMarksTheMachineLoginWhenTheTerminalIsNotPinned() async {
        let result = await run(["usage"], terminal: FakeTerminal(machineLogin: "me@home.example"))
        XCTAssertTrue(result.stdout.contains("🔑 me@home.example"), result.stdout)
    }

    func testUsePrintsOnlyTheTokenForTheWrapperToCapture() async {
        let transport = FakeTransport(accounts: accounts, tokens: ["long-lived:me@work.example": "the-token"])
        let result = await run(["use", "work"], transport: transport, terminal: FakeTerminal(stdoutIsTTY: false))
        XCTAssertEqual(result.code, 0)
        XCTAssertEqual(result.stdout, "the-token\n")
        let tokenRequest = transport.requests.last
        XCTAssertEqual(tokenRequest?.operation, .token)
        XCTAssertEqual(tokenRequest?.minimumLifetime, ClaudeCommand.terminalTokenLifetime)
    }

    func testUseAtATerminalNeverPrintsTheToken() async {
        let transport = FakeTransport(accounts: accounts, tokens: ["long-lived:me@work.example": "the-token"])
        let result = await run(["use", "work"], transport: transport, terminal: FakeTerminal(stdoutIsTTY: true))
        XCTAssertEqual(result.code, 2)
        XCTAssertEqual(result.stdout, "")
        XCTAssertTrue(result.stderr.contains("shell-init"))
        XCTAssertTrue(transport.requests.isEmpty, "no token should be fetched just to be thrown away")
    }

    func testUseWithNoNamePicksFromTheTerminal() async {
        let transport = FakeTransport(accounts: accounts, tokens: ["oauth:me@home.example": "home-token"])
        let terminal = FakeTerminal(stdoutIsTTY: false, typed: "3")
        let result = await run(["use"], transport: transport, terminal: terminal)
        XCTAssertEqual(result.stdout, "home-token\n")
        XCTAssertTrue(result.stderr.contains("3) me@home.example"))
    }

    func testSwitchResolvesAmongLoginsAndRelaysTheExactName() async {
        let transport = FakeTransport(accounts: accounts, saved: [
            Sessions.ClaudeSavedAccountSummaryDTO(
                name: "me@work.example", credentialKind: "oauth", itemKey: "oauth:me@work.example", addedAt: nil,
                expiresAt: nil, refreshExpiresAt: nil, isCurrentLogin: false, location: "login",
                unattended: false)
        ])
        let result = await run(["switch", "work"], transport: transport)
        XCTAssertEqual(result.code, 0)
        XCTAssertEqual(transport.requests.last?.operation, .switchLogin)
        XCTAssertEqual(transport.requests.last?.account, "me@work.example")
    }

    func testSaveReadsAPipedToken() async {
        let transport = FakeTransport(accounts: accounts)
        let result = await run(["save", "new@example.com"], transport: transport,
                               terminal: FakeTerminal(stdinIsTTY: false, stdin: "piped-token"))
        XCTAssertEqual(result.code, 0)
        XCTAssertEqual(transport.requests.last?.operation, .saveToken)
        XCTAssertEqual(transport.requests.last?.token, "piped-token")
    }

    func testRefusalsReachStderrVerbatim() async {
        let transport = FakeTransport(accounts: accounts, refusal: Sessions.ClaudeAccountRelay.noCustodianReason)
        let result = await run(["list"], transport: transport)
        XCTAssertEqual(result.code, 1)
        XCTAssertEqual(result.stderr, Sessions.ClaudeAccountRelay.noCustodianReason + "\n")
    }

    func testAnUnknownNameIsAnUnknownCommand() async {
        let result = await run(["nobody"])
        XCTAssertEqual(result.code, 2)
        XCTAssertTrue(result.stderr.contains("unknown command or account \"nobody\""))
    }

    func testTokenPrintsOnlyOnceConfirmed() async {
        let transport = FakeTransport(accounts: accounts, tokens: ["long-lived:me@work.example": "the-token"])
        let declined = await run(["token", "work"], transport: transport, terminal: FakeTerminal(confirms: false))
        XCTAssertEqual(declined.code, 1)
        XCTAssertEqual(declined.stdout, "")
        XCTAssertFalse(transport.requests.contains { $0.operation == .token }, "a declined token is never fetched")

        let confirmed = await run(["token", "work"], transport: transport, terminal: FakeTerminal(confirms: true))
        XCTAssertEqual(confirmed.code, 0)
        XCTAssertEqual(confirmed.stdout, "the-token\n")
    }

    func testTokenAsksBeforePrintingNamingTheKindAndTheAccount() async {
        for (kind, flag, title) in [("long-lived", "--token", "long-lived"), ("oauth", "--login", "oauth")] {
            let asked = AskedQuestions()
            let transport = FakeTransport(accounts: accounts, tokens: ["\(kind):me@work.example": "the-token"])
            let declined = await run(
                ["token", "work", flag], transport: transport, terminal: FakeTerminal(confirms: false, asked: asked))
            XCTAssertEqual(
                asked.all.map(ProcessTerminal.question), ["Print the \(title) token for me@work.example? [y/N] "])
            XCTAssertEqual(declined.stdout, "")
        }
    }

    /// Marked for unattended use or not, and whatever flags are passed: a mark
    /// lets `claude` run as the account, never a caller have its token.
    func testNoTokenIsHandedOutWithoutAControllingTerminal() async {
        let marked = ["oauth", "long-lived"].map {
            Sessions.ClaudeSavedAccountSummaryDTO(
                name: "me@work.example", credentialKind: $0, itemKey: "\($0):me@work.example", addedAt: nil,
                expiresAt: nil, refreshExpiresAt: nil, isCurrentLogin: false, location: "login", unattended: true)
        }
        let handOuts = [
            ["use", "work"], ["token", "work"], ["use"], ["token"], ["token", "--any", "work"],
            ["use", "--any", "work"], ["token", "work", "--token"]
        ]
        let runs = [(Self.steno, handOuts + [["work"]]), (ClaudeCommandProgram.claudeAccounts, handOuts)]
        for (program, commands) in runs {
            for command in commands {
                let transport = FakeTransport(
                    accounts: accounts, saved: marked, tokens: ["long-lived:me@work.example": "the-token"])
                let terminal = FakeTerminal(
                    stdoutIsTTY: false, hasControllingTerminal: false, typed: "1", confirms: true)
                let result = await Self.execute(
                    command, program: program, transport: transport, terminal: terminal, now: now,
                    loopInterval: .seconds(60))
                XCTAssertEqual(result.code, 1, "\(command)")
                XCTAssertEqual(result.stdout, "", "\(command)")
                XCTAssertTrue(result.stderr.contains("for someone at a terminal"), result.stderr)
                XCTAssertTrue(transport.requests.isEmpty, "\(command) asked the daemon for something")
            }
        }
    }

    func testForgetConfirmsANameFoundByAFragment() async {
        let saved = [Sessions.ClaudeSavedAccountSummaryDTO(
            name: "me@work.example", credentialKind: "oauth", itemKey: "oauth:me@work.example", addedAt: nil,
            expiresAt: nil, refreshExpiresAt: nil, isCurrentLogin: false, location: "login",
                unattended: false)]

        let declining = FakeTransport(accounts: accounts, saved: saved)
        let declined = await run(["forget", "work"], transport: declining, terminal: FakeTerminal(confirms: false))
        XCTAssertEqual(declined.code, 1)
        XCTAssertFalse(declining.requests.contains { $0.operation == .forget })

        let confirming = FakeTransport(accounts: accounts, saved: saved)
        let confirmed = await run(["forget", "work"], transport: confirming, terminal: FakeTerminal(confirms: true))
        XCTAssertEqual(confirmed.code, 0)
        XCTAssertEqual(confirming.requests.last?.operation, .forget)
        XCTAssertEqual(confirming.requests.last?.account, "me@work.example")

        let exact = FakeTransport(accounts: accounts, saved: saved)
        let byName = await run(["forget", "me@work.example"], transport: exact, terminal: FakeTerminal(confirms: false))
        XCTAssertEqual(byName.code, 0, "the full name is forgotten without asking")
        XCTAssertEqual(exact.requests.last?.operation, .forget)
    }

    func testSwitchIgnoresSetupTokenAccountsSharingTheFragment() async {
        let transport = FakeTransport(accounts: accounts, saved: [
            Sessions.ClaudeSavedAccountSummaryDTO(
                name: "me@work.example", credentialKind: "oauth", itemKey: "oauth:me@work.example", addedAt: nil,
                expiresAt: nil, refreshExpiresAt: nil, isCurrentLogin: false, location: "login",
                unattended: false),
            Sessions.ClaudeSavedAccountSummaryDTO(
                name: "ci@work.example", credentialKind: "long-lived", itemKey: "long-lived:ci@work.example",
                addedAt: nil, expiresAt: nil, refreshExpiresAt: nil, isCurrentLogin: false, location: "token",
                unattended: false)
        ])
        let result = await run(["switch", "work"], transport: transport)
        XCTAssertEqual(result.code, 0, result.stderr)
        XCTAssertEqual(transport.requests.last?.operation, .switchLogin)
        XCTAssertEqual(transport.requests.last?.account, "me@work.example")
    }

    func testAnAmbiguousLaunchNameSaysWhichAccountsItMatched() async {
        let result = await run(["me@"])
        XCTAssertEqual(result.code, 1)
        XCTAssertTrue(result.stderr.contains("matches 2 accounts"), result.stderr)
        XCTAssertFalse(result.stderr.contains("unknown command"), result.stderr)
    }

    func testUsageLoopOutlivesAFailedFetch() async throws {
        let transport = FakeTransport(accounts: accounts, usageFailures: 1)
        let fixed = now
        let looping = Task {
            await Self.execute(
                ["usage", "--loop"], transport: transport, terminal: FakeTerminal(), now: fixed,
                loopInterval: .milliseconds(10))
        }
        let deadline = Date().addingTimeInterval(5)
        while transport.requests.count < 2 && Date() < deadline {
            try await Task.sleep(for: .milliseconds(10))
        }
        looping.cancel()
        let result = await looping.value
        XCTAssertGreaterThanOrEqual(transport.requests.count, 2, "the loop stopped at the first failure")
        XCTAssertTrue(result.stderr.contains("daemon restarting"), result.stderr)
    }

    func testAUsageFetchFailureWithoutLoopExitsNonZero() async {
        let result = await run(["usage"], transport: FakeTransport(accounts: accounts, usageFailures: 1))
        XCTAssertEqual(result.code, 1)
    }

    func testTheWalkStopsAtTheClearedShell() {
        let shell = getpid()
        XCTAssertNil(ProcessEnv.oauthTokenWalkingUp(from: shell, below: shell), "the boundary itself is never read")
    }

    func testTheShellFunctionOnlyExportsWhatUsePrints() {
        let script = ClaudeShellInit.script(for: Self.steno)
        XCTAssertTrue(script.contains("STENO_SHELL_INIT=1 command steno claude use \"$@\""))
        XCTAssertFalse(script.contains("export STENO_SHELL_INIT"), "a nested shell must not inherit the marker")
        XCTAssertTrue(script.contains("export CLAUDE_CODE_OAUTH_TOKEN="))
        XCTAssertTrue(script.contains("unset CLAUDE_CODE_OAUTH_TOKEN"))
        XCTAssertTrue(script.contains("export STENO_CLAUDE_CLEARED=$$"))
        XCTAssertTrue(script.contains("ANTHROPIC_API_KEY"))
        XCTAssertTrue(script.contains("ANTHROPIC_AUTH_TOKEN"))
    }

    // MARK: - Whose account a pinned terminal bills

    /// `steno claude` with no name from the fingerprints file: the file was
    /// read and holds no such token, so the token is unrecognized.
    func testWhichWithAFingerprintsFileThatMissesSaysUnrecognized() async {
        let result = await run(["which"], terminal: FakeTerminal(pinnedToken: "stranger"))
        XCTAssertEqual(result.stdout, "👈 this terminal: a token no saved account recognizes\n")
    }

    func testWhichStandaloneNamesThePinnedAccountFromTheSavedTokens() async {
        let transport = ClaudeInProcessTransport(
            engine: FakeAccounts.engine(vault: FakeVault([FakeAccounts.login("me@work.example")])),
            program: .claudeAccounts, send: StandInProbe().send)
        let result = await runStandalone(["which"], transport: transport, pinned: "access-me@work.example")
        XCTAssertEqual(result.code, 0)
        XCTAssertEqual(result.stdout, "👈 this terminal: me@work.example\n")
    }

    func testWhichStandaloneWithATokenNoSavedAccountHoldsSaysUnrecognized() async {
        let transport = ClaudeInProcessTransport(
            engine: FakeAccounts.engine(vault: FakeVault([FakeAccounts.login("me@work.example")])),
            program: .claudeAccounts, send: StandInProbe().send)
        let result = await runStandalone(["which"], transport: transport, pinned: "access-someone-else")
        XCTAssertEqual(result.stdout, "👈 this terminal: a token no saved account recognizes\n")
    }

    /// The saved accounts could not be read: nobody checked the token, so
    /// `which` says its account is unknown rather than unrecognized.
    func testWhichStandaloneWhenTheSavedAccountsCannotBeReadSaysUnknown() async {
        let vault = FakeVault([FakeAccounts.login("me@work.example")])
        vault.failure = CommandVaultError()
        let transport = ClaudeInProcessTransport(
            engine: FakeAccounts.engine(vault: vault), program: .claudeAccounts, send: StandInProbe().send)
        let result = await runStandalone(["which"], transport: transport, pinned: "access-me@work.example")
        XCTAssertEqual(result.code, 0)
        XCTAssertEqual(result.stdout, "👈 this terminal: a token whose account is unknown\n")
    }

    /// No fingerprints file and a transport that cannot see the saved tokens.
    func testWhichWithNoFileAndNoLookupSaysUnknown() async {
        let result = await runStandalone(
            ["which"], transport: FakeTransport(accounts: accounts), pinned: "access-me@work.example")
        XCTAssertEqual(result.stdout, "👈 this terminal: a token whose account is unknown\n")
    }

    func testUsageStandaloneMarksThePinnedAccountFromTheSavedTokens() async {
        let transport = ClaudeInProcessTransport(
            engine: FakeAccounts.engine(vault: FakeVault([FakeAccounts.login("me@work.example")])),
            program: .claudeAccounts, send: StandInProbe().send)
        let result = await runStandalone(["usage"], transport: transport, pinned: "access-me@work.example")
        XCTAssertEqual(result.code, 0)
        XCTAssertTrue(result.stdout.contains("👈 me@work.example"), result.stdout)
    }

    /// The headless CLI's program carries nothing of Stenographer's.
    func testTheStandaloneProgramNamesNothingOfStenographers() {
        let program = ClaudeCommandProgram.claudeAccounts
        let fields = Mirror(reflecting: program).children.map { String(describing: $0.value) }
        let text = fields.joined(separator: "\n") + ClaudeCommand.helpText(for: program)
            + ClaudeShellInit.script(for: program)
        XCTAssertFalse(text.contains("com.agenticdevelopmentstudio.stenographer"))
        XCTAssertFalse(text.lowercased().contains("stenographer"), text)
    }

    // MARK: - Harness

    private func run(
        _ args: [String], transport: FakeTransport? = nil, terminal: FakeTerminal = FakeTerminal(),
        loopInterval: Duration = .seconds(60)
    ) async -> (code: Int32, stdout: String, stderr: String) {
        await Self.execute(
            args, transport: transport ?? FakeTransport(accounts: accounts), terminal: terminal, now: now,
            loopInterval: loopInterval)
    }

    /// `claude-accounts`: the standalone program, any transport, a terminal
    /// pinned to `pinned` that has no fingerprints file to name it from.
    private func runStandalone(
        _ args: [String], transport: any ClaudeAccountsTransport, pinned: String
    ) async -> (code: Int32, stdout: String, stderr: String) {
        let out = ClaudeCaptured()
        let err = ClaudeCaptured()
        let fixed = now
        let code = await ClaudeCommandRun.run(
            arguments: args, program: .claudeAccounts, transport: transport,
            terminal: FakeTerminal(pinnedToken: pinned),
            stdout: ClaudeOutput { out.append($0) }, stderr: ClaudeOutput { err.append($0) },
            now: { fixed }, loopInterval: .seconds(60))
        return (code, out.text, err.text)
    }

    /// `run` without `self`, for a call made from a `Task`.
    private static func execute(
        _ args: [String], program: ClaudeCommandProgram = steno, transport: FakeTransport, terminal: FakeTerminal,
        now fixed: Date, loopInterval: Duration
    ) async -> (code: Int32, stdout: String, stderr: String) {
        let out = ClaudeCaptured()
        let err = ClaudeCaptured()
        let code = await ClaudeCommandRun.run(
            arguments: args, program: program, transport: transport, terminal: terminal,
            stdout: ClaudeOutput { out.append($0) }, stderr: ClaudeOutput { err.append($0) },
            now: { fixed }, loopInterval: loopInterval)
        return (code, out.text, err.text)
    }

    /// The installed copy launches the app and asks again; a named instance
    /// says why the accounts are out of reach instead of launching the
    /// installed app, which would never register with it.
    func testOnlyTheInstalledCopyLaunchesTheAppForItsAccounts() throws {
        XCTAssertNil(Sessions.ClaudeAccountRelay.namedInstanceRefusal(instance: .default))
        let home = FileManager.default.temporaryDirectory.appendingPathComponent("cli-claude-\(UUID().uuidString)")
        addTeardownBlock { try? FileManager.default.removeItem(at: home) }
        let dir = StenographerInstance.definitionsDirectory(home: home)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        try Data(#"{"name":"dev","dataRoot":"/tmp/dev","httpPort":22950}"#.utf8)
            .write(to: dir.appendingPathComponent("dev.json"))
        let dev = try StenographerInstance.resolve(name: "dev", home: home)
        guard let reason = Sessions.ClaudeAccountRelay.namedInstanceRefusal(instance: dev) else {
            return XCTFail("a named instance must refuse rather than launch the installed app")
        }
        XCTAssertTrue(reason.contains("'dev'"))
        XCTAssertNotEqual(reason, Sessions.ClaudeAccountRelay.noCustodianReason)
    }
}

private struct CommandVaultError: LocalizedError {
    var errorDescription: String? { "The keychain is locked." }
}

private final class ClaudeCaptured: @unchecked Sendable {
    private let lock = NSLock()
    private var buffer = ""
    func append(_ text: String) { lock.withLock { buffer += text } }
    var text: String { lock.withLock { buffer } }
}

private final class FakeTransport: ClaudeAccountsTransport, @unchecked Sendable {
    private let lock = NSLock()
    private var sent: [Sessions.ClaudeAccountRequestDTO] = []
    let accounts: Sessions.ClaudeAccountsDTO
    let saved: [Sessions.ClaudeSavedAccountSummaryDTO]
    let tokens: [String: String]
    let refusal: String?
    /// How many `usage` requests fail as unreachable before one succeeds.
    private var usageFailures: Int

    init(
        accounts: Sessions.ClaudeAccountsDTO, saved: [Sessions.ClaudeSavedAccountSummaryDTO] = [],
        tokens: [String: String] = [:], refusal: String? = nil, usageFailures: Int = 0
    ) {
        self.accounts = accounts
        self.saved = saved
        self.tokens = tokens
        self.refusal = refusal
        self.usageFailures = usageFailures
    }

    var requests: [Sessions.ClaudeAccountRequestDTO] { lock.withLock { sent } }

    func send(
        _ request: Sessions.ClaudeAccountRequestDTO
    ) async -> Result<Sessions.ClaudeAccountResponseDTO, ClaudeAccountsTransportError> {
        let failUsage: Bool = lock.withLock {
            sent.append(request)
            guard request.operation == .usage, usageFailures > 0 else { return false }
            usageFailures -= 1
            return true
        }
        if let refusal { return .failure(.refused(refusal)) }
        if failUsage { return .failure(.unreachable("daemon restarting", service: "the Stenographer daemon")) }
        switch request.operation {
        case .usage: return .success(Sessions.ClaudeAccountResponseDTO(accounts: accounts, custodianConnected: true))
        case .saved: return .success(Sessions.ClaudeAccountResponseDTO(saved: saved))
        case .token:
            guard let token = request.itemKey.flatMap({ tokens[$0] }) else { return .failure(.refused("no token")) }
            return .success(Sessions.ClaudeAccountResponseDTO(token: token))
        default: return .success(Sessions.ClaudeAccountResponseDTO(message: "ok"))
        }
    }
}

/// The yes-or-no questions a stand-in terminal was asked.
private final class AskedQuestions: @unchecked Sendable {
    private let lock = NSLock()
    private var questions: [String] = []
    var all: [String] { lock.withLock { questions } }
    func add(_ question: String) { lock.withLock { questions.append(question) } }
}

private struct FakeTerminal: ClaudeTerminal {
    var stdinIsTTY = true
    var stdoutIsTTY = true
    var hasControllingTerminal = true
    var pinnedToken: String?
    var hasShellWrapper = false
    var machineLogin = ""
    var names: [String: String] = [:]
    var typed: String?
    var stdin = ""
    var confirms = false
    var asked: AskedQuestions?

    func accountName(forToken token: String) -> String { names[token] ?? "" }
    func readLine(prompt: String) -> String? { typed }
    func confirm(prompt: String) -> Bool {
        asked?.add(prompt)
        return confirms
    }
    func readSecret(prompt: String) -> String? { typed }
    func readStdin() -> String { stdin }
    func execClaude(path: String, token: String, account: String, arguments: [String]) -> String {
        "exec disabled in tests"
    }
}
