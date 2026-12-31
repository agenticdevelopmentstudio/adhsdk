@testable import AgenticDeveloperHubSDKClaudeAccounts
@testable import AgenticDeveloperHubSDKClaudeAccountsCLI
import AgenticDeveloperHubSDK
import Foundation
import XCTest

/// `save-login` with no controlling terminal, as a campaign runs it: it saves,
/// and says whether the login was new or already there.
final class ClaudeSaveLoginCommandTests: XCTestCase {

    private let live = FakeLiveLogin(
        identity: ClaudeLoginIdentity(email: "me@x.com", uuid: "u-1"),
        credential: ClaudeOAuthCredential(accessToken: "live-secret", refreshToken: "live-secret", expiresAt: nil),
        accountBlock: "block")

    func testALoginNotSavedBeforeIsSaved() async {
        let vault = FakeVault([FakeAccounts.login("other@x.com")])
        let ran = await saveLogin(vault: vault, live: live)
        XCTAssertEqual(ran.code, 0, ran.stderr)
        XCTAssertEqual(ran.stdout, "Saved the machine-wide login (me@x.com).\n")
        XCTAssertEqual(vault.account("oauth:me@x.com")?.oauth?.accessToken, "live-secret")
    }

    func testALoginSavedBeforeIsUpdatedAndSaysSo() async {
        let vault = FakeVault([FakeAccounts.login("me@x.com", uuid: "u-1")])
        let ran = await saveLogin(vault: vault, live: live)
        XCTAssertEqual(ran.code, 0, ran.stderr)
        XCTAssertEqual(ran.stdout, "The machine-wide login (me@x.com) was already saved and is now updated.\n")
        XCTAssertEqual(vault.saved.count, 1)
        XCTAssertEqual(vault.account("oauth:me@x.com")?.oauth?.accessToken, "live-secret")
    }

    func testASetupTokenAloneIsNotASavedLogin() async {
        let vault = FakeVault([FakeAccounts.setupToken("me@x.com")])
        let ran = await saveLogin(vault: vault, live: live)
        XCTAssertEqual(ran.stdout, "Saved the machine-wide login (me@x.com).\n")
        XCTAssertEqual(vault.account("long-lived:me@x.com")?.longLivedToken, "setup-me@x.com")
    }

    func testALoginWithNoEmailIsSavedAndThenUpdated() async {
        let nameless = FakeLiveLogin(
            identity: ClaudeLoginIdentity(email: "", uuid: "u-9"),
            credential: ClaudeOAuthCredential(accessToken: "live-secret", refreshToken: "live-secret", expiresAt: nil))
        let vault = FakeVault()
        let first = await saveLogin(vault: vault, live: nameless)
        XCTAssertEqual(first.stdout, "Saved the machine-wide login.\n")
        let second = await saveLogin(vault: vault, live: nameless)
        XCTAssertEqual(second.stdout, "The machine-wide login was already saved and is now updated.\n")
    }

    func testNobodyLoggedInIsAFailureWithTodaysMessage() async {
        let vault = FakeVault()
        let ran = await saveLogin(vault: vault, live: FakeLiveLogin())
        XCTAssertEqual(ran.code, 1)
        XCTAssertEqual(ran.stdout, "")
        XCTAssertEqual(ran.stderr, ClaudeCredentialBlobError.noLogin.localizedDescription + "\n")
        XCTAssertTrue(vault.saved.isEmpty)
    }

    func testAWriteThatFailsSaysNeitherSentenceAndQuotesNoToken() async {
        for saved in [[], [FakeAccounts.login("me@x.com")]] {
            let vault = FakeVault(saved)
            vault.saveFailure = LockedKeychain()
            let ran = await saveLogin(vault: vault, live: live)
            XCTAssertEqual(ran.code, 1)
            XCTAssertEqual(ran.stdout, "")
            XCTAssertEqual(ran.stderr, "The keychain is locked.\n")
        }
    }

    // MARK: - The engine's report

    func testTheReportComesFromTheRecordTheSaveWroteUnderOneHoldOfTheLock() async throws {
        let log = FakeLog()
        let engine = FakeAccounts.engine(
            vault: FakeVault([FakeAccounts.login("me@x.com")], log: log), live: live, lock: FakeLock(log: log))
        let result = try await engine.saveLoginReporting()
        XCTAssertTrue(result.wasSaved)
        XCTAssertEqual(result.account.itemKey, "oauth:me@x.com")
        XCTAssertEqual(log.all, ["lock", "read", "write oauth:me@x.com", "unlock"])
    }

    // MARK: - Harness

    private func saveLogin(
        vault: FakeVault, live: FakeLiveLogin
    ) async -> (code: Int32, stdout: String, stderr: String) {
        let out = FakeLog(), err = FakeLog()
        let transport = ClaudeInProcessTransport(
            engine: FakeAccounts.engine(vault: vault, live: live), send: StandInProbe().send)
        let code = await ClaudeCommandRun.run(
            arguments: ["save-login"], program: .claudeAccounts, transport: transport, terminal: NoTerminal(),
            stdout: ClaudeOutput { out.append($0) }, stderr: ClaudeOutput { err.append($0) })
        let ran = (code: code, stdout: out.all.joined(), stderr: err.all.joined())
        XCTAssertFalse((ran.stdout + ran.stderr).contains("secret"), "a token was printed")
        return ran
    }
}

private struct LockedKeychain: LocalizedError {
    var errorDescription: String? { "The keychain is locked." }
}

private struct NoTerminal: ClaudeTerminal {
    var stdinIsTTY: Bool { false }
    var stdoutIsTTY: Bool { false }
    var hasControllingTerminal: Bool { false }
    var pinnedToken: String? { nil }
    var hasShellWrapper: Bool { false }
    var machineLogin: String { "" }
    func accountName(forToken token: String) -> String { "" }
    func readLine(prompt: String) -> String? { nil }
    func confirm(prompt: String) -> Bool { false }
    func readSecret(prompt: String) -> String? { nil }
    func readStdin() -> String { "" }
    func execClaude(path: String, token: String, account: String, arguments: [String]) -> String {
        "not started in a test"
    }
}
