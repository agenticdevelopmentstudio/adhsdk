import AgenticDeveloperHubSDK
@testable import AgenticDeveloperHubSDKClaudeAccounts
import XCTest

/// Whether a saved login is the one Claude Code uses on this Mac, and what may
/// be done with one that is, or that might be. Its refresh token is single use:
/// whoever spends it second is signed out.
final class ClaudeMachineLoginMatchTests: XCTestCase {

    private let key = "oauth:a@x.com"
    /// The tokens `FakeAccounts.login("a@x.com")` holds.
    private let own = ClaudeOAuthCredential(accessToken: "access-a@x.com", refreshToken: "refresh-a@x.com")
    private let others = ClaudeOAuthCredential(accessToken: "live-access", refreshToken: "live-refresh")
    private let nobody = ClaudeLoginIdentity()
    private let someoneElse = ClaudeLoginIdentity(email: "b@x.com", uuid: "")

    private func live(
        _ identity: ClaudeLoginIdentity, _ credential: ClaudeOAuthCredential?, unreadableFile: Bool = false,
        unreadableLogin: Bool = false, log: FakeLog? = nil
    ) -> FakeLiveLogin {
        let live = FakeLiveLogin(identity: identity, credential: credential, log: log)
        if unreadableFile { live.profileFailure = ClaudeLoginIdentity.ConfigError.unreadable }
        if unreadableLogin { live.credentialFailure = Refused() }
        return live
    }

    private func match(_ live: FakeLiveLogin, _ account: ClaudeSavedAccount? = nil) async -> ClaudeMachineLoginMatch {
        await FakeAccounts.engine(vault: FakeVault(), live: live)
            .machineLoginMatch(account ?? FakeAccounts.login("a@x.com"))
    }

    // MARK: - The answer

    func testTheAccountTheFileNamesIsTheCurrentLogin() async {
        let answer = await match(live(ClaudeLoginIdentity(email: "a@x.com", uuid: ""), others))
        XCTAssertEqual(answer, .named)
    }

    func testTheSameRefreshTokenIsTheCurrentLoginWhoeverTheFileNames() async {
        let rotated = ClaudeOAuthCredential(accessToken: "newer", refreshToken: "refresh-a@x.com")
        for (identity, unreadable) in [(nobody, false), (nobody, true), (someoneElse, false)] {
            let answer = await match(live(identity, rotated, unreadableFile: unreadable))
            XCTAssertEqual(answer, .sameToken(rotated))
        }
    }

    func testTheSameAccessTokenIsEnough() async {
        let sameAccess = ClaudeOAuthCredential(accessToken: "access-a@x.com", refreshToken: "")
        let answer = await match(live(nobody, sameAccess))
        XCTAssertEqual(answer, .sameToken(sameAccess))
    }

    func testTwoEmptyTokensAreNotTheSameToken() async {
        var blank = FakeAccounts.login("a@x.com")
        blank.oauth = ClaudeOAuthCredential(accessToken: "", refreshToken: "")
        let answer = await match(
            live(someoneElse, ClaudeOAuthCredential(accessToken: "", refreshToken: "")), blank)
        XCTAssertEqual(answer, .notCurrent)
    }

    func testAnotherLoginInUseWithNobodyNamedIsUnknown() async {
        for unreadable in [false, true] {
            let answer = await match(live(nobody, others, unreadableFile: unreadable))
            XCTAssertEqual(answer, .unknown)
        }
    }

    func testAMacWithNoClaudeCodeLoginHasNoCurrentLogin() async {
        for unreadable in [false, true] {
            let answer = await match(live(nobody, nil, unreadableFile: unreadable))
            XCTAssertEqual(answer, .notCurrent)
        }
    }

    func testAnotherAccountNamedWithAnotherTokenIsNotThisOne() async {
        let answer = await match(live(someoneElse, others))
        XCTAssertEqual(answer, .notCurrent)
    }

    /// The name alone may be the half of a login that was written last.
    func testAnUnreadableLoginIsUnknownWhoeverTheFileNames() async {
        let named = await match(live(someoneElse, nil, unreadableLogin: true))
        XCTAssertEqual(named, .unknown)
        var anonymous = FakeAccounts.login("a@x.com")
        anonymous.identity = ""
        let unnamedRecord = await match(live(someoneElse, nil, unreadableLogin: true), anonymous)
        XCTAssertEqual(unnamedRecord, .unknown)
        let unnamedFile = await match(live(nobody, nil, unreadableLogin: true))
        XCTAssertEqual(unnamedFile, .unknown)
    }

    func testASetupTokenIsNeverTheCurrentLogin() async {
        let answer = await match(
            live(nobody, others, unreadableFile: true), FakeAccounts.setupToken("a@x.com"))
        XCTAssertEqual(answer, .notCurrent)
    }

    // MARK: - What follows from it

    /// An engine over one login that expired and one record of what happened.
    private func world(_ live: FakeLiveLogin, expiresIn: TimeInterval = -10) -> (
        engine: ClaudeAccountEngine, vault: FakeVault, refresher: FakeRefresher
    ) {
        let vault = FakeVault([FakeAccounts.login("a@x.com", expiresIn: expiresIn, unattended: true)], log: FakeLog())
        let refresher = FakeRefresher()
        return (FakeAccounts.engine(vault: vault, live: live, refresher: refresher), vault, refresher)
    }

    private func assertUntouched(
        _ vault: FakeVault, _ refresher: FakeRefresher, file: StaticString = #filePath, line: UInt = #line
    ) {
        XCTAssertEqual(refresher.calls, 0, "a refresh token was spent", file: file, line: line)
        XCTAssertFalse(vault.log?.all.contains { $0.hasPrefix("write") } ?? true, file: file, line: line)
    }

    func testARefreshOfALoginHoldingTheLiveTokenIsRefused() async {
        let (engine, vault, refresher) = world(live(nobody, own))
        await assertThrows(ClaudeAccountEngineError.machineLogin(key)) {
            _ = try await engine.refresh(itemKey: self.key, ensuringLifetime: 60)
        }
        assertUntouched(vault, refresher)
    }

    func testARefreshThatMightSpendTheLiveTokenIsRefused() async {
        for unreadable in [false, true] {
            let (engine, vault, refresher) = world(live(nobody, others, unreadableFile: unreadable))
            await assertThrows(ClaudeAccountEngineError.currentLoginUnknown(key)) {
                _ = try await engine.refresh(itemKey: self.key, ensuringLifetime: 60)
            }
            assertUntouched(vault, refresher)
        }
    }

    func testATokenOfTheLiveLoginIsNotHandedOut() async {
        let (engine, vault, refresher) = world(live(nobody, own), expiresIn: 3600)
        let answer = await engine.token(itemKey: key, minimumLifetime: 60)
        XCTAssertEqual(answer, .machineLogin)
        assertUntouched(vault, refresher)
    }

    func testATokenThatMightBeTheLiveLoginsIsNotHandedOutHoweverFresh() async {
        for expiresIn in [3600.0, -10] {
            let (engine, vault, refresher) = world(
                live(nobody, others, unreadableFile: true), expiresIn: expiresIn)
            let answer = await engine.token(itemKey: key, minimumLifetime: 60, requiringMark: true)
            XCTAssertEqual(answer, .currentLoginUnknown)
            assertUntouched(vault, refresher)
        }
    }

    func testAMacWithNoClaudeCodeLoginGoesOnWorking() async throws {
        let (engine, _, refresher) = world(live(nobody, nil))
        let answer = await engine.token(itemKey: key, minimumLifetime: 60)
        XCTAssertEqual(answer, .token("access-1"))
        XCTAssertEqual(refresher.calls, 1)
    }

    func testASetupTokenIsHandedOutWhoeverIsLoggedIn() async {
        let engine = FakeAccounts.engine(
            vault: FakeVault([FakeAccounts.setupToken("a@x.com")]),
            live: live(nobody, others, unreadableFile: true, unreadableLogin: true))
        let answer = await engine.token(itemKey: "long-lived:a@x.com", minimumLifetime: 60)
        XCTAssertEqual(answer, .token("setup-a@x.com"))
    }

    /// The credential is already Claude Code's and only the name is wrong, so
    /// the name is put right and nothing is renewed or filed.
    func testASwitchToTheLoginInUseInstallsItWithoutRenewingIt() async throws {
        let live = live(someoneElse, own)
        let (engine, vault, refresher) = world(live)
        let outcome = try await engine.switchTo(account: "a@x.com")
        XCTAssertEqual(outcome, .switched)
        XCTAssertEqual(live.switches.map(\.to), [own])
        XCTAssertEqual(live.switches.map(\.accountBlock), ["a@x.com"])
        XCTAssertEqual(live.outgoing, [nobody], "the login was filed under another account")
        assertUntouched(vault, refresher)
    }

    func testASwitchThatMightSpendTheLiveTokenIsRefused() async {
        let live = live(nobody, others)
        let (engine, vault, refresher) = world(live)
        await assertThrows(ClaudeAccountEngineError.currentLoginUnknown(key)) {
            _ = try await engine.switchTo(account: "a@x.com")
        }
        XCTAssertEqual(live.switchCount, 0)
        assertUntouched(vault, refresher)
    }

    /// The switch has to read that login to edit it, so it could never have
    /// gone through; it stops before the target's refresh token is spent.
    func testASwitchWithAnUnreadableLoginRenewsNothing() async {
        let live = live(someoneElse, nil, unreadableLogin: true)
        let (engine, vault, refresher) = world(live)
        await assertThrows(ClaudeAccountEngineError.currentLoginUnknown(key)) {
            _ = try await engine.switchTo(account: "a@x.com")
        }
        XCTAssertEqual(live.switchCount, 0)
        assertUntouched(vault, refresher)
    }

    func testASwitchWithAnUnreadableFileRenewsNothing() async {
        let live = live(someoneElse, others, unreadableFile: true)
        let (engine, vault, refresher) = world(live)
        await assertThrows(ClaudeLoginIdentity.ConfigError.unreadable) {
            _ = try await engine.switchTo(account: "a@x.com")
        }
        XCTAssertEqual(live.switchCount, 0)
        assertUntouched(vault, refresher)
    }

    // MARK: - Saving the login

    func testAnUnreadableFileSavesNoLogin() async {
        let vault = FakeVault()
        let engine = FakeAccounts.engine(vault: vault, live: live(nobody, own, unreadableFile: true))
        await assertThrows(ClaudeLoginIdentity.ConfigError.unreadable) { _ = try await engine.saveLogin() }
        XCTAssertTrue(vault.saved.isEmpty)
    }

    func testALoginNobodyIsNamedForIsSavedUnderThisMacsUser() async throws {
        let vault = FakeVault()
        _ = try await FakeAccounts.engine(vault: vault, live: live(nobody, own)).saveLogin()
        XCTAssertEqual(vault.saved.map(\.name), [NSUserName()])
    }

    /// The refusal goes to people and logs, so it names the record and no token.
    func testTheRefusalHoldsNoToken() {
        let text = ClaudeAccountEngineError.currentLoginUnknown(key).localizedDescription
        XCTAssertTrue(text.contains(key))
        for token in [own.accessToken, own.refreshToken, others.accessToken] { XCTAssertFalse(text.contains(token)) }
    }

    private func assertThrows<E: Error & Equatable>(
        _ expected: E, file: StaticString = #filePath, line: UInt = #line, _ body: () async throws -> Void
    ) async {
        do {
            try await body()
            XCTFail("nothing was thrown", file: file, line: line)
        } catch {
            XCTAssertEqual(error as? E, expected, "\(error)", file: file, line: line)
        }
    }
}

private struct Refused: Error {}
