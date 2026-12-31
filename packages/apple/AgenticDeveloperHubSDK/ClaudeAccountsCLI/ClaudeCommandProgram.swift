import Foundation

/// Everything the account command says about the program it runs inside.
///
/// The same command runs as a subcommand of a host app's CLI and as the
/// standalone `claude-accounts`; every name it prints, every variable its
/// shell function sets and every mention of an app comes from here, so the
/// library itself names neither. The caller builds the value.
public struct ClaudeCommandProgram: Sendable, Equatable {
    /// How the command is typed, as its help and messages show it
    /// (`"claude-accounts"`, or a binary and its subcommand words).
    public let name: String
    /// The binary the shell function wraps and is named after.
    public let shellFunction: String
    /// The words between the binary and the account subcommand (`[]` when the
    /// binary is the account command itself).
    public let commandWords: [String]
    /// Set to `1` on each call the shell function makes, never exported, so
    /// `doctor` can tell the function is loaded.
    public let shellInitVariable: String
    /// Exported by the function's `clear` as that shell's pid: the inherited
    /// token is not looked for at or above it.
    public let clearedVariable: String
    /// The app that keeps the saved accounts for a daemon, which relayed work
    /// launches and `doctor` checks; nil when the command reaches the accounts
    /// in-process, with no daemon or app.
    public let appName: String?
    /// The file where the host publishes its saved credentials' token
    /// fingerprints (`AccountFingerprints`), which names the account a pinned
    /// `CLAUDE_CODE_OAUTH_TOKEN` belongs to. Nil when the host publishes none:
    /// a pinned token is then named by no file.
    ///
    /// Required, with no default: a host that publishes a file and forgot to
    /// say where would lose the pinned token's account without a word, so
    /// every host names its file, or nil, where it builds its program.
    public let accountFingerprintsPath: String?
    /// Whether accounts can be marked, and used with nobody at a terminal,
    /// through this program: `mark` and `unmark` exist, a marked account
    /// starts without a terminal, and `switch` goes to marked logins unless
    /// `--any` is passed. False keeps the terminal rule for every start.
    public let offersUnattended: Bool

    public init(
        name: String, shellFunction: String, commandWords: [String], shellInitVariable: String,
        clearedVariable: String, appName: String?, accountFingerprintsPath: String?,
        offersUnattended: Bool = false
    ) {
        self.name = name
        self.shellFunction = shellFunction
        self.commandWords = commandWords
        self.shellInitVariable = shellInitVariable
        self.clearedVariable = clearedVariable
        self.appName = appName
        self.accountFingerprintsPath = accountFingerprintsPath
        self.offersUnattended = offersUnattended
    }

    /// The standalone command: the accounts in-process, no daemon, no app.
    public static let claudeAccounts = ClaudeCommandProgram(
        name: "claude-accounts", shellFunction: "claude-accounts", commandWords: [],
        shellInitVariable: "CLAUDE_ACCOUNTS_SHELL_INIT", clearedVariable: "CLAUDE_ACCOUNTS_CLEARED",
        appName: nil, accountFingerprintsPath: nil, offersUnattended: true)

    /// `<name> <subcommand>`, as a message tells someone to type it.
    func invocation(_ subcommand: String) -> String { "\(name) \(subcommand)" }

    /// Why the machine-wide login's token is never handed out, as every
    /// answerer says it.
    func machineLoginReason(_ itemKey: String) -> String {
        """
        \(itemKey) is the machine-wide login — Claude Code refreshes it, so a terminal can't be pinned \
        to it. Every terminal without a pin already uses it; `\(invocation("clear"))` removes a pin, \
        or save a setup token for the account (`\(invocation("save"))`) to pin that instead.
        """
    }

    /// Who answered, for the messages about an empty answer.
    var answerer: String { appName == nil ? "The account store" : "The daemon" }
}

/// One output stream of a run: stdout or stderr, or whatever a caller (a
/// test, a wrapping CLI) wants the text to reach.
public struct ClaudeOutput: Sendable {
    private let sink: @Sendable (String) -> Void

    public init(_ sink: @escaping @Sendable (String) -> Void) {
        self.sink = sink
    }

    public func write(_ text: String) { sink(text) }

    /// The process's standard output.
    public static let standardOutput = ClaudeOutput { FileHandle.standardOutput.write(Data($0.utf8)) }
    /// The process's standard error.
    public static let standardError = ClaudeOutput { FileHandle.standardError.write(Data($0.utf8)) }
}
