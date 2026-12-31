@testable import AgenticDeveloperHubSDKClaudeAccountsCLI
import AgenticDeveloperHubSDKCore
import Foundation
import XCTest

/// The account command takes its name, its shell function and every mention of
/// an app from the program the caller passes: `steno claude` prints what it
/// always printed, and `claude-accounts` names no Stenographer anything.
final class ClaudeCommandProgramNameTests: XCTestCase {

    /// The program Stenographer's `steno claude` passes, its fingerprints file
    /// the one the app publishes.
    private let steno = ClaudeCommandProgramNameTests.stenoShaped(fingerprintsAt: AccountFingerprints.defaultPath)

    private let custom = ClaudeCommandProgram(
        name: "acct tool", shellFunction: "acct", commandWords: ["tool"],
        shellInitVariable: "ACCT_SHELL_INIT", clearedVariable: "ACCT_CLEARED", appName: nil,
        accountFingerprintsPath: nil)

    /// `steno claude`'s program, its fingerprints file at `path`.
    private static func stenoShaped(fingerprintsAt path: String) -> ClaudeCommandProgram {
        ClaudeCommandProgram(
            name: "steno claude", shellFunction: "steno", commandWords: ["claude"],
            shellInitVariable: "STENO_SHELL_INIT", clearedVariable: "STENO_CLAUDE_CLEARED",
            appName: "Stenographer", accountFingerprintsPath: path)
    }

    private let now = Date(timeIntervalSince1970: 1_800_000_000)

    // MARK: - The entry point

    func testEntryPointTakesEverythingFromTheCaller() async {
        let transport = NameFakeTransport()
        let out = NameCaptured()
        let err = NameCaptured()
        let fixed = now
        let code = await ClaudeCommandRun.run(
            arguments: ["usage"], program: custom, transport: transport, terminal: NameFakeTerminal(),
            stdout: ClaudeOutput { out.append($0) }, stderr: ClaudeOutput { err.append($0) },
            now: { fixed }, loopInterval: .milliseconds(10))
        XCTAssertEqual(code, 0, err.text)
        XCTAssertEqual(err.text, "")
        XCTAssertEqual(transport.requests.map(\.operation), [.usage])
        XCTAssertTrue(out.text.contains("acct tool save <name>"), out.text)

        let bad = NameCaptured()
        let usageCode = await ClaudeCommandRun.run(
            arguments: ["forget"], program: custom, transport: transport, terminal: NameFakeTerminal(),
            stdout: ClaudeOutput { out.append($0) }, stderr: ClaudeOutput { bad.append($0) })
        XCTAssertEqual(usageCode, 2)
        XCTAssertTrue(bad.text.hasPrefix("usage: acct tool forget <name> [--login|--token]\n"), bad.text)
        XCTAssertEqual(transport.requests.count, 1, "a usage error asks nobody for anything")
    }

    func testTransportErrorIsNonzeroWithAMessage() async {
        let transport = NameFakeTransport(
            failure: .unreachable("daemon restarting", service: "the Stenographer daemon"))
        let result = await run(["usage"], program: steno, transport: transport)
        XCTAssertNotEqual(result.code, 0)
        XCTAssertTrue(
            result.stderr.contains("cannot reach the Stenographer daemon: daemon restarting"), result.stderr)
        XCTAssertEqual(result.stdout, "")
    }

    // MARK: - Help

    func testStenoHelpIsTodaysHelp() {
        let todays = """
            usage: steno claude [command]

              usage [name] [--json] [--loop] [--remeasure]
                                      quota and token state of every saved account (the default)
              list [--json]           saved accounts, as the Stenographer app lists them
              which                   the account this terminal bills
              use [name] [--login|--token]
                                      pin THIS terminal to an account (needs shell-init)
              clear                   unpin this terminal (needs shell-init)
              <name> [args…]          run claude once as <name>
              token [name] [--login|--token]
                                      print a saved account's token
              save <name>             save a `claude setup-token` token (stdin, or prompted)
              save-login              save the machine-wide login
              switch <name>           make <name> the machine-wide login, as the Auth menu does
              forget <name> [--login|--token]
                                      drop a saved credential
              doctor                  check the daemon, the app and this shell
              shell-init              print the shell function `use`/`clear` need:
                                        eval "$(steno claude shell-init)"

            👈 this terminal's account   🔑 the machine-wide login

            """
        XCTAssertEqual(ClaudeCommand.helpText(for: steno), todays)
    }

    func testClaudeAccountsHelpSaysNoSteno() {
        let help = ClaudeCommand.helpText(for: .claudeAccounts)
        XCTAssertTrue(help.contains("claude-accounts"), help)
        XCTAssertFalse(help.lowercased().contains("steno"), help)
        XCTAssertFalse(help.contains("Stenographer"), help)
        XCTAssertTrue(help.contains("\n  which [--json]          the account this terminal bills\n"), help)
    }

    func testOnlyAProgramThatOffersUnattendedUseTellsOfMarks() {
        let help = ClaudeCommand.helpText(for: .claudeAccounts)
        for line in [
            "\n  switch <name> [--any]   make <name> the machine-wide login\n"
                + "                          (--any reaches a login that is not marked)\n",
            "\n  mark <name>             let <name> run claude with no terminal\n  unmark <name>           stop that\n",
            "🔑 the machine-wide login   ✓ marked for unattended use\n"
        ] {
            XCTAssertTrue(help.contains(line), help)
        }
        for other in [steno, custom] {
            let text = ClaudeCommand.helpText(for: other)
            XCTAssertFalse(text.contains("mark <name>") || text.contains("--any") || text.contains("✓"), text)
        }
    }

    // MARK: - Messages carry the program's name

    func testSubcommandUsageWithEachName() async {
        let named = await run(["switch"], program: steno)
        XCTAssertEqual(named.code, 2)
        XCTAssertTrue(named.stderr.hasPrefix("usage: steno claude switch <name>\n"), named.stderr)

        let standalone = await run(["switch"], program: .claudeAccounts)
        XCTAssertEqual(standalone.code, 2)
        XCTAssertTrue(standalone.stderr.hasPrefix("usage: claude-accounts switch <name> [--any]\n"), standalone.stderr)
        XCTAssertFalse(standalone.stderr.lowercased().contains("steno"), standalone.stderr)
    }

    func testUnknownOptionWithEachName() async {
        let named = await run(["--bogus"], program: steno)
        XCTAssertEqual(named.code, 2)
        XCTAssertTrue(named.stderr.hasPrefix("unknown option --bogus\n\nusage: steno claude [command]"), named.stderr)

        let standalone = await run(["--bogus"], program: .claudeAccounts)
        XCTAssertEqual(standalone.code, 2)
        XCTAssertTrue(
            standalone.stderr.hasPrefix("unknown option --bogus\n\nusage: claude-accounts [command]"),
            standalone.stderr)
        XCTAssertFalse(standalone.stderr.lowercased().contains("steno"), standalone.stderr)
    }

    func testMissingArgumentWithEachName() async {
        let named = await run(["save"], program: steno)
        XCTAssertEqual(named.code, 2)
        XCTAssertTrue(named.stderr.hasPrefix("usage: steno claude save <name>\n"), named.stderr)

        let standalone = await run(["save"], program: .claudeAccounts)
        XCTAssertEqual(standalone.code, 2)
        XCTAssertTrue(standalone.stderr.hasPrefix("usage: claude-accounts save <name>\n"), standalone.stderr)
        XCTAssertFalse(standalone.stderr.lowercased().contains("steno"), standalone.stderr)
    }

    func testNoArgumentsWithEachName() async {
        let named = await run([], program: steno)
        XCTAssertEqual(named.code, 0, named.stderr)
        XCTAssertTrue(named.stdout.contains("`steno claude save <name>`"), named.stdout)
        XCTAssertTrue(named.stdout.contains("`steno claude save-login`"), named.stdout)

        let standalone = await run([], program: .claudeAccounts)
        XCTAssertEqual(standalone.code, 0, standalone.stderr)
        XCTAssertTrue(standalone.stdout.contains("`claude-accounts save <name>`"), standalone.stdout)
        XCTAssertTrue(standalone.stdout.contains("`claude-accounts save-login`"), standalone.stdout)
        XCTAssertFalse(standalone.stdout.lowercased().contains("steno"), standalone.stdout)
    }

    // MARK: - Shell function

    func testStenoShellInitIsTodays() {
        let outranking = "ANTHROPIC_API_KEY ANTHROPIC_AUTH_TOKEN "
            + "CLAUDE_CODE_USE_BEDROCK CLAUDE_CODE_USE_VERTEX CLAUDE_CODE_USE_FOUNDRY CLAUDE_CODE_USE_MANTLE "
            + "CLAUDE_CODE_USE_ANTHROPIC_AWS CLAUDE_CODE_USE_ANTHROPIC_GOOGLE_CLOUD CLAUDE_CODE_SIMPLE"
        let todays = """
            steno() {
              if [ "$1" = claude ] && [ "$2" = use ]; then
                shift 2
                local __steno_token
                __steno_token="$(STENO_SHELL_INIT=1 command steno claude use "$@")" || return $?
                [ -n "$__steno_token" ] || return 1
                export CLAUDE_CODE_OAUTH_TOKEN="$__steno_token"
                unset __steno_token STENO_CLAUDE_CLEARED \(outranking)
                STENO_SHELL_INIT=1 command steno claude which
              elif [ "$1" = claude ] && [ "$2" = clear ]; then
                unset CLAUDE_CODE_OAUTH_TOKEN
                export STENO_CLAUDE_CLEARED=$$
                STENO_SHELL_INIT=1 command steno claude which
              else
                STENO_SHELL_INIT=1 command steno "$@"
              fi
            }

            """
        XCTAssertEqual(ClaudeShellInit.script(for: steno), todays)
    }

    func testClaudeAccountsShellInitSaysNoSteno() {
        let script = ClaudeShellInit.script(for: .claudeAccounts)
        XCTAssertTrue(script.contains("claude-accounts() {"), script)
        XCTAssertTrue(script.contains("CLAUDE_ACCOUNTS_SHELL_INIT"), script)
        XCTAssertFalse(script.lowercased().contains("steno"), script)
    }

    // MARK: - The pinned token's account

    func testProcessTerminalNamesAPinnedTokenFromTheProgramsFingerprints() throws {
        let path = FileManager.default.temporaryDirectory
            .appendingPathComponent("fingerprints-\(UUID().uuidString).json").path
        defer { try? FileManager.default.removeItem(atPath: path) }
        try AccountFingerprints.publish(
            [AccountFingerprints.fingerprint(of: "token-a"): "alpha"], atPath: path, now: now)
        let named = ClaudeCommandProgram(
            name: "acct tool", shellFunction: "acct", commandWords: ["tool"],
            shellInitVariable: "ACCT_SHELL_INIT", clearedVariable: "ACCT_CLEARED", appName: nil,
            accountFingerprintsPath: path)
        XCTAssertEqual(ProcessTerminal(program: named).accountName(forToken: "token-a"), "alpha")
        XCTAssertEqual(ProcessTerminal(program: named).accountName(forToken: "token-b"), "")
    }

    func testStenoShapedProgramWithAPathNamesThePinnedTokensAccount() throws {
        let path = FileManager.default.temporaryDirectory
            .appendingPathComponent("fingerprints-\(UUID().uuidString).json").path
        defer { try? FileManager.default.removeItem(atPath: path) }
        try AccountFingerprints.publish(
            [AccountFingerprints.fingerprint(of: "pinned-token"): "me@work.example"], atPath: path, now: now)
        let program = Self.stenoShaped(fingerprintsAt: path)
        XCTAssertEqual(program.accountFingerprintsPath, path)
        XCTAssertEqual(ProcessTerminal(program: program).accountName(forToken: "pinned-token"), "me@work.example")
        XCTAssertEqual(ProcessTerminal(program: program).accountName(forToken: "another-token"), "")
    }

    func testStenoFixtureNamesTheFileStenographerPublishes() {
        XCTAssertEqual(steno.accountFingerprintsPath, AccountFingerprints.defaultPath)
    }

    func testProcessTerminalWithNoFingerprintsPathNamesNoAccount() {
        XCTAssertNil(custom.accountFingerprintsPath)
        XCTAssertNil(ClaudeCommandProgram.claudeAccounts.accountFingerprintsPath)
        XCTAssertEqual(ProcessTerminal(program: custom).accountName(forToken: "token-a"), "")
    }

    // MARK: - Harness

    private func run(
        _ args: [String], program: ClaudeCommandProgram, transport: NameFakeTransport = NameFakeTransport()
    ) async -> (code: Int32, stdout: String, stderr: String) {
        let out = NameCaptured()
        let err = NameCaptured()
        let fixed = now
        let code = await ClaudeCommandRun.run(
            arguments: args, program: program, transport: transport, terminal: NameFakeTerminal(),
            stdout: ClaudeOutput { out.append($0) }, stderr: ClaudeOutput { err.append($0) },
            now: { fixed }, loopInterval: .milliseconds(10))
        return (code, out.text, err.text)
    }
}

private final class NameCaptured: @unchecked Sendable {
    private let lock = NSLock()
    private var buffer = ""
    func append(_ text: String) { lock.withLock { buffer += text } }
    var text: String { lock.withLock { buffer } }
}

/// Answers every `usage` with no saved accounts, or fails every request.
private final class NameFakeTransport: ClaudeAccountsTransport, @unchecked Sendable {
    private let lock = NSLock()
    private var sent: [Sessions.ClaudeAccountRequestDTO] = []
    private let failure: ClaudeAccountsTransportError?

    init(failure: ClaudeAccountsTransportError? = nil) {
        self.failure = failure
    }

    var requests: [Sessions.ClaudeAccountRequestDTO] { lock.withLock { sent } }

    func send(
        _ request: Sessions.ClaudeAccountRequestDTO
    ) async -> Result<Sessions.ClaudeAccountResponseDTO, ClaudeAccountsTransportError> {
        lock.withLock { sent.append(request) }
        if let failure { return .failure(failure) }
        let none = Sessions.ClaudeAccountsDTO(tokens: [], quotas: [])
        return .success(Sessions.ClaudeAccountResponseDTO(accounts: none, custodianConnected: true))
    }
}

private struct NameFakeTerminal: ClaudeTerminal {
    var stdinIsTTY = true
    var stdoutIsTTY = true
    var hasControllingTerminal = true
    var pinnedToken: String?
    var hasShellWrapper = false
    var machineLogin = ""

    func accountName(forToken token: String) -> String { "" }
    func readLine(prompt: String) -> String? { nil }
    func confirm(prompt: String) -> Bool { false }
    func readSecret(prompt: String) -> String? { nil }
    func readStdin() -> String { "" }
    func execClaude(path: String, token: String, account: String, arguments: [String]) -> String {
        "exec disabled in tests"
    }
}
