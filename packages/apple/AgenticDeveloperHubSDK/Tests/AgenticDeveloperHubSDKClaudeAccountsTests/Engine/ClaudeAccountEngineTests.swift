@testable import AgenticDeveloperHubSDKClaudeAccounts
import AgenticDeveloperHubSDKCore
import XCTest

/// The engine's operations against fakes: no keychain item, login or token
/// endpoint is reached.
final class ClaudeAccountEngineTests: XCTestCase {

    func testVaultReadWriteDelete() async throws {
        let vault = FakeVault()
        let engine = FakeAccounts.engine(vault: vault)

        let saved = try await engine.saveToken(name: "work", token: "setup-work")
        XCTAssertEqual(vault.account(saved.itemKey)?.longLivedToken, "setup-work")
        let listed = try await engine.listing().accounts
        XCTAssertEqual(listed.map(\.itemKey), [saved.itemKey])

        try await engine.forget(itemKey: saved.itemKey)
        XCTAssertNil(vault.account(saved.itemKey))
        let afterForget = try await engine.listing().accounts
        XCTAssertTrue(afterForget.isEmpty)
    }

    func testListingNoneOneSeveral() async throws {
        let none = try await FakeAccounts.engine(vault: FakeVault()).listing()
        XCTAssertTrue(none.accounts.isEmpty)

        let one = try await FakeAccounts.engine(vault: FakeVault([FakeAccounts.login("a@x.com")])).listing()
        XCTAssertEqual(one.accounts.map(\.name), ["a@x.com"])

        let live = FakeLiveLogin(identity: ClaudeLoginIdentity(email: "b@x.com", uuid: ""))
        let several = try await FakeAccounts.engine(
            vault: FakeVault([
                FakeAccounts.login("a@x.com"), FakeAccounts.login("b@x.com"), FakeAccounts.setupToken("c@x.com")
            ]),
            live: live
        ).listing()
        XCTAssertEqual(several.accounts.map(\.name), ["a@x.com", "b@x.com", "c@x.com"])
        XCTAssertEqual(several.accounts.map(\.isCurrentLogin), [false, true, false])
        XCTAssertEqual(several.accounts.map(\.kind), [.oauth, .oauth, .longLived])
        XCTAssertEqual(several.currentLogin.email, "b@x.com")
    }

    func testSaveTokenStoresALongLivedRecord() async throws {
        let vault = FakeVault([FakeAccounts.login("a@x.com")])
        let engine = FakeAccounts.engine(vault: vault)

        let saved = try await engine.saveToken(name: "a@x.com", token: "sk-ant-oat01-new")

        XCTAssertEqual(saved.kind, .longLived)
        XCTAssertEqual(vault.account(saved.itemKey)?.longLivedToken, "sk-ant-oat01-new")
        // The login under the same name is a separate record and is untouched.
        XCTAssertEqual(vault.saved.count, 2)
        XCTAssertEqual(vault.account(FakeAccounts.login("a@x.com").itemKey), FakeAccounts.login("a@x.com"))

        // Saving again replaces the token rather than adding a record.
        try await engine.saveToken(name: "a@x.com", token: "sk-ant-oat01-newer")
        XCTAssertEqual(vault.saved.count, 2)
        XCTAssertEqual(vault.account(saved.itemKey)?.longLivedToken, "sk-ant-oat01-newer")
    }

    func testSaveLoginStoresTheMachineLogin() async throws {
        let oauth = ClaudeOAuthCredential(accessToken: "live-access", refreshToken: "live-refresh")
        let live = FakeLiveLogin(
            identity: ClaudeLoginIdentity(email: "me@x.com", uuid: "uuid-me"), credential: oauth,
            accountBlock: "{\"emailAddress\":\"me@x.com\"}")
        let vault = FakeVault()

        let saved = try await FakeAccounts.engine(vault: vault, live: live).saveLogin()

        XCTAssertEqual(saved.name, "me@x.com")
        XCTAssertEqual(saved.kind, .oauth)
        let stored = try XCTUnwrap(vault.account(saved.itemKey))
        XCTAssertEqual(stored.oauth, oauth)
        XCTAssertEqual(stored.identity, "me@x.com")
        XCTAssertEqual(stored.accountUUID, "uuid-me")
        XCTAssertEqual(stored.configAccount, "{\"emailAddress\":\"me@x.com\"}")
        XCTAssertEqual(live.switchCount, 0, "saving the login must not change it")
    }

    func testSwitchInstallsTheSavedLogin() async throws {
        let target = FakeAccounts.login("b@x.com")
        let live = FakeLiveLogin(identity: ClaudeLoginIdentity(email: "a@x.com", uuid: ""))
        let vault = FakeVault([FakeAccounts.login("a@x.com"), target])
        let refresher = FakeRefresher()
        let engine = FakeAccounts.engine(vault: vault, live: live, refresher: refresher)

        let outcome = try await engine.switchTo(account: "b@x.com")

        XCTAssertEqual(outcome, .switched)
        XCTAssertEqual(live.switchCount, 1)
        // Renewed first even though its access token had an hour left: the
        // refresh is what proves the refresh token alive.
        XCTAssertEqual(refresher.calls, 1)
        XCTAssertEqual(live.switches.first?.to.accessToken, "access-1", "the renewed login is installed")
        XCTAssertEqual(vault.account(target.itemKey)?.oauth?.accessToken, "access-1", "and stored")
        XCTAssertEqual(live.switches.first?.accountBlock, target.configAccount)
        XCTAssertEqual(live.identity().email, "b@x.com")

        // Switching to the account already logged in is a success that changes nothing.
        let again = try await engine.switchTo(account: "b@x.com")
        XCTAssertEqual(again, .alreadyCurrent)
        XCTAssertEqual(live.switchCount, 1)
    }

    func testSwitchToAUsableLoginWithASpentRefreshTokenChangesNothing() async throws {
        // Its access token has hours left, but its refresh token was rotated
        // elsewhere: installing it would report "login expired" once it lapses.
        let target = FakeAccounts.login("b@x.com", expiresIn: 4 * 3600)
        let live = FakeLiveLogin(identity: ClaudeLoginIdentity(email: "a@x.com", uuid: ""))
        let vault = FakeVault([FakeAccounts.login("a@x.com"), target])
        let refresher = FakeRefresher(failure: ClaudeOAuthRefreshError.spent)
        let engine = FakeAccounts.engine(vault: vault, live: live, refresher: refresher)

        do {
            try await engine.switchTo(account: "b@x.com")
            XCTFail("a switch to a login whose refresh token is spent must throw")
        } catch ClaudeAuthStoreError.savedLoginSpent(let name) {
            XCTAssertEqual(name, "b@x.com")
        }
        XCTAssertEqual(refresher.calls, 1)
        XCTAssertEqual(live.switchCount, 0, "nothing was overwritten")
        XCTAssertEqual(vault.account(target.itemKey), target)
    }

    func testForgetDeletesTheItem() async throws {
        let login = FakeAccounts.login("a@x.com")
        let token = FakeAccounts.setupToken("a@x.com")
        let vault = FakeVault([login, token])

        try await FakeAccounts.engine(vault: vault).forget(itemKey: token.itemKey)

        XCTAssertNil(vault.account(token.itemKey))
        XCTAssertEqual(vault.account(login.itemKey), login, "only the named item goes")
    }

    func testTokenHandsOutASavedToken() async throws {
        let login = FakeAccounts.login("a@x.com", expiresIn: 3600)
        let setup = FakeAccounts.setupToken("b@x.com")
        let refresher = FakeRefresher()
        let engine = FakeAccounts.engine(vault: FakeVault([login, setup]), refresher: refresher)

        let fromLogin = await engine.token(itemKey: login.itemKey, minimumLifetime: 600)
        XCTAssertEqual(fromLogin, .token("access-a@x.com"))
        let fromSetup = await engine.token(itemKey: setup.itemKey, minimumLifetime: 600)
        XCTAssertEqual(fromSetup, .token("setup-b@x.com"))
        XCTAssertEqual(refresher.calls, 0, "a token with enough life left is handed out as saved")
    }
}
