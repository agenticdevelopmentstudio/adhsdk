@testable import AgenticDeveloperHubSDKClaudeAccounts
@testable import AgenticDeveloperHubSDKClaudeAccountsCLI
import AgenticDeveloperHubSDK
import Foundation
import XCTest

/// Starting `claude` as a saved account: the program is checked before any
/// token is asked for, and the checked file is the one started. Both programs
/// start through the same code, so each case runs under both.
final class ClaudeStartTests: XCTestCase {

    private static let hosted = ClaudeCommandProgram(
        name: "host claude", shellFunction: "host", commandWords: ["claude"], shellInitVariable: "HOST_SHELL_INIT",
        clearedVariable: "HOST_CLEARED", appName: "Host", accountFingerprintsPath: nil)
    private let programs = [ClaudeCommandProgram.claudeAccounts, hosted]

    func testAClaudeThatIsNotAnthropicsIsRefusedBeforeAnyTokenIsAskedFor() async throws {
        for program in programs {
            let claude = try StandInClaude.one(passes: false)
            let start = await run(["work", "-p", "hi"], program: program, check: claude.check)
            XCTAssertEqual(start.code, 1)
            XCTAssertEqual(start.stdout, "")
            XCTAssertEqual(
                start.stderr,
                "\(program.name) will not start \(claude.path): it is not a claude signed by Anthropic.\n")
            XCTAssertFalse(start.requests.contains(.token), "a token was asked for")
            XCTAssertTrue(start.started.isEmpty)
        }
    }

    func testAClaudeThatPassesIsStartedByItsPathWithTheTokenAndTheArguments() async throws {
        for program in programs {
            let claude = try StandInClaude.one()
            let arguments = ["-p", "two words", "", "--any", "é\n"]
            let start = await run(["work"] + arguments, program: program, check: claude.check)
            XCTAssertEqual(start.started, [
                .init(path: claude.path, token: "the-token", account: "me@work.example", arguments: arguments)
            ])
            XCTAssertEqual(start.stdout, "")
            XCTAssertFalse(start.stderr.contains("the-token"))
        }
    }

    func testTheFileStartedIsTheOneCheckedEvenWhenTheLinkMovesInBetween() async throws {
        let claude = try StandInClaude()
        let file = try claude.install(in: "versions/1")
        let other = try claude.install(in: "versions/2")
        try claude.link(in: "bin", to: file)
        claude.onCheck = { [weak claude] _ in try? claude?.link(in: "bin", to: other) }
        let start = await run(["work"], program: .claudeAccounts, check: claude.check(path: ["bin"]))
        XCTAssertEqual(start.started.map(\.path), [file])
        XCTAssertEqual(claude.checked.all, [file], "the path was searched again")
    }

    func testNoClaudeOnThePathSaysSoAndAsksForNoToken() async throws {
        for program in programs {
            let claude = try StandInClaude()
            for check in [claude.check(path: ["empty"]), claude.check(searchPath: nil), claude.check(searchPath: "")] {
                let start = await run(["work"], program: program, check: check)
                XCTAssertEqual(start.code, 1)
                XCTAssertEqual(start.stderr, "Couldn't start claude: there is no claude on PATH.\n")
                XCTAssertFalse(start.requests.contains(.token))
                XCTAssertTrue(start.started.isEmpty)
            }
        }
    }

    /// A name nobody has is a mistyped command whatever `claude` is there.
    func testAnUnknownNameIsSaidBeforeTheProgramIsLookedFor() async throws {
        let claude = try StandInClaude()
        let start = await run(["nobody"], program: .claudeAccounts, check: claude.check(path: ["bin"]))
        XCTAssertEqual(start.code, 2)
        XCTAssertTrue(start.stderr.contains("unknown command or account \"nobody\""), start.stderr)
    }

    /// `claude-accounts` has no daemon to name.
    func testAnEmptyAnswerNamesWhoeverWasAsked() async throws {
        let claude = try StandInClaude.one()
        for (program, answerer) in zip(programs, ["The account store", "The daemon"]) {
            let noToken = await run(
                ["work"], program: program, check: claude.check, transport: StartTransport(token: ""))
            XCTAssertEqual(noToken.code, 1)
            XCTAssertTrue(noToken.stderr.hasSuffix("\(answerer) sent no token for me@work.example.\n"), noToken.stderr)
            XCTAssertTrue(noToken.started.isEmpty)

            let noAccounts = await run(
                ["usage"], program: program, check: claude.check, transport: StartTransport(accounts: nil))
            XCTAssertEqual(noAccounts.code, 1)
            XCTAssertEqual(noAccounts.stderr, "\(answerer) sent no accounts.\n")
        }
    }

    // MARK: - The exec

    func testAStartReplacesTheTokenAndRemovesWhatWouldOutrankItOrLoadCode() {
        let changes = ProcessTerminal.startEnvironment(token: "the-token", account: "me@work.example")
        XCTAssertEqual(changes["CLAUDE_CODE_OAUTH_TOKEN"], "the-token")
        XCTAssertEqual(
            changes["CLAUDE_ACCOUNTS_STARTED_AS"],
            AccountFingerprints.fingerprint(of: "the-token") + ":me@work.example")
        // Every name here and no other: a caller's own variables are passed on.
        XCTAssertEqual(
            changes.filter { $0.value == nil }.keys.sorted(),
            (ClaudeSignInNames.otherThanTheToken + ["BUN_OPTIONS", "NODE_OPTIONS"]).sorted())
        XCTAssertEqual(changes.count, ClaudeSignInNames.otherThanTheToken.count + 4)
    }

    /// The file went away after it was checked. `true` is on every `PATH`, so
    /// a bare name that fails is one nothing searched for.
    func testAFileThatIsGoneFailsAndNoOtherIsSearchedFor() {
        XCTAssertEqual(
            ProcessTerminal.replaceProcess(path: "/nowhere/claude", arguments: []),
            "Couldn't start claude: No such file or directory")
        XCTAssertEqual(
            ProcessTerminal.replaceProcess(path: "true", arguments: []),
            "Couldn't start claude: No such file or directory")
    }

    // MARK: - Harness

    private struct Start {
        let code: Int32
        let stdout: String
        let stderr: String
        let requests: [ClaudeAccountsWire.ClaudeAccountOperation]
        let started: [StartTerminal.Started]
    }

    private func run(
        _ arguments: [String], program: ClaudeCommandProgram, check: ClaudeProgramCheck,
        transport: StartTransport = StartTransport()
    ) async -> Start {
        let out = FakeLog(), err = FakeLog()
        let terminal = StartTerminal()
        let code = await ClaudeCommandRun.run(
            arguments: arguments, program: program, transport: transport, terminal: terminal,
            stdout: ClaudeOutput { out.append($0) }, stderr: ClaudeOutput { err.append($0) },
            programCheck: check)
        return Start(
            code: code, stdout: out.all.joined(), stderr: err.all.joined(), requests: transport.requests,
            started: terminal.started)
    }
}

/// One saved setup token, and a record of what was asked for.
private final class StartTransport: ClaudeAccountsTransport, @unchecked Sendable {
    private let lock = NSLock()
    private var sent: [ClaudeAccountsWire.ClaudeAccountOperation] = []
    var requests: [ClaudeAccountsWire.ClaudeAccountOperation] { lock.withLock { sent } }
    private let token: String
    private let accounts: ClaudeAccountsWire.ClaudeAccountsDTO?

    static let oneSetupToken = ClaudeAccountsWire.ClaudeAccountsDTO(
        tokens: [.init(
            account: "me@work.example", credentialKind: "long-lived", itemKey: "long-lived:me@work.example",
            state: .unknown)],
        quotas: [])

    init(token: String = "the-token", accounts: ClaudeAccountsWire.ClaudeAccountsDTO? = oneSetupToken) {
        self.token = token
        self.accounts = accounts
    }

    func send(
        _ request: ClaudeAccountsWire.ClaudeAccountRequestDTO
    ) async -> Result<ClaudeAccountsWire.ClaudeAccountResponseDTO, ClaudeAccountsTransportError> {
        lock.withLock { sent.append(request.operation) }
        switch request.operation {
        case .usage: return .success(.init(accounts: accounts))
        case .token: return .success(.init(token: token))
        default: return .failure(.refused("not asked for in this test"))
        }
    }
}

/// A person at a terminal whose `claude` is only written down.
private final class StartTerminal: ClaudeTerminal, @unchecked Sendable {
    struct Started: Equatable {
        let path: String
        let token: String
        let account: String
        let arguments: [String]
    }

    private let lock = NSLock()
    private var starts: [Started] = []
    var started: [Started] { lock.withLock { starts } }

    var stdinIsTTY: Bool { true }
    var stdoutIsTTY: Bool { true }
    var hasControllingTerminal: Bool { true }
    var pinnedToken: String? { nil }
    var hasShellWrapper: Bool { false }
    var machineLogin: String { "" }
    func accountName(forToken token: String) -> String { "" }
    func readLine(prompt: String) -> String? { nil }
    func confirm(prompt: String) -> Bool { false }
    func readSecret(prompt: String) -> String? { nil }
    func readStdin() -> String { "" }
    func execClaude(path: String, token: String, account: String, arguments: [String]) -> String {
        lock.withLock {
            starts.append(.init(path: path, token: token, account: account, arguments: arguments))
        }
        return "not started in a test"
    }
}

/// What the tests expect to be removed, written out here so that a name lost
/// from the library's own list is noticed.
enum ClaudeSignInNames {

    /// Removed wherever a token, or the Mac's login, has to be what `claude` uses.
    static let otherThanTheToken = [
        "ANTHROPIC_API_KEY", "ANTHROPIC_AUTH_TOKEN", "CLAUDE_CODE_USE_BEDROCK", "CLAUDE_CODE_USE_VERTEX",
        "CLAUDE_CODE_USE_FOUNDRY", "CLAUDE_CODE_USE_MANTLE", "CLAUDE_CODE_USE_ANTHROPIC_AWS",
        "CLAUDE_CODE_USE_ANTHROPIC_GOOGLE_CLOUD", "CLAUDE_CODE_SIMPLE", "CLAUDE_CODE_USE_GATEWAY",
        "CLAUDE_CODE_USE_GATEWAY_AUTH", "CLAUDE_BG_GATEWAY_ROUTED", "ANTHROPIC_UNIX_SOCKET",
        "CLAUDE_CODE_OAUTH_TOKEN_FILE_DESCRIPTOR", "CLAUDE_CODE_API_KEY_FILE_DESCRIPTOR",
        "CLAUDE_CODE_GATEWAY_TOKEN_FILE_DESCRIPTOR", "CLAUDE_CODE_WEBSOCKET_AUTH_FILE_DESCRIPTOR",
        "CCR_OAUTH_TOKEN_FILE", "CLAUDE_CODE_HFI_BEARER_TOKEN", "CLAUDE_CODE_SESSION_ACCESS_TOKEN",
        "CLAUDE_CODE_SESSIONS_OAUTH_TOKEN", "CLAUDE_CODE_SESSION_IDENTITY_TOKEN",
        "CLAUDE_SESSION_IDENTITY_TOKEN_FILE", "CLAUDE_SESSION_INGRESS_TOKEN_FILE",
        "CLAUDE_TRUSTED_DEVICE_TOKEN", "CLAUDE_CODE_HOST_CREDS_FILE", "CLAUDE_CODE_HOST_AUTH_ENV_VAR",
        "CLAUDE_CODE_HOST_AUTH_ASK_AT_START", "CLAUDE_CODE_HOST_AUTH_WAIT",
        "CLAUDE_CODE_HOST_GATEWAY_KEY_HELPER", "CLAUDE_CODE_HOST_GATEWAY_LINEAGE",
        "CLAUDE_CODE_HOST_KEEPS_ROUTE", "CLAUDE_CODE_HOST_ROUTES_TO_PROVIDER",
        "CLAUDE_CODE_PROVIDER_MANAGED_BY_HOST", "CLAUDE_CODE_KEEP_LAUNCH_SIGN_IN",
        "CLAUDE_CODE_LAUNCHER_RUNS_API_KEY_HELPER", "CLAUDE_CODE_SDK_HAS_HOST_AUTH_REFRESH",
        "CLAUDE_CODE_SDK_HAS_OAUTH_REFRESH", "CLAUDE_CODE_SDK_HAS_SESSIONS_OAUTH_REFRESH",
        "CLAUDE_CODE_ACCOUNT_UUID", "CLAUDE_CODE_ACCOUNT_TAGGED_ID", "CLAUDE_CODE_ORGANIZATION_UUID",
        "CLAUDE_CODE_USER_EMAIL", "CLAUDE_CODE_SUBSCRIPTION_TYPE", "CLAUDE_CODE_RATE_LIMIT_TIER"
    ]

    /// Ranked after the token and before the Mac's login.
    static let betweenTheTokenAndTheLogin = ["ANTHROPIC_PROFILE", "ANTHROPIC_FEDERATION_RULE_ID"]
}
