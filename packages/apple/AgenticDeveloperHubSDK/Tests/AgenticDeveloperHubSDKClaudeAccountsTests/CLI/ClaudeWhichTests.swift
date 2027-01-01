@testable import AgenticDeveloperHubSDKClaudeAccounts
@testable import AgenticDeveloperHubSDKClaudeAccountsCLI
import AgenticDeveloperHubSDK
import Foundation
import XCTest

/// `which --json` over the in-process transport: whose account this process
/// bills, and whether the machine-wide login is saved.
final class ClaudeWhichTests: XCTestCase {

    private static let hosted = ClaudeCommandProgram(
        name: "host claude", shellFunction: "host", commandWords: ["claude"], shellInitVariable: "HOST_SHELL_INIT",
        clearedVariable: "HOST_CLEARED", appName: "Host", accountFingerprintsPath: nil)

    // MARK: - Started as an account

    func testInsideAProcessStartedAsAnAccountItNamesTheAccount() async throws {
        let vault = FakeVault([FakeAccounts.setupToken("me@work.example"), FakeAccounts.login("me@home.example")])
        let started = ["setup-me@work.example": "me@work.example", "access-me@home.example": "me@home.example"]
        for (token, name) in started {
            let ran = await run(["which", "--json"], vault: vault, terminal: WhichTerminal(pinnedToken: token))
            XCTAssertEqual(try object(ran), ["source": "terminal", "name": name])
        }
    }

    func testEitherProgramAnswersInTheSameShape() async throws {
        let vault = FakeVault([FakeAccounts.login("me@work.example")])
        let terminal = WhichTerminal(pinnedToken: "access-me@work.example")
        let standalone = await run(["which", "--json"], vault: vault, terminal: terminal)
        let hosted = await run(["which", "--json"], vault: vault, terminal: terminal, program: Self.hosted)
        XCTAssertEqual(hosted.stdout, standalone.stdout)
    }

    /// The machine-wide login is somebody, and it is not who this terminal
    /// bills, so its name never stands in for the one that is missing.
    func testATokenNobodyHoldsHasNoNameAndIsNeverPrinted() async throws {
        let vault = FakeVault([FakeAccounts.login("me@work.example")])
        let terminal = WhichTerminal(pinnedToken: "a-stranger", login: .init(email: "me@work.example", uuid: ""))
        let ran = await run(["which", "--json"], vault: vault, terminal: terminal)
        XCTAssertEqual(try object(ran), ["source": "terminal"])
        assertHoldsNoToken(ran, "a-stranger")
    }

    func testATokenThatCannotBeLookedUpHasNoName() async throws {
        let vault = FakeVault([FakeAccounts.login("me@work.example")])
        vault.failure = LockedKeychain()
        let ran = await run(
            ["which", "--json"], vault: vault, terminal: WhichTerminal(pinnedToken: "access-me@work.example"))
        XCTAssertEqual(try object(ran), ["source": "terminal"])
        assertHoldsNoToken(ran, "access-me@work.example")
    }

    /// The saved login was refreshed after the start, so the store no longer
    /// holds the token this process was given.
    func testAStartedLoginRefreshedSinceIsNamedByWhatTheStartLeftBehind() async throws {
        let vault = FakeVault([FakeAccounts.login("me@work.example")])
        let login = ClaudeLoginIdentity(email: "me@home.example", uuid: "")
        let started = ClaudeStartedAs(token: "an-earlier-token", account: "me@work.example")
        let named = await run(
            ["which", "--json"], vault: vault,
            terminal: WhichTerminal(pinnedToken: "an-earlier-token", startedAs: started, login: login))
        XCTAssertEqual(try object(named), ["source": "terminal", "name": "me@work.example"])
        assertHoldsNoToken(named, "an-earlier-token")

        let unnamed = await run(
            ["which", "--json"], vault: vault,
            terminal: WhichTerminal(pinnedToken: "an-earlier-token", login: login))
        XCTAssertEqual(try object(unnamed), ["source": "terminal"])
    }

    /// A later `use` in the same shell: the old name is not given to its token.
    func testWhatAStartLeftBehindNamesNoOtherToken() async throws {
        let started = ClaudeStartedAs(token: "the-first-token", account: "me@work.example")
        let ran = await run(
            ["which", "--json"], vault: FakeVault(),
            terminal: WhichTerminal(pinnedToken: "another-token", startedAs: started))
        XCTAssertEqual(try object(ran), ["source": "terminal"])
    }

    func testTheStoreIsBelievedBeforeWhatAStartLeftBehind() async throws {
        let started = ClaudeStartedAs(token: "access-me@work.example", account: "an-old-name")
        let ran = await run(
            ["which", "--json"], vault: FakeVault([FakeAccounts.login("me@work.example")]),
            terminal: WhichTerminal(pinnedToken: "access-me@work.example", startedAs: started))
        XCTAssertEqual(try object(ran), ["source": "terminal", "name": "me@work.example"])
    }

    func testWhatAStartLeavesBehindReadsBackAndHoldsNoToken() {
        let started = ClaudeStartedAs(token: "the-token", account: "odd:name@x.com")
        XCTAssertEqual(ClaudeStartedAs(environmentValue: started.environmentValue), started)
        XCTAssertFalse(started.environmentValue.contains("the-token"))
        for broken in ["", ":", "abc", "abc:", ":me@x.com"] {
            XCTAssertNil(ClaudeStartedAs(environmentValue: broken), broken)
        }
    }

    // MARK: - The machine-wide login

    func testASavedMachineLoginIsSaved() async throws {
        let ran = await run(
            ["which", "--json"], vault: FakeVault([FakeAccounts.login("me@work.example")]),
            terminal: WhichTerminal(login: .init(email: "Me@Work.example", uuid: "")))
        XCTAssertEqual(try object(ran), ["source": "machine-login", "name": "Me@Work.example", "saved": true])
    }

    func testAnUnsavedMachineLoginIsNotSaved() async throws {
        let ran = await run(
            ["which", "--json"], vault: FakeVault([FakeAccounts.login("me@home.example")]),
            terminal: WhichTerminal(login: .init(email: "me@work.example", uuid: "")))
        XCTAssertEqual(try object(ran), ["source": "machine-login", "name": "me@work.example", "saved": false])
    }

    func testASetupTokenUnderTheLoginsEmailIsNotASavedLogin() async throws {
        let ran = await run(
            ["which", "--json"], vault: FakeVault([FakeAccounts.setupToken("me@work.example")]),
            terminal: WhichTerminal(login: .init(email: "me@work.example", uuid: "")))
        XCTAssertEqual(try object(ran), ["source": "machine-login", "name": "me@work.example", "saved": false])
    }

    /// The account's email changed since it was saved: the uuid still says it
    /// is the same one, and the name is the login's own.
    func testTheUUIDDecidesBeforeTheEmail() async throws {
        let vault = FakeVault([FakeAccounts.login("old@work.example", uuid: "u-1")])
        let renamed = await run(
            ["which", "--json"], vault: vault,
            terminal: WhichTerminal(login: .init(email: "new@work.example", uuid: "u-1")))
        XCTAssertEqual(try object(renamed), ["source": "machine-login", "name": "new@work.example", "saved": true])
        let someoneElse = await run(
            ["which", "--json"], vault: vault,
            terminal: WhichTerminal(login: .init(email: "old@work.example", uuid: "u-2")))
        XCTAssertEqual(
            try object(someoneElse), ["source": "machine-login", "name": "old@work.example", "saved": false])
    }

    func testALoginThatNamesNoEmailIsStillALogin() async throws {
        let login = ClaudeLoginIdentity(email: "", uuid: "u-1")
        let saved = await run(
            ["which", "--json"], vault: FakeVault([FakeAccounts.login("me@work.example", uuid: "u-1")]),
            terminal: WhichTerminal(login: login))
        XCTAssertEqual(try object(saved), ["source": "machine-login", "name": "me@work.example", "saved": true])
        let unsaved = await run(["which", "--json"], vault: FakeVault(), terminal: WhichTerminal(login: login))
        XCTAssertEqual(try object(unsaved), ["source": "machine-login", "saved": false])
    }

    func testNoTokenAndNoLoginIsNoneAndReadsNothing() async throws {
        let log = FakeLog()
        let ran = await run(["which", "--json"], vault: FakeVault(log: log), terminal: WhichTerminal())
        XCTAssertEqual(try object(ran), ["source": "none"])
        XCTAssertEqual(log.all, [], "the saved accounts were read")
    }

    /// claude rewrites the file whole, so a look can catch it half written. The
    /// terminal's quick look found nobody and the second look could not tell.
    func testAFileThatCannotBeReadIsNotNobodyLoggedIn() async {
        for arguments in [["which", "--json"], ["which"]] {
            let ran = await run(
                arguments, vault: FakeVault(), terminal: WhichTerminal(),
                profileFailure: ClaudeLoginIdentity.ConfigError.unreadable)
            XCTAssertEqual(ran.code, 1)
            XCTAssertEqual(ran.stdout, "")
            XCTAssertTrue(ran.stderr.contains("Couldn't read ~/.claude.json"), ran.stderr)
        }
    }

    func testALoginOnlyTheSecondLookFindsIsNamed() async throws {
        let login = ClaudeLoginIdentity(email: "me@work.example", uuid: "")
        let vault = FakeVault([FakeAccounts.login("me@work.example")])
        let json = await run(["which", "--json"], vault: vault, terminal: WhichTerminal(), login: login)
        XCTAssertEqual(try object(json), ["source": "machine-login", "name": "me@work.example", "saved": true])
        let plain = await run(["which"], vault: vault, terminal: WhichTerminal(), login: login)
        XCTAssertEqual(plain.stdout, "🔑 the machine-wide login: me@work.example\n")
    }

    func testAPartlyReadStoreIsNotReportedAsUnsaved() async {
        let vault = FakeVault()
        vault.partialFailure = LockedKeychain()
        let ran = await run(
            ["which", "--json"], vault: vault,
            terminal: WhichTerminal(login: .init(email: "me@work.example", uuid: "")))
        XCTAssertEqual(ran.code, 1)
        XCTAssertEqual(ran.stdout, "")
        XCTAssertEqual(ran.stderr, "The keychain is locked.\n")
    }

    /// Not saved and not known are different answers.
    func testAccountsThatCannotBeReadAreNotReportedAsUnsaved() async {
        let vault = FakeVault([FakeAccounts.login("me@work.example")])
        vault.failure = LockedKeychain()
        let ran = await run(
            ["which", "--json"], vault: vault,
            terminal: WhichTerminal(login: .init(email: "me@work.example", uuid: "")))
        XCTAssertEqual(ran.code, 1)
        XCTAssertEqual(ran.stdout, "")
        XCTAssertEqual(ran.stderr, "The keychain is locked.\n")
    }

    // MARK: - Without --json

    func testPlainWhichReadsAsItDid() async {
        let vault = FakeVault([FakeAccounts.login("me@work.example")])
        let cases: [(WhichTerminal, String)] = [
            (WhichTerminal(pinnedToken: "access-me@work.example"), "👈 this terminal: me@work.example\n"),
            (WhichTerminal(pinnedToken: "a-stranger"), "👈 this terminal: a token no saved account recognizes\n"),
            (WhichTerminal(login: .init(email: "me@home.example", uuid: "")),
             "🔑 the machine-wide login: me@home.example\n"),
            (WhichTerminal(login: .init(email: "", uuid: "u-1")), "🔑 the machine-wide login: u-1\n"),
            (WhichTerminal(), "Not logged in — no terminal token and no machine-wide login.\n")
        ]
        for (terminal, text) in cases {
            let ran = await run(["which"], vault: vault, terminal: terminal)
            XCTAssertEqual(ran.code, 0)
            XCTAssertEqual(ran.stdout, text)
        }
    }

    /// The store no longer holds the token this process was given, so only what
    /// the start left behind names the account.
    func testPlainWhichNamesAStartedLoginRefreshedSince() async {
        let vault = FakeVault([FakeAccounts.login("me@work.example")])
        let started = ClaudeStartedAs(token: "an-earlier-token", account: "me@work.example")
        let named = await run(
            ["which"], vault: vault, terminal: WhichTerminal(pinnedToken: "an-earlier-token", startedAs: started))
        XCTAssertEqual(named.code, 0)
        XCTAssertEqual(named.stdout, "👈 this terminal: me@work.example\n")
        assertHoldsNoToken(named, "an-earlier-token")

        // Another token in the same shell is not given that name.
        let other = await run(
            ["which"], vault: vault, terminal: WhichTerminal(pinnedToken: "another-token", startedAs: started))
        XCTAssertEqual(other.stdout, "👈 this terminal: a token no saved account recognizes\n")
    }

    /// The account that was not read may be the one holding this token, so it is
    /// not said that no saved account does. One that was read is still named.
    func testPlainWhichOverAPartlyReadStoreSaysTheAccountIsUnknown() async {
        let vault = FakeVault([FakeAccounts.login("me@work.example")])
        vault.partialFailure = LockedKeychain()
        let cases = [
            ("a-stranger", "👈 this terminal: a token whose account is unknown\n"),
            ("access-me@work.example", "👈 this terminal: me@work.example\n")
        ]
        for (token, text) in cases {
            let ran = await run(["which"], vault: vault, terminal: WhichTerminal(pinnedToken: token))
            XCTAssertEqual(ran.code, 0)
            XCTAssertEqual(ran.stdout, text)
            XCTAssertEqual(ran.stderr, "")
        }
    }

    // MARK: - Harness

    private typealias Ran = (code: Int32, stdout: String, stderr: String)

    /// The whole of stdout as one object: anything else printed fails to parse.
    private func object(_ ran: Ran, file: StaticString = #filePath, line: UInt = #line) throws -> NSDictionary {
        XCTAssertEqual(ran.code, 0, ran.stderr, file: file, line: line)
        XCTAssertEqual(ran.stderr, "", file: file, line: line)
        XCTAssertTrue(ran.stdout.hasSuffix("}\n"), ran.stdout, file: file, line: line)
        let parsed = try JSONSerialization.jsonObject(with: Data(ran.stdout.utf8))
        return try XCTUnwrap(parsed as? NSDictionary, file: file, line: line)
    }

    private func assertHoldsNoToken(_ ran: Ran, _ token: String, file: StaticString = #filePath, line: UInt = #line) {
        for secret in [token, AccountFingerprints.fingerprint(of: token)] {
            XCTAssertFalse((ran.stdout + ran.stderr).contains(secret), ran.stdout, file: file, line: line)
        }
    }

    private func run(
        _ arguments: [String], vault: FakeVault, terminal: WhichTerminal,
        program: ClaudeCommandProgram = .claudeAccounts, login: ClaudeLoginIdentity? = nil,
        profileFailure: (any Error)? = nil
    ) async -> Ran {
        let out = FakeLog(), err = FakeLog()
        let live = FakeLiveLogin(identity: login ?? terminal.login)
        live.profileFailure = profileFailure
        let engine = FakeAccounts.engine(vault: vault, live: live)
        let code = await ClaudeCommandRun.run(
            arguments: arguments, program: program,
            transport: ClaudeInProcessTransport(engine: engine, program: program, send: StandInProbe().send),
            terminal: terminal, stdout: ClaudeOutput { out.append($0) }, stderr: ClaudeOutput { err.append($0) },
            now: { FakeAccounts.now })
        return (code, out.all.joined(), err.all.joined())
    }
}

private struct LockedKeychain: LocalizedError {
    var errorDescription: String? { "The keychain is locked." }
}

/// A process with no terminal, as a campaign runs `which`.
private struct WhichTerminal: ClaudeTerminal {
    var pinnedToken: String?
    var startedAs: ClaudeStartedAs?
    var login = ClaudeLoginIdentity()

    var stdinIsTTY: Bool { false }
    var stdoutIsTTY: Bool { false }
    var hasControllingTerminal: Bool { false }
    var hasShellWrapper: Bool { false }
    var machineLogin: String { login.email }
    var hasMachineLogin: Bool { !login.isEmpty }
    func accountName(forToken token: String) -> String { "" }
    func readLine(prompt: String) -> String? { nil }
    func confirm(prompt: String) -> Bool { false }
    func readSecret(prompt: String) -> String? { nil }
    func readStdin() -> String { "" }
    func execClaude(path: String, token: String, account: String, arguments: [String]) -> String {
        "not started in a test"
    }
}
