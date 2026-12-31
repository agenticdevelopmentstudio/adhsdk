import AgenticDeveloperHubSDK
import AgenticDeveloperHubSDKClaudeAccounts
import Darwin
import Foundation

/// What the account command needs from the terminal it runs in — whether a
/// person is on the other end, which account this terminal is pinned to, and
/// the few ways it reads from them or hands the terminal over to `claude`.
///
/// A protocol so the commands test against a scripted terminal; the real one
/// is ``ProcessTerminal``.
public protocol ClaudeTerminal: Sendable {
    var stdinIsTTY: Bool { get }
    var stdoutIsTTY: Bool { get }
    /// Whether a person's terminal is attached at all — `/dev/tty` opens. A
    /// launchd job, a daemon or a detached script has none, whatever its stdio.
    var hasControllingTerminal: Bool { get }
    /// `CLAUDE_CODE_OAUTH_TOKEN` as this terminal has it — its own environment,
    /// else the nearest ancestor's (Claude Code scrubs it from the shells it
    /// spawns, so the command run from a Claude session finds it on `claude`),
    /// but never from the shell that ran `clear` or above it.
    var pinnedToken: String? { get }
    /// What the start this process runs inside left in its environment, if any.
    var startedAs: ClaudeStartedAs? { get }
    /// Whether the program's shell function is loaded in this shell.
    var hasShellWrapper: Bool { get }
    /// The machine-wide Claude Code login's email, or "".
    var machineLogin: String { get }
    /// Whether there is a machine-wide login at all. One can name no email.
    var hasMachineLogin: Bool { get }
    /// The account name a token's fingerprint maps to, or "".
    func accountName(forToken token: String) -> String
    /// A line typed at the terminal itself (`/dev/tty`), so a picker works while
    /// stdout is captured by the shell wrapper.
    func readLine(prompt: String) -> String?
    /// A yes typed at the terminal itself; anything else, or no terminal, is no.
    func confirm(prompt: String) -> Bool
    /// A secret typed with echo off.
    func readSecret(prompt: String) -> String?
    /// Everything piped on stdin.
    func readStdin() -> String
    /// Replaces this process with the program at `path`, an absolute path that
    /// was already checked, with `account`'s `token` in its environment.
    /// Returns only if the exec failed, with why.
    func execClaude(path: String, token: String, account: String, arguments: [String]) -> String
}

extension ClaudeTerminal {
    public var startedAs: ClaudeStartedAs? { nil }
    public var hasMachineLogin: Bool { !machineLogin.isEmpty }
}

/// Which account a start handed its token to, left in the started process's
/// environment beside the token.
///
/// The store keeps only a login's current access token, so once the saved
/// login is refreshed nothing there recognizes the one a running process was
/// given. This still does. It holds the token's fingerprint and not the token,
/// it speaks for that one token only, and it decides nothing but a name to show.
public struct ClaudeStartedAs: Sendable, Equatable {
    static let variable = "CLAUDE_ACCOUNTS_STARTED_AS"

    private let fingerprint: String
    private let account: String

    public init(token: String, account: String) {
        fingerprint = AccountFingerprints.fingerprint(of: token)
        self.account = account
    }

    /// Reads `<fingerprint>:<account>` back; nil when it is not that.
    init?(environmentValue: String) {
        let parts = environmentValue.split(separator: ":", maxSplits: 1, omittingEmptySubsequences: false)
        guard parts.count == 2, !parts[0].isEmpty, !parts[1].isEmpty else { return nil }
        fingerprint = String(parts[0])
        account = String(parts[1])
    }

    var environmentValue: String { "\(fingerprint):\(account)" }

    /// The account, when `token` is the one the start handed over.
    func accountName(forToken token: String) -> String? {
        AccountFingerprints.fingerprint(of: token) == fingerprint ? account : nil
    }
}

/// This process's own terminal and environment. The program says which
/// variables its shell function sets.
public struct ProcessTerminal: ClaudeTerminal {
    public let program: ClaudeCommandProgram

    public init(program: ClaudeCommandProgram) {
        self.program = program
    }

    public var stdinIsTTY: Bool { isatty(STDIN_FILENO) == 1 }
    public var stdoutIsTTY: Bool { isatty(STDOUT_FILENO) == 1 }

    public var hasControllingTerminal: Bool {
        let tty = open("/dev/tty", O_RDWR | O_NOCTTY)
        guard tty >= 0 else { return false }
        close(tty)
        return true
    }

    public var pinnedToken: String? {
        let env = ProcessInfo.processInfo.environment
        if let own = env["CLAUDE_CODE_OAUTH_TOKEN"], !own.isEmpty { return own }
        if let cleared = env[program.clearedVariable].flatMap(Int32.init) {
            return ProcessEnv.oauthTokenWalkingUp(from: getppid(), below: cleared)
        }
        return ProcessEnv.oauthTokenWalkingUp(from: getppid())
    }

    public var startedAs: ClaudeStartedAs? {
        ProcessInfo.processInfo.environment[ClaudeStartedAs.variable].flatMap(ClaudeStartedAs.init(environmentValue:))
    }

    public var hasShellWrapper: Bool { ProcessInfo.processInfo.environment[program.shellInitVariable] == "1" }

    public var machineLogin: String { ClaudeLoginIdentity.current().email }
    public var hasMachineLogin: Bool { !ClaudeLoginIdentity.current().isEmpty }

    public func accountName(forToken token: String) -> String {
        guard let path = program.accountFingerprintsPath else { return "" }
        return AccountFingerprints.accountName(forToken: token, atPath: path)
    }

    public func readLine(prompt: String) -> String? {
        FileHandle.standardError.write(Data(prompt.utf8))
        guard let tty = fopen("/dev/tty", "r") else { return nil }
        defer { fclose(tty) }
        var line: UnsafeMutablePointer<CChar>?
        var capacity = 0
        defer { free(line) }
        guard getline(&line, &capacity, tty) > 0, let line else { return nil }
        return String(cString: line).trimmingCharacters(in: .whitespacesAndNewlines)
    }

    /// A yes-or-no question as it is shown: anything but a yes is a no.
    static func question(_ prompt: String) -> String { prompt + " [y/N] " }

    public func confirm(prompt: String) -> Bool {
        guard hasControllingTerminal, let answer = readLine(prompt: Self.question(prompt)) else { return false }
        return ["y", "yes"].contains(answer.lowercased())
    }

    public func readSecret(prompt: String) -> String? {
        var buffer = [CChar](repeating: 0, count: 4096)
        guard readpassphrase(prompt, &buffer, buffer.count, RPP_REQUIRE_TTY) != nil else { return nil }
        let bytes = buffer.prefix { $0 != 0 }.map { UInt8(bitPattern: $0) }
        let secret = (String(bytes: bytes, encoding: .utf8) ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        _ = buffer.withUnsafeMutableBufferPointer { memset_s($0.baseAddress, $0.count, 0, $0.count) }
        return secret
    }

    public func readStdin() -> String {
        (String(bytes: FileHandle.standardInput.readDataToEndOfFile(), encoding: .utf8) ?? "")
            .trimmingCharacters(in: .whitespacesAndNewlines)
    }

    public func execClaude(path: String, token: String, account: String, arguments: [String]) -> String {
        for (name, value) in Self.startEnvironment(token: token, account: account) {
            if let value { setenv(name, value, 1) } else { unsetenv(name) }
        }
        return Self.replaceProcess(path: path, arguments: arguments)
    }

    /// What Claude Code puts before `CLAUDE_CODE_OAUTH_TOKEN` when it picks a
    /// credential, so that any of them left set runs `claude` as somebody other
    /// than the account named: an API key, a bearer token, and each switch that
    /// sends requests to a cloud provider under that provider's credentials.
    /// From "Authentication precedence" at code.claude.com/docs/en/authentication
    /// and the switches at code.claude.com/docs/en/env-vars.
    private static let outranking = [
        "ANTHROPIC_API_KEY", "ANTHROPIC_AUTH_TOKEN",
        "CLAUDE_CODE_USE_BEDROCK", "CLAUDE_CODE_USE_VERTEX", "CLAUDE_CODE_USE_FOUNDRY", "CLAUDE_CODE_USE_MANTLE",
        "CLAUDE_CODE_USE_ANTHROPIC_AWS", "CLAUDE_CODE_USE_ANTHROPIC_GOOGLE_CLOUD"
    ]

    /// Options for a JavaScript runtime, which can name a file to load: the
    /// caller's code inside a `claude` whose signature was just checked.
    private static let runtimeOptions = ["BUN_OPTIONS", "NODE_OPTIONS"]

    /// What a start changes in the environment `claude` inherits; nil removes.
    /// Everything else is passed on as it came.
    static func startEnvironment(token: String, account: String) -> [String: String?] {
        var changes: [String: String?] = [
            "CLAUDE_CODE_OAUTH_TOKEN": token,
            ClaudeStartedAs.variable: ClaudeStartedAs(token: token, account: account).environmentValue
        ]
        for name in outranking + runtimeOptions { changes.updateValue(nil, forKey: name) }
        return changes
    }

    /// Execs the file at `path` and no other: `execv` searches nothing, so a
    /// file gone since it was checked is a failure and not another `claude`.
    static func replaceProcess(path: String, arguments: [String]) -> String {
        let argv = (["claude"] + arguments).map { strdup($0) } + [nil]
        execv(path, argv)
        let reason = String(cString: strerror(errno))
        argv.forEach { free($0) }
        return "Couldn't start claude: \(reason)"
    }
}
