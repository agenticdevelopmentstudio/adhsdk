@testable import AgenticDeveloperHubSDKClaudeAccounts
@testable import AgenticDeveloperHubSDKClaudeAccountsCLI
import AgenticDeveloperHubSDKCore
import Foundation
import XCTest

/// ``ClaudeInProcessTransport`` over fakes: no keychain, no login, no daemon.
/// Its wording and field mapping are the Stenographer custodian's (keychain
/// operations) and daemon's (`token`, `usage`).
final class ClaudeInProcessTransportTests: XCTestCase {

    private typealias Reply = Result<Sessions.ClaudeAccountResponseDTO, ClaudeAccountsTransportError>
    private typealias Request = Sessions.ClaudeAccountRequestDTO

    private let now = FakeAccounts.now.timeIntervalSince1970

    // MARK: - Helpers

    private func transport(
        vault: FakeVault, live: FakeLiveLogin = FakeLiveLogin(), refresher: FakeRefresher = FakeRefresher(),
        lock: FakeLock = FakeLock(), probe: StandInProbe = StandInProbe()
    ) -> ClaudeInProcessTransport {
        ClaudeInProcessTransport(
            engine: FakeAccounts.engine(vault: vault, live: live, refresher: refresher, lock: lock),
            program: .claudeAccounts, send: probe.send)
    }

    private func answer(
        _ reply: Reply, file: StaticString = #filePath, line: UInt = #line
    ) throws -> Sessions.ClaudeAccountResponseDTO {
        switch reply {
        case .success(let response): return response
        case .failure(let error):
            XCTFail("expected success, got \(error.message)", file: file, line: line)
            throw error
        }
    }

    private func refusal(_ reply: Reply, file: StaticString = #filePath, line: UInt = #line) throws -> String {
        switch reply {
        case .failure(.refused(let reason)): return reason
        case .failure(let other):
            XCTFail("expected a refusal, got \(other)", file: file, line: line)
            throw other
        case .success:
            XCTFail("expected a refusal, got success", file: file, line: line)
            throw TransportTestError.unexpectedSuccess
        }
    }

    private func liveAs(_ email: String) -> FakeLiveLogin {
        FakeLiveLogin(identity: ClaudeLoginIdentity(email: email, uuid: ""))
    }

    // MARK: - saved

    func testSavedWithNone() async throws {
        let sut = transport(vault: FakeVault())
        let response = try answer(await sut.send(Request(operation: .saved)))
        XCTAssertEqual(response.saved, [])
    }

    func testSavedWithOne() async throws {
        let sut = transport(vault: FakeVault([FakeAccounts.login("a@x.com")]))
        let response = try answer(await sut.send(Request(operation: .saved)))
        XCTAssertEqual(response.saved?.map(\.itemKey), ["oauth:a@x.com"])
        XCTAssertEqual(response.saved?.first?.name, "a@x.com")
    }

    func testSavedWithSeveralMixedKinds() async throws {
        let vault = FakeVault([
            FakeAccounts.login("a@x.com"), FakeAccounts.setupToken("a@x.com"),
            FakeAccounts.setupToken("b@x.com"), FakeAccounts.login("c@x.com")
        ])
        let sut = transport(vault: vault, live: liveAs("c@x.com"))
        let reply = await sut.send(Request(operation: .saved))
        let saved = try XCTUnwrap(try answer(reply).saved)
        XCTAssertEqual(
            saved.map(\.itemKey), ["oauth:a@x.com", "long-lived:a@x.com", "long-lived:b@x.com", "oauth:c@x.com"])
        XCTAssertEqual(saved.map(\.credentialKind), ["oauth", "long-lived", "long-lived", "oauth"])
        XCTAssertEqual(saved.map(\.isCurrentLogin), [false, false, false, true])
    }

    func testSavedFieldsMatchTheCustodian() async throws {
        let vault = FakeVault([FakeAccounts.login("a@x.com", expiresIn: 3600), FakeAccounts.setupToken("a@x.com")])
        let sut = transport(vault: vault, live: liveAs("a@x.com"))
        let response = try answer(await sut.send(Request(operation: .saved)))
        let added = now - 86_400
        XCTAssertEqual(response.saved, [
            Sessions.ClaudeSavedAccountSummaryDTO(
                name: "a@x.com", credentialKind: "oauth", itemKey: "oauth:a@x.com", addedAt: added,
                expiresAt: now + 3600, refreshExpiresAt: nil, isCurrentLogin: true,
                location: ClaudeKeychainLocation.home(of: .oauth).rawValue, unattended: false),
            Sessions.ClaudeSavedAccountSummaryDTO(
                name: "a@x.com", credentialKind: "long-lived", itemKey: "long-lived:a@x.com", addedAt: added,
                expiresAt: nil, refreshExpiresAt: nil, isCurrentLogin: false,
                location: ClaudeKeychainLocation.home(of: .longLived).rawValue, unattended: false)
        ])
        // The reply carries only `saved`.
        XCTAssertNil(response.message)
        XCTAssertNil(response.accounts)
        XCTAssertNil(response.token)
    }

    // MARK: - switch

    func testSwitchToASavedLogin() async throws {
        let live = liveAs("alice@x.com")
        let sut = transport(vault: FakeVault([FakeAccounts.login("bob@x.com")]), live: live)
        let response = try answer(await sut.send(Request(operation: .switchLogin, account: "bob@x.com")))
        XCTAssertEqual(live.switchCount, 1)
        XCTAssertEqual(response.message, "Claude Code is now logged in as bob@x.com.")
    }

    func testSwitchWithARenewerInstallsWhatItReturns() async throws {
        let live = liveAs("alice@x.com")
        let saved = FakeAccounts.login("bob@x.com")
        let vault = FakeVault([saved])
        let refresher = FakeRefresher()
        let renewed = ClaudeOAuthCredential(
            accessToken: "host-renewed", refreshToken: "host-refresh",
            expiresAt: (now + 8 * 3600) * 1000)
        let seen = RenewerCalls()
        let sut = ClaudeInProcessTransport(
            engine: FakeAccounts.engine(vault: vault, live: live, refresher: refresher),
            program: .claudeAccounts,
            renew: { credential in
                seen.append(credential)
                return .refreshed(renewed)
            },
            send: StandInProbe().send)

        let response = try answer(await sut.send(Request(operation: .switchLogin, account: "bob@x.com")))

        XCTAssertEqual(response.message, "Claude Code is now logged in as bob@x.com.")
        XCTAssertEqual(seen.all, [try XCTUnwrap(saved.oauth)], "the renewer got the saved login")
        XCTAssertEqual(live.switches.first?.to, renewed, "what the renewer returned is installed")
        XCTAssertEqual(vault.account(saved.itemKey)?.oauth, renewed, "and stored")
        XCTAssertEqual(refresher.calls, 0, "the engine's own refresher is not used")
    }

    func testSwitchToAnUnsavedAccountIsRefused() async throws {
        let live = liveAs("alice@x.com")
        let sut = transport(vault: FakeVault([FakeAccounts.login("bob@x.com")]), live: live)
        let reason = try refusal(await sut.send(Request(operation: .switchLogin, account: "nobody@x.com")))
        XCTAssertEqual(reason, ClaudeAuthStoreError.noSavedLogin("nobody@x.com").localizedDescription)
        XCTAssertEqual(live.switchCount, 0)
    }

    func testSwitchToTheActiveAccountIsANoOpSuccess() async throws {
        let live = liveAs("bob@x.com")
        let sut = transport(vault: FakeVault([FakeAccounts.login("bob@x.com")]), live: live)
        let response = try answer(await sut.send(Request(operation: .switchLogin, account: "bob@x.com")))
        XCTAssertEqual(live.switchCount, 0)
        XCTAssertEqual(response.message, "Claude Code is now logged in as bob@x.com.")
    }

    func testSwitchFieldsMatchTheCustodian() async throws {
        let sut = transport(vault: FakeVault([FakeAccounts.login("bob@x.com")]), live: liveAs("alice@x.com"))
        let response = try answer(await sut.send(Request(operation: .switchLogin, account: "bob@x.com")))
        XCTAssertNil(response.saved)
        XCTAssertNil(response.token)
        XCTAssertNil(response.accounts)
        XCTAssertNil(response.custodianConnected)
        XCTAssertNil(response.callerTrust)
        let reason = try refusal(await sut.send(Request(operation: .switchLogin)))
        XCTAssertEqual(reason, "No account named.")
    }

    // MARK: - save token

    func testSaveTokenNew() async throws {
        let vault = FakeVault()
        let sut = transport(vault: vault)
        let response = try answer(await sut.send(Request(operation: .saveToken, account: "a@x.com", token: "tok")))
        XCTAssertEqual(response.message, "Saved a setup token for a@x.com.")
        XCTAssertEqual(vault.account("long-lived:a@x.com")?.longLivedToken, "tok")
    }

    func testSaveTokenReplaces() async throws {
        let vault = FakeVault([FakeAccounts.setupToken("a@x.com", token: "old")])
        let sut = transport(vault: vault)
        _ = try answer(await sut.send(Request(operation: .saveToken, account: "a@x.com", token: "new")))
        XCTAssertEqual(vault.saved.count, 1)
        XCTAssertEqual(vault.account("long-lived:a@x.com")?.longLivedToken, "new")
    }

    func testSaveTokenEmptyIsRefused() async throws {
        let vault = FakeVault()
        let sut = transport(vault: vault)
        let reason = try refusal(await sut.send(Request(operation: .saveToken, account: "a@x.com", token: "")))
        XCTAssertEqual(reason, "Saving a token needs an account name and a token.")
        XCTAssertTrue(vault.saved.isEmpty)
    }

    func testSaveTokenFieldsMatchTheCustodian() async throws {
        let sut = transport(vault: FakeVault())
        let response = try answer(await sut.send(Request(operation: .saveToken, account: "a@x.com", token: "tok")))
        XCTAssertEqual(response.message, "Saved a setup token for a@x.com.")
        XCTAssertNil(response.saved)
        XCTAssertNil(response.token)
        XCTAssertNil(response.accounts)
        for request in [Request(operation: .saveToken, token: "tok"), Request(operation: .saveToken, account: "a")] {
            let reason = try refusal(await sut.send(request))
            XCTAssertEqual(reason, "Saving a token needs an account name and a token.")
        }
    }

    // MARK: - save login

    private func loggedIn(as email: String, uuid: String = "u-1", token: String = "live") -> FakeLiveLogin {
        FakeLiveLogin(
            identity: ClaudeLoginIdentity(email: email, uuid: uuid),
            credential: ClaudeOAuthCredential(
                accessToken: "access-\(token)", refreshToken: "refresh-\(token)",
                expiresAt: (now + 7200) * 1000),
            accountBlock: "block-\(email)")
    }

    func testSaveLoginWithALogin() async throws {
        let vault = FakeVault()
        let sut = transport(vault: vault, live: loggedIn(as: "me@x.com"))
        let response = try answer(await sut.send(Request(operation: .saveLogin)))
        XCTAssertEqual(response.message, "Saved the machine-wide login (me@x.com).")
        let saved = try XCTUnwrap(vault.account("oauth:me@x.com"))
        XCTAssertEqual(saved.oauth?.accessToken, "access-live")
        XCTAssertEqual(saved.identity, "me@x.com")
        XCTAssertEqual(saved.accountUUID, "u-1")
        XCTAssertEqual(saved.configAccount, "block-me@x.com")
    }

    func testSaveLoginWithNoLoginIsRefused() async throws {
        let vault = FakeVault()
        let sut = transport(vault: vault, live: FakeLiveLogin())
        let reason = try refusal(await sut.send(Request(operation: .saveLogin)))
        XCTAssertEqual(reason, ClaudeCredentialBlobError.noLogin.localizedDescription)
        XCTAssertTrue(vault.saved.isEmpty)
    }

    func testSaveLoginReplaces() async throws {
        let vault = FakeVault([FakeAccounts.login("me@x.com")])
        let sut = transport(vault: vault, live: loggedIn(as: "me@x.com", token: "newer"))
        _ = try answer(await sut.send(Request(operation: .saveLogin)))
        XCTAssertEqual(vault.saved.count, 1)
        XCTAssertEqual(vault.account("oauth:me@x.com")?.oauth?.accessToken, "access-newer")
    }

    func testSaveLoginFieldsMatchTheCustodian() async throws {
        let sut = transport(vault: FakeVault(), live: loggedIn(as: "me@x.com"))
        let response = try answer(await sut.send(Request(operation: .saveLogin)))
        XCTAssertEqual(response.message, "Saved the machine-wide login (me@x.com).")
        XCTAssertNil(response.saved)
        XCTAssertNil(response.token)
        XCTAssertNil(response.accounts)
        // An identity that names no email gets the sentence without the parenthesis.
        let anonymous = FakeLiveLogin(
            identity: ClaudeLoginIdentity(email: "", uuid: "u-9"),
            credential: ClaudeOAuthCredential(accessToken: "a", refreshToken: "r", expiresAt: nil),
            accountBlock: "block")
        let other = transport(vault: FakeVault(), live: anonymous)
        let bare = try answer(await other.send(Request(operation: .saveLogin)))
        XCTAssertEqual(bare.message, "Saved the machine-wide login.")
    }

    // MARK: - forget

    func testForgetLoginOnly() async throws {
        let vault = FakeVault([FakeAccounts.login("a@x.com"), FakeAccounts.setupToken("b@x.com")])
        let sut = transport(vault: vault)
        let response = try answer(await sut.send(Request(operation: .forget, account: "a@x.com")))
        XCTAssertEqual(response.message, "Forgot oauth:a@x.com.")
        XCTAssertEqual(vault.saved.map(\.itemKey), ["long-lived:b@x.com"])
    }

    func testForgetTokenOnly() async throws {
        let vault = FakeVault([FakeAccounts.setupToken("a@x.com")])
        let sut = transport(vault: vault)
        let response = try answer(await sut.send(Request(operation: .forget, account: "a@x.com")))
        XCTAssertEqual(response.message, "Forgot long-lived:a@x.com.")
        XCTAssertTrue(vault.saved.isEmpty)
    }

    func testForgetBothWithNoKindIsRefused() async throws {
        let vault = FakeVault([FakeAccounts.login("a@x.com"), FakeAccounts.setupToken("a@x.com")])
        let sut = transport(vault: vault)
        let reason = try refusal(await sut.send(Request(operation: .forget, account: "a@x.com")))
        XCTAssertEqual(reason, "a@x.com has both a login and a setup token saved — say which: --login or --token.")
        XCTAssertEqual(vault.saved.count, 2)
    }

    func testForgetBothWithKindLogin() async throws {
        let vault = FakeVault([FakeAccounts.login("a@x.com"), FakeAccounts.setupToken("a@x.com")])
        let sut = transport(vault: vault)
        let request = Request(operation: .forget, account: "a@x.com", credentialKind: "oauth")
        let response = try answer(await sut.send(request))
        XCTAssertEqual(response.message, "Forgot oauth:a@x.com.")
        XCTAssertEqual(vault.saved.map(\.itemKey), ["long-lived:a@x.com"])
    }

    func testForgetBothWithKindToken() async throws {
        let vault = FakeVault([FakeAccounts.login("a@x.com"), FakeAccounts.setupToken("a@x.com")])
        let sut = transport(vault: vault)
        let request = Request(operation: .forget, account: "a@x.com", credentialKind: "long-lived")
        let response = try answer(await sut.send(request))
        XCTAssertEqual(response.message, "Forgot long-lived:a@x.com.")
        XCTAssertEqual(vault.saved.map(\.itemKey), ["oauth:a@x.com"])
    }

    func testForgetAlreadyForgotten() async throws {
        let vault = FakeVault([FakeAccounts.login("other@x.com")])
        let sut = transport(vault: vault)
        let response = try answer(await sut.send(Request(operation: .forget, account: "gone@x.com")))
        XCTAssertEqual(response.message, "gone@x.com is already forgotten.")
        XCTAssertEqual(vault.saved.count, 1)
    }

    func testForgetKindTheAccountLacks() async throws {
        let vault = FakeVault([FakeAccounts.login("a@x.com")])
        let sut = transport(vault: vault)
        let request = Request(operation: .forget, account: "a@x.com", credentialKind: "long-lived")
        let response = try answer(await sut.send(request))
        XCTAssertEqual(response.message, "a@x.com is already forgotten.")
        XCTAssertEqual(vault.saved.map(\.itemKey), ["oauth:a@x.com"])
    }

    func testForgetFieldsMatchTheCustodian() async throws {
        let vault = FakeVault([FakeAccounts.login("a@x.com")])
        let sut = transport(vault: vault)
        let response = try answer(await sut.send(Request(operation: .forget, account: "a@x.com")))
        XCTAssertEqual(response.message, "Forgot oauth:a@x.com.")
        XCTAssertNil(response.saved)
        XCTAssertNil(response.token)
        XCTAssertNil(response.accounts)
        let reason = try refusal(await sut.send(Request(operation: .forget)))
        XCTAssertEqual(reason, "No account named.")
    }

    // MARK: - token

    func testTokenValid() async throws {
        let refresher = FakeRefresher()
        let sut = transport(vault: FakeVault([FakeAccounts.login("a@x.com", expiresIn: 3600)]), refresher: refresher)
        let request = Request(operation: .token, itemKey: "oauth:a@x.com", minimumLifetime: 60)
        let response = try answer(await sut.send(request))
        XCTAssertEqual(response.token, "access-a@x.com")
        XCTAssertEqual(refresher.calls, 0)
    }

    func testTokenNeedingRefreshGoesThroughTheLock() async throws {
        let refresher = FakeRefresher()
        let lock = FakeLock()
        let vault = FakeVault([FakeAccounts.login("a@x.com", expiresIn: -10)])
        let sut = transport(vault: vault, refresher: refresher, lock: lock)
        let request = Request(operation: .token, itemKey: "oauth:a@x.com", minimumLifetime: 60)
        let response = try answer(await sut.send(request))
        XCTAssertGreaterThanOrEqual(lock.timesTaken, 1)
        XCTAssertEqual(refresher.calls, 1)
        XCTAssertEqual(response.token, "access-1")
        XCTAssertEqual(vault.account("oauth:a@x.com")?.oauth?.accessToken, "access-1")
    }

    func testTokenUnsavedSaysItIsNotSaved() async throws {
        let refresher = FakeRefresher()
        let sut = transport(vault: FakeVault(), refresher: refresher)
        let request = Request(operation: .token, itemKey: "oauth:nobody@x.com", minimumLifetime: 300)
        let reason = try refusal(await sut.send(request))
        // Nothing was refreshed, so the reply must not blame a refresh.
        XCTAssertEqual(reason, "No saved credential is kept under oauth:nobody@x.com.")
        XCTAssertEqual(refresher.calls, 0)
    }

    func testTokenWhileAnotherProcessHoldsTheLockNamesTheLock() async throws {
        let refresher = FakeRefresher()
        let lock = FakeLock()
        lock.hold()
        let engine = FakeAccounts.engine(
            vault: FakeVault([FakeAccounts.login("a@x.com", expiresIn: -10)]), refresher: refresher, lock: lock,
            lockTimeout: .milliseconds(30))
        let sut = ClaudeInProcessTransport(engine: engine, program: .claudeAccounts, send: StandInProbe().send)
        let request = Request(operation: .token, itemKey: "oauth:a@x.com", minimumLifetime: 60)
        let reason = try refusal(await sut.send(request))
        // The waiter hears about the lock, not about a refresh that never ran.
        XCTAssertEqual(reason, ClaudeCredentialLockError.timedOut(
            path: FakeLock.path, waited: .milliseconds(30)).localizedDescription)
        XCTAssertTrue(reason.contains(FakeLock.path))
        XCTAssertFalse(reason.contains("refreshing"))
        XCTAssertEqual(refresher.calls, 0)
    }

    func testTokenWhoseRefreshFailsSaysSo() async throws {
        let refresher = FakeRefresher(failure: URLError(.notConnectedToInternet))
        let sut = transport(vault: FakeVault([FakeAccounts.login("a@x.com", expiresIn: 60)]), refresher: refresher)
        let request = Request(operation: .token, itemKey: "oauth:a@x.com", minimumLifetime: 300)
        let reason = try refusal(await sut.send(request))
        XCTAssertEqual(reason, """
            oauth:a@x.com has no token with 5 minutes of life left, and refreshing it failed — \
            see `claude-accounts usage` for its state.
            """)
        XCTAssertEqual(refresher.calls, 1)
    }

    func testTokenWithNoFloorWhoseRefreshFailsSaysNoUsableToken() async throws {
        let refresher = FakeRefresher(failure: URLError(.notConnectedToInternet))
        let sut = transport(vault: FakeVault([FakeAccounts.login("a@x.com", expiresIn: -60)]), refresher: refresher)
        let reason = try refusal(await sut.send(Request(operation: .token, itemKey: "oauth:a@x.com")))
        XCTAssertEqual(reason, """
            oauth:a@x.com has no usable token, and refreshing it failed — \
            see `claude-accounts usage` for its state.
            """)
    }

    func testTokenFieldsMatchTheDaemon() async throws {
        let vault = FakeVault([FakeAccounts.login("a@x.com"), FakeAccounts.setupToken("b@x.com", token: "setup-b")])
        let sut = transport(vault: vault, live: liveAs("a@x.com"))
        // A setup token is handed out as it is, in a reply carrying only the token.
        let tokenReply = try answer(await sut.send(Request(operation: .token, itemKey: "long-lived:b@x.com")))
        XCTAssertEqual(tokenReply.token, "setup-b")
        XCTAssertNil(tokenReply.message)
        XCTAssertNil(tokenReply.saved)
        // The machine-wide login's token is never handed out.
        let machine = try refusal(await sut.send(Request(operation: .token, itemKey: "oauth:a@x.com")))
        XCTAssertEqual(machine, sut.program.machineLoginReason("oauth:a@x.com"))
        XCTAssertTrue(machine.contains("is the machine-wide login"))
        XCTAssertTrue(machine.contains("`claude-accounts clear`"))
        XCTAssertTrue(machine.contains("`claude-accounts save`"))
        let missing = try refusal(await sut.send(Request(operation: .token)))
        XCTAssertEqual(missing, "No saved credential named.")
    }

    // MARK: - usage

    func testUsageForASavedAccount() async throws {
        let vault = FakeVault([FakeAccounts.login("a@x.com"), FakeAccounts.setupToken("a@x.com")])
        let sut = transport(vault: vault)
        let reply = await sut.send(Request(operation: .usage))
        let accounts = try XCTUnwrap(try answer(reply).accounts)
        XCTAssertEqual(accounts.tokens.map(\.itemKey), ["oauth:a@x.com", "long-lived:a@x.com"])
        XCTAssertEqual(accounts.tokens.map(\.account), ["a@x.com", "a@x.com"])
    }

    func testUsageForAnUnsavedAccountThroughTheCommand() async throws {
        let sut = transport(vault: FakeVault([FakeAccounts.login("alice@x.com")]))
        let out = TransportCapture()
        let err = TransportCapture()
        let code = await ClaudeCommandRun.run(
            arguments: ["usage", "nobody"], program: .claudeAccounts, transport: sut,
            terminal: TransportTerminal(), stdout: ClaudeOutput { out.append($0) },
            stderr: ClaudeOutput { err.append($0) }, now: { FakeAccounts.now })
        XCTAssertNotEqual(code, 0)
        XCTAssertEqual(err.text, "No saved account matches \"nobody\".\n")
        XCTAssertEqual(out.text, "")
    }

    func testUsageWhenTheVaultFailsIsRefused() async throws {
        let vault = FakeVault([FakeAccounts.login("a@x.com")])
        vault.failure = TransportVaultError()
        let probe = StandInProbe()
        let sut = transport(vault: vault, probe: probe)
        let reason = try refusal(await sut.send(Request(operation: .usage)))
        XCTAssertEqual(reason, TransportVaultError().localizedDescription)
        XCTAssertEqual(probe.tokens, [])
    }

    func testUsageFieldsMatchTheDaemon() async throws {
        let vault = FakeVault([
            FakeAccounts.login("fresh@x.com", expiresIn: 3600), FakeAccounts.login("old@x.com", expiresIn: -100),
            FakeAccounts.login("open@x.com", expiresIn: nil), FakeAccounts.setupToken("tok@x.com")
        ])
        // `old@x.com` is refreshed before it is measured; here that fails, so it stays expired.
        let sut = transport(vault: vault, refresher: FakeRefresher(failure: ClaudeOAuthRefreshError.spent))
        let response = try answer(await sut.send(Request(operation: .usage)))
        XCTAssertEqual(response.callerTrust, "in-process")
        XCTAssertEqual(response.callerTrust, ClaudeInProcessTransport.callerTrust)
        XCTAssertEqual(response.custodianConnected, true)
        let accounts = try XCTUnwrap(response.accounts)
        XCTAssertEqual(accounts.quotas.map(\.account), ["fresh@x.com", "old@x.com", "open@x.com", "tok@x.com"])
        XCTAssertEqual(accounts.measuredAt, now)
        XCTAssertEqual(accounts.tokens.map(\.tokenState), [.usable, .expired, .unknown, .unknown])
        let fresh = accounts.tokens[0]
        XCTAssertEqual(fresh.credentialKind, "oauth")
        XCTAssertEqual(try XCTUnwrap(fresh.secondsRemaining), 3600, accuracy: 0.001)
        XCTAssertEqual(try XCTUnwrap(fresh.expiresAt), now + 3600, accuracy: 0.001)
        XCTAssertNil(accounts.tokens[1].secondsRemaining)
        XCTAssertEqual(try XCTUnwrap(accounts.tokens[1].expiresAt), now - 100, accuracy: 0.001)
        XCTAssertNil(accounts.tokens[2].expiresAt)
        XCTAssertEqual(accounts.tokens[3].credentialKind, "long-lived")
        XCTAssertNil(accounts.tokens[3].secondsRemaining)
    }

    // MARK: - owner(ofToken:)

    /// The standalone CLI has no fingerprints file: the transport names the
    /// pinned token's account from the saved tokens themselves.
    func testOwnerNamesTheLoginWhoseAccessTokenItIs() async {
        let sut = transport(vault: FakeVault([FakeAccounts.login("a@x.com"), FakeAccounts.login("b@x.com")]))
        let owner = await sut.owner(ofToken: "access-b@x.com")
        XCTAssertEqual(owner, .account("b@x.com"))
    }

    func testOwnerNamesTheSetupTokensAccount() async {
        let sut = transport(vault: FakeVault([FakeAccounts.login("a@x.com"), FakeAccounts.setupToken("t@x.com")]))
        let owner = await sut.owner(ofToken: "setup-t@x.com")
        XCTAssertEqual(owner, .account("t@x.com"))
    }

    func testOwnerOfATokenNoSavedAccountHoldsIsUnrecognized() async {
        let sut = transport(vault: FakeVault([FakeAccounts.login("a@x.com")]))
        let stranger = await sut.owner(ofToken: "access-nobody")
        let refreshToken = await sut.owner(ofToken: "refresh-a@x.com")
        let empty = await sut.owner(ofToken: "")
        XCTAssertEqual(stranger, .unrecognized)
        XCTAssertEqual(refreshToken, .unrecognized, "only the token a terminal is handed names it")
        XCTAssertEqual(empty, .unrecognized)
    }

    func testOwnerWhenTheVaultFailsIsUnknownNotUnrecognized() async {
        let vault = FakeVault([FakeAccounts.login("a@x.com")])
        vault.failure = TransportVaultError()
        let owner = await transport(vault: vault).owner(ofToken: "access-a@x.com")
        XCTAssertEqual(owner, .unknown)
    }

    func testOwnerReadsTheVaultUnderTheLock() async {
        let lock = FakeLock()
        let sut = transport(vault: FakeVault([FakeAccounts.login("a@x.com")]), lock: lock)
        _ = await sut.owner(ofToken: "access-a@x.com")
        XCTAssertEqual(lock.timesTaken, 1)
    }

    // MARK: - failures

    func testKeychainFailureIsARefusalNotACrash() async throws {
        let vault = FakeVault([FakeAccounts.login("a@x.com")])
        vault.failure = TransportVaultError()
        let sut = transport(vault: vault)
        let expected = TransportVaultError().localizedDescription
        let requests = [
            Request(operation: .saved), Request(operation: .saveToken, account: "a@x.com", token: "t"),
            Request(operation: .forget, account: "a@x.com"), Request(operation: .usage)
        ]
        for request in requests {
            let reason = try refusal(await sut.send(request))
            XCTAssertEqual(reason, expected, "\(request.operation)")
        }
    }

    func testUndecodableOperationIsADefinedRefusal() async throws {
        let sut = transport(vault: FakeVault())
        let reply = await sut.send(encoded: Data("{\"operation\":\"bogus\"}".utf8), using: JSONDecoder())
        let reason = try refusal(reply)
        XCTAssertEqual(reason, "The request didn't decode — is the caller older or newer than this library?")
    }

    // MARK: - refresh

    func testRefreshRefreshesAnExpiredLogin() async throws {
        let refresher = FakeRefresher()
        let vault = FakeVault([FakeAccounts.login("a@x.com", expiresIn: -10)])
        let sut = transport(vault: vault, refresher: refresher)
        let request = Request(operation: .refresh, itemKey: "oauth:a@x.com", minimumLifetime: 60)
        let response = try answer(await sut.send(request))
        XCTAssertEqual(response.message, "Refreshed oauth:a@x.com.")
        XCTAssertEqual(refresher.calls, 1)
        XCTAssertEqual(vault.account("oauth:a@x.com")?.oauth?.accessToken, "access-1")
    }

    func testRefreshOfAFreshLoginSaysNothingWasRefreshed() async throws {
        let refresher = FakeRefresher()
        let sut = transport(vault: FakeVault([FakeAccounts.login("a@x.com", expiresIn: 3600)]), refresher: refresher)
        let request = Request(operation: .refresh, itemKey: "oauth:a@x.com", minimumLifetime: 60)
        let response = try answer(await sut.send(request))
        XCTAssertEqual(response.message, "oauth:a@x.com already has 60 minutes left; nothing refreshed.")
        XCTAssertEqual(refresher.calls, 0)
    }

    func testRefreshOfASetupTokenSaysNothingWasRefreshed() async throws {
        let refresher = FakeRefresher()
        let sut = transport(vault: FakeVault([FakeAccounts.setupToken("a@x.com")]), refresher: refresher)
        let request = Request(operation: .refresh, itemKey: "long-lived:a@x.com", minimumLifetime: 60)
        let response = try answer(await sut.send(request))
        XCTAssertEqual(
            response.message,
            "long-lived:a@x.com is a setup token, which never needs refreshing; nothing refreshed.")
        XCTAssertEqual(refresher.calls, 0)
    }

    func testRefreshOfALoginWithNoExpirySaysNothingWasRefreshed() async throws {
        let refresher = FakeRefresher()
        let sut = transport(vault: FakeVault([FakeAccounts.login("a@x.com", expiresIn: nil)]), refresher: refresher)
        let request = Request(operation: .refresh, itemKey: "oauth:a@x.com", minimumLifetime: 60)
        let response = try answer(await sut.send(request))
        XCTAssertEqual(response.message, "oauth:a@x.com doesn't say when it expires; nothing refreshed.")
        XCTAssertEqual(refresher.calls, 0)
    }

    func testRefreshWhoseWriteFailsSaysTheNewLoginWasNotStored() async throws {
        let refresher = FakeRefresher()
        let vault = FakeVault([FakeAccounts.login("a@x.com", expiresIn: -10)])
        vault.saveFailure = TransportVaultError()
        let sut = transport(vault: vault, refresher: refresher)
        let request = Request(operation: .refresh, itemKey: "oauth:a@x.com", minimumLifetime: 60)
        let response = try answer(await sut.send(request))
        XCTAssertEqual(response.message, """
            Refreshed oauth:a@x.com, but couldn't store the new login in the keychain — \
            the saved copy still holds the old one, whose refresh token is now spent.
            """)
        XCTAssertEqual(refresher.calls, 1)
    }

    func testRefreshOfTheMachineLoginIsRefused() async throws {
        let refresher = FakeRefresher()
        let vault = FakeVault([FakeAccounts.login("a@x.com", expiresIn: -10)])
        let sut = transport(vault: vault, live: liveAs("a@x.com"), refresher: refresher)
        let request = Request(operation: .refresh, itemKey: "oauth:a@x.com", minimumLifetime: 60)
        let reason = try refusal(await sut.send(request))
        XCTAssertEqual(reason, ClaudeAccountEngineError.machineLogin("oauth:a@x.com").localizedDescription)
        XCTAssertEqual(refresher.calls, 0)
    }
}

// MARK: - Private support

private enum TransportTestError: Error { case unexpectedSuccess }

/// The logins a renewer was handed, in order.
private final class RenewerCalls: @unchecked Sendable {
    private let lock = NSLock()
    private var calls: [ClaudeOAuthCredential] = []

    func append(_ credential: ClaudeOAuthCredential) { lock.withLock { calls.append(credential) } }
    var all: [ClaudeOAuthCredential] { lock.withLock { calls } }
}

private struct TransportVaultError: LocalizedError {
    var errorDescription: String? { "The keychain is locked." }
}

private final class TransportCapture: @unchecked Sendable {
    private let lock = NSLock()
    private var buffer = ""

    func append(_ text: String) { lock.withLock { buffer += text } }
    var text: String { lock.withLock { buffer } }
}

/// A terminal with nothing attached: no TTY, no pin, no wrapper.
private struct TransportTerminal: ClaudeTerminal {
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
        "not available in a test"
    }
}
