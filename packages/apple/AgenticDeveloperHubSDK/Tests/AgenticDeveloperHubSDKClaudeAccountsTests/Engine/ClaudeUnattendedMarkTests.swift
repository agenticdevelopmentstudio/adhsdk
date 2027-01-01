@testable import AgenticDeveloperHubSDKClaudeAccounts
import AgenticDeveloperHubSDKCore
import Foundation
import XCTest

/// The unattended mark in the saved records and the engine: what sets it, what
/// keeps it, what clears it, and who asks for it.
final class ClaudeUnattendedMarkTests: XCTestCase {

    private struct StoreFailed: Error, Equatable {}

    private let login = "oauth:a@x.com"
    private let setup = "long-lived:a@x.com"

    // MARK: - The stored record

    private func stored(_ mark: String?, kind: String = "oauth", extra: String = "") -> Data {
        let field = mark.map { ",\"unattended\":\($0)" } ?? ""
        return Data("""
            {"name":"a@x.com","kind":"\(kind)","addedAt":7,"identity":"a@x.com","accountUUID":"u-1",\
            "configAccount":"block"\(extra)\(field)}
            """.utf8)
    }

    func testOnlyAPlainTrueReadsAsMarkedAndEveryRecordStillDecodes() throws {
        for (mark, expected) in [
            (nil, false), ("true", true), ("false", false), ("\"yes\"", false), ("1", false), ("null", false),
            ("{}", false)
        ] as [(String?, Bool)] {
            let records = ClaudeSavedAccount.split(storedItem: stored(mark))
            XCTAssertEqual(records.map(\.unattended), [expected], mark ?? "missing")
            XCTAssertEqual(records.first?.accountUUID, "u-1")
        }
    }

    func testTheMarkIsStoredInTheRecord() throws {
        for mark in [true, false] {
            let data = try JSONEncoder().encode(FakeAccounts.login("a@x.com", unattended: mark))
            let fields = try XCTUnwrap(JSONSerialization.jsonObject(with: data) as? [String: Any])
            XCTAssertEqual(fields["unattended"] as? Bool, mark)
            XCTAssertEqual(ClaudeSavedAccount.split(storedItem: data).map(\.unattended), [mark])
        }
    }

    /// The mark is in the saved record alone: marking and unmarking through the
    /// command leave the home folder as it was. Preferences are a rule on the
    /// sources (`ClaudeAccountsSourceRulesTests`).
    func testMarkingThroughTheCommandWritesNoFile() async throws {
        let world = UnattendedWorld([FakeAccounts.login("a@x.com"), FakeAccounts.setupToken("a@x.com")])
        for (command, mark) in [("mark", true), ("unmark", false)] {
            let home = try await TemporaryHome.during {
                let ran = try await world.run([command, "a@x.com"])
                XCTAssertEqual(ran.code, 0, ran.stderr)
            }
            XCTAssertEqual(world.isMarked(login), mark)
            XCTAssertEqual(world.isMarked(setup), mark)
            XCTAssertEqual(home.after, home.before, command)
        }
    }

    /// What Stenographer did before it knew the field.
    func testARecordRewrittenByABuildWithoutTheFieldReadsAsUnmarked() throws {
        struct Older: Codable {
            let name: String, kind: String, addedAt: Double, identity: String, accountUUID: String
            let oauth: ClaudeOAuthCredential?, longLivedToken: String?, configAccount: String?
        }
        let marked = try JSONEncoder().encode(FakeAccounts.login("a@x.com", unattended: true))
        let rewritten = try JSONEncoder().encode(JSONDecoder().decode(Older.self, from: marked))
        let records = ClaudeSavedAccount.split(storedItem: rewritten)
        XCTAssertEqual(records.map(\.unattended), [false])
        XCTAssertEqual(records.first?.oauth, FakeAccounts.login("a@x.com").oauth)
    }

    // MARK: - Records from outside

    private let bothCredentials =
        #","oauth":{"accessToken":"a","refreshToken":"r","scopes":[]},"longLivedToken":"setup""#

    func testAnItemWithBothCredentialsGivesTwoUnmarkedRecords() {
        let records = ClaudeSavedAccount.split(storedItem: stored("true", extra: bothCredentials))
        XCTAssertEqual(records.map(\.kind), [.oauth, .longLived])
        XCTAssertEqual(records.map(\.unattended), [false, false])
    }

    func testAnItemUnderABareNameArrivesUnmarked() {
        let records = ClaudeSavedAccount.records(
            storedItem: stored("true"), itemKey: "a@x.com", isProtected: true)
        XCTAssertEqual(records.map(\.unattended), [false])
        XCTAssertEqual(records.first?.accountUUID, "u-1")
    }

    func testAMarkInTheFileBasedKeychainIsNotBelieved() {
        for (isProtected, expected) in [(false, false), (true, true)] {
            let records = ClaudeSavedAccount.records(
                storedItem: stored("true"), itemKey: login, isProtected: isProtected)
            XCTAssertEqual(records.map(\.unattended), [expected])
        }
    }

    /// What `moveLoginItemsToDataProtection` stores.
    func testAnItemMovedOutOfTheFileBasedKeychainLosesItsMarkAndNothingElse() throws {
        for mark in ["true", "\"yes\"", "1"] {
            let moved = ClaudeSavedAccount.unmarked(storedItem: stored(mark, extra: #","later":{"kept":[1,2]}"#))
            let fields = try XCTUnwrap(JSONSerialization.jsonObject(with: moved) as? NSDictionary)
            let expected = try XCTUnwrap(JSONSerialization.jsonObject(
                with: stored(nil, extra: #","later":{"kept":[1,2]}"#)) as? NSDictionary)
            XCTAssertEqual(fields, expected, mark)
        }
        let plain = stored(nil)
        XCTAssertEqual(ClaudeSavedAccount.unmarked(storedItem: plain), plain)
        let unreadable = Data("not a record".utf8)
        XCTAssertEqual(ClaudeSavedAccount.unmarked(storedItem: unreadable), unreadable)
    }

    // MARK: - Setting it

    func testMarkingIsSeenByALaterEngineAndSoIsUnmarking() async throws {
        let vault = FakeVault([FakeAccounts.login("a@x.com"), FakeAccounts.login("b@x.com")])
        for mark in [true, false] {
            let changed = try await FakeAccounts.engine(vault: vault).setUnattended(mark, account: "a@x.com")
            XCTAssertTrue(changed)
            let listing = try await FakeAccounts.engine(vault: vault).listing()
            XCTAssertEqual(listing.accounts.map(\.unattended), [mark, false])
        }
    }

    func testMarkingSetsEveryRecordUnderTheNameAndNoOther() async throws {
        let log = FakeLog()
        let vault = FakeVault([
            FakeAccounts.login("a@x.com"), FakeAccounts.setupToken("a@x.com"), FakeAccounts.login("b@x.com")
        ], log: log)
        let engine = FakeAccounts.engine(vault: vault)
        for mark in [true, false] {
            let changed = try await engine.setUnattended(mark, account: "a@x.com")
            XCTAssertTrue(changed)
            XCTAssertEqual(vault.saved.map(\.unattended), [mark, mark, false])
        }
        XCTAssertFalse(log.all.contains("write oauth:b@x.com"))
    }

    func testSettingTheMarkARecordHasWritesNothingAndAnUnknownNameThrows() async throws {
        let log = FakeLog()
        let engine = FakeAccounts.engine(
            vault: FakeVault([FakeAccounts.login("a@x.com", unattended: true)], log: log))
        let changed = try await engine.setUnattended(true, account: "a@x.com")
        XCTAssertFalse(changed)
        await assertThrows(ClaudeAccountEngineError.noSuchAccount("nobody")) {
            _ = try await engine.setUnattended(true, account: "nobody")
        }
        XCTAssertEqual(log.all, ["read", "read"])
    }

    func testOnlyTheMarkChangesAndAllOfItIsUnderOneHoldOfTheLock() async throws {
        let log = FakeLog()
        let before = FakeAccounts.login("a@x.com", expiresIn: -60, uuid: "u-1", block: "block")
        let vault = FakeVault([before], log: log)
        let refresher = FakeRefresher(log: log)
        _ = try await FakeAccounts.engine(vault: vault, refresher: refresher, lock: FakeLock(log: log))
            .setUnattended(true, account: "a@x.com")
        XCTAssertEqual(log.all, ["lock", "read", "write \(login)", "read", "unlock"])
        XCTAssertEqual(refresher.calls, 0)
        var expected = before
        expected.unattended = true
        XCTAssertEqual(vault.account(login), expected)
    }

    func testAStoreThatLosesTheMarkIsAnError() async {
        let vault = FakeVault([FakeAccounts.login("a@x.com")])
        vault.rewrite = { account in
            var account = account
            account.unattended = false
            return account
        }
        await assertThrows(ClaudeAccountEngineError.markNotStored("a@x.com")) {
            _ = try await FakeAccounts.engine(vault: vault).setUnattended(true, account: "a@x.com")
        }
    }

    func testABusyLockOrAFailedWriteThrowsAndLeavesTheRecord() async {
        let vault = FakeVault([FakeAccounts.login("a@x.com")])
        let busy = FakeLock()
        busy.hold()
        await assertThrows(ClaudeCredentialLockError.timedOut(path: FakeLock.path, waited: .milliseconds(20))) {
            _ = try await FakeAccounts.engine(vault: vault, lock: busy, lockTimeout: .milliseconds(20))
                .setUnattended(true, account: "a@x.com")
        }
        vault.saveFailure = StoreFailed()
        await assertThrows(StoreFailed()) {
            _ = try await FakeAccounts.engine(vault: vault).setUnattended(true, account: "a@x.com")
        }
        XCTAssertEqual(vault.saved, [FakeAccounts.login("a@x.com")])
    }

    func testAMarkThatStoppedHalfwayIsFinishedByAskingAgain() async throws {
        let vault = FakeVault([FakeAccounts.login("a@x.com"), FakeAccounts.setupToken("a@x.com")])
        vault.saveFailure = StoreFailed()
        vault.savesBeforeFailure = 1
        let engine = FakeAccounts.engine(vault: vault)
        await assertThrows(StoreFailed()) { _ = try await engine.setUnattended(true, account: "a@x.com") }
        XCTAssertEqual(vault.saved.map(\.unattended), [true, false])
        vault.saveFailure = nil
        let changed = try await engine.setUnattended(true, account: "a@x.com")
        XCTAssertTrue(changed)
        XCTAssertEqual(vault.saved.map(\.unattended), [true, true])
    }

    // MARK: - New records and new credentials

    private func liveAs(_ email: String, uuid: String) -> FakeLiveLogin {
        FakeLiveLogin(
            identity: ClaudeLoginIdentity(email: email, uuid: uuid),
            credential: ClaudeOAuthCredential(accessToken: "live", refreshToken: "live-r"), accountBlock: "block")
    }

    func testANewRecordIsUnmarkedEvenWhereAMarkedOneWasForgotten() async throws {
        let vault = FakeVault()
        let engine = FakeAccounts.engine(vault: vault, live: liveAs("a@x.com", uuid: "u-1"))
        for _ in 1...2 {
            let savedLogin = try await engine.saveLogin()
            let savedToken = try await engine.saveToken(name: "a@x.com", token: "setup")
            XCTAssertFalse(savedLogin.unattended)
            XCTAssertFalse(savedToken.unattended)
            _ = try await engine.setUnattended(true, account: "a@x.com")
            try await engine.forget(itemKey: login)
            try await engine.forget(itemKey: setup)
        }
    }

    func testARecordAddedBesideAMarkedOneIsUnmarked() async throws {
        let marked = FakeVault([FakeAccounts.login("a@x.com", uuid: "u-1", unattended: true)])
        _ = try await FakeAccounts.engine(vault: marked).saveToken(name: "a@x.com", token: "setup")
        XCTAssertEqual(marked.account(login)?.unattended, true)
        XCTAssertEqual(marked.account(setup)?.unattended, false)

        let other = FakeVault([FakeAccounts.setupToken("a@x.com", unattended: true)])
        _ = try await FakeAccounts.engine(vault: other, live: liveAs("a@x.com", uuid: "u-1")).saveLogin()
        XCTAssertEqual(other.account(login)?.unattended, false)
        XCTAssertEqual(other.account(setup)?.unattended, true)
    }

    func testAnotherSetupTokenClearsTheMarkAndTheSameOneKeepsIt() async throws {
        let vault = FakeVault([FakeAccounts.setupToken("a@x.com", token: "one", unattended: true)])
        let engine = FakeAccounts.engine(vault: vault)
        _ = try await engine.saveToken(name: "a@x.com", token: "one")
        XCTAssertEqual(vault.account(setup)?.unattended, true)
        _ = try await engine.saveToken(name: "a@x.com", token: "two")
        XCTAssertEqual(vault.account(setup)?.unattended, false)
    }

    func testALoginShownToBeTheSameAccountsKeepsTheMarkAndAnyOtherClearsIt() async throws {
        for (saved, live, kept) in [
            ("u-1", "u-1", true), ("u-1", "", false), ("", "u-1", false), ("", "", false)
        ] {
            let vault = FakeVault([FakeAccounts.login("a@x.com", uuid: saved, unattended: true)])
            let result = try await FakeAccounts.engine(vault: vault, live: liveAs("a@x.com", uuid: live))
                .saveLoginReporting()
            XCTAssertTrue(result.wasSaved)
            XCTAssertEqual(vault.account(login)?.unattended, kept, "saved \(saved), live \(live)")
        }
    }

    /// Two known uuids that differ are two accounts: the mark stays with the
    /// credential it was given to, and the other one is refused, not stored under
    /// it. A record with no login to lose is replaced, and its mark goes.
    func testAnotherAccountsLoginNeverTakesOverAMark() async throws {
        let marked = FakeAccounts.login("a@x.com", uuid: "u-1", unattended: true)
        let vault = FakeVault([marked])
        await assertThrows(ClaudeLiveLoginError.savedForAnotherAccount("a@x.com")) {
            _ = try await FakeAccounts.engine(vault: vault, live: liveAs("a@x.com", uuid: "u-2")).saveLogin()
        }
        XCTAssertEqual(vault.saved, [marked])

        var empty = marked
        empty.oauth = nil
        let bare = FakeVault([empty])
        _ = try await FakeAccounts.engine(vault: bare, live: liveAs("a@x.com", uuid: "u-2")).saveLogin()
        XCTAssertEqual(bare.account(login)?.oauth?.accessToken, "live")
        XCTAssertEqual(bare.account(login)?.unattended, false)
    }

    // MARK: - What keeps it

    func testARefreshAndASwitchThereAndAwayKeepBothMarks() async throws {
        for marks in [(true, false), (false, true)] {
            let vault = FakeVault([
                FakeAccounts.login("a@x.com", expiresIn: -60, unattended: marks.0),
                FakeAccounts.login("b@x.com", unattended: marks.1)
            ])
            let engine = FakeAccounts.engine(vault: vault, live: liveAs("c@x.com", uuid: ""))
            _ = try await engine.refresh(itemKey: login, ensuringLifetime: 600)
            XCTAssertEqual(vault.account(login)?.oauth?.accessToken, "access-1")
            for name in ["a@x.com", "b@x.com", "a@x.com"] {
                let outcome = try await engine.switchTo(account: name)
                XCTAssertEqual(outcome, .switched)
                XCTAssertEqual(vault.saved.map(\.unattended), [marks.0, marks.1])
            }
        }
    }

    /// The filing of an outgoing login and the sync with the live one both
    /// store this.
    func testARecordGivenANewerPairKeepsEverythingElse() {
        let marked = FakeAccounts.login("a@x.com", uuid: "u-1", unattended: true)
        let newer = ClaudeOAuthCredential(accessToken: "newer", refreshToken: "newer-r")
        var expected = marked
        expected.oauth = newer
        XCTAssertEqual(marked.renewed(with: newer), expected)
    }

    func testASetupTokenMovedToEveryMacKeepsItsMark() {
        let account = FakeAccounts.setupToken("a@x.com", unattended: true)
        let placement = ClaudeAccountKeychainStore.Placement(
            of: [.init(account: account, location: .login, itemKey: account.itemKey)], sharedReachable: true
        ) { ClaudeLoginIdentity() }
        XCTAssertEqual(placement.moving.map(\.account), [account])
    }

    // MARK: - Asking for it

    func testASwitchThatRequiresTheMarkRefusesBeforeAnythingIsSpentOrWritten() async throws {
        let log = FakeLog()
        let vault = FakeVault([FakeAccounts.login("a@x.com")], log: log)
        let live = FakeLiveLogin(log: log), refresher = FakeRefresher(log: log)
        let engine = FakeAccounts.engine(vault: vault, live: live, refresher: refresher)
        await assertThrows(ClaudeAccountEngineError.notMarked("a@x.com")) {
            _ = try await engine.switchTo(account: "a@x.com", requiringMark: true)
        }
        XCTAssertEqual(log.all, ["read"])
        let switched = try await engine.switchTo(account: "a@x.com")
        XCTAssertEqual(switched, .switched)
        // Already the machine-wide login: nothing to refuse.
        let again = try await engine.switchTo(account: "a@x.com", requiringMark: true)
        XCTAssertEqual(again, .alreadyCurrent)
    }

    func testATokenThatRequiresTheMarkIsRefusedBeforeAnyRefresh() async {
        let refresher = FakeRefresher()
        let vault = FakeVault([FakeAccounts.login("a@x.com", expiresIn: -60), FakeAccounts.login("b@x.com")])
        let engine = FakeAccounts.engine(vault: vault, live: liveAs("b@x.com", uuid: ""), refresher: refresher)
        let refused = await engine.token(itemKey: login, minimumLifetime: 600, requiringMark: true)
        XCTAssertEqual(refused, .notMarked)
        XCTAssertEqual(refresher.calls, 0)
        let machine = await engine.token(itemKey: "oauth:b@x.com", minimumLifetime: 600, requiringMark: true)
        XCTAssertEqual(machine, .machineLogin)
    }

    func testEachCredentialAnswersForItsOwnMark() async throws {
        for setupMarked in [true, false] {
            let vault = FakeVault([
                FakeAccounts.login("a@x.com", unattended: !setupMarked),
                FakeAccounts.setupToken("a@x.com", token: "setup", unattended: setupMarked)
            ])
            let engine = FakeAccounts.engine(vault: vault)
            let token = await engine.token(itemKey: setup, minimumLifetime: 600, requiringMark: true)
            XCTAssertEqual(token, setupMarked ? .token("setup") : .notMarked)
            if setupMarked {
                await assertThrows(ClaudeAccountEngineError.notMarked("a@x.com")) {
                    _ = try await engine.switchTo(account: "a@x.com", requiringMark: true)
                }
            } else {
                let outcome = try await engine.switchTo(account: "a@x.com", requiringMark: true)
                XCTAssertEqual(outcome, .switched)
            }
        }
    }

    // MARK: - Harness

    private func assertThrows<E: Error & Equatable>(
        _ expected: E, _ body: () async throws -> Void, file: StaticString = #filePath, line: UInt = #line
    ) async {
        do {
            try await body()
            XCTFail("nothing was thrown", file: file, line: line)
        } catch {
            XCTAssertEqual(error as? E, expected, "\(error)", file: file, line: line)
        }
    }
}
