import AgenticDeveloperHubSDK
@testable import AgenticDeveloperHubSDKClaudeAccounts
import XCTest

/// What a saved record says about whose login it holds: one saved while nobody
/// was named says nothing, one with another uuid is another account's, and a
/// name in `~/.claude.json` alone doesn't make an account the login in use.
final class ClaudeSavedLoginIdentityTests: XCTestCase {

    private let ann = "a@x.com", bob = "b@x.com"
    private var user: String { NSUserName() }

    private func pair(_ token: String, hours: Double = 8) -> ClaudeOAuthCredential {
        ClaudeOAuthCredential(
            accessToken: "access-\(token)", refreshToken: "refresh-\(token)",
            expiresAt: (FakeAccounts.now.timeIntervalSince1970 + hours * 3600) * 1000)
    }

    private func login(
        _ name: String, _ oauth: ClaudeOAuthCredential, uuid: String? = nil, block: Bool = true,
        unattended: Bool = false
    ) -> ClaudeSavedAccount {
        ClaudeSavedAccount(
            name: name, kind: .oauth, identity: name, accountUUID: uuid ?? "uuid-\(name)", oauth: oauth,
            configAccount: block ? name : nil, unattended: unattended)
    }

    /// The record a save makes while the file names nobody.
    private func anonymous(_ oauth: ClaudeOAuthCredential, unattended: Bool = false) -> ClaudeSavedAccount {
        ClaudeSavedAccount(name: user, kind: .oauth, oauth: oauth, unattended: unattended)
    }

    private func thrown(_ body: () async throws -> Void) async -> (any Error)? {
        do {
            try await body()
            return nil
        } catch { return error }
    }

    // MARK: - A record that names no account

    func testALoginSavedWhileNobodyWasNamedMovesToItsAccountOnceTheFileNamesIt() async throws {
        let mac = FakeMachine(names: "", holds: pair("a"), saved: [])
        _ = try await mac.engine.saveLogin()
        _ = try await mac.engine.setUnattended(true, account: user)
        mac.name(ann)

        let result = try await mac.engine.saveLoginReporting()
        XCTAssertEqual(result.account.name, ann)
        XCTAssertFalse(result.account.unattended, "the mark was given to a login of nobody's")
        XCTAssertEqual(mac.vault.saved.map(\.itemKey), ["oauth:\(ann)"], "two records hold one single-use token")
        XCTAssertEqual(mac.saved(ann), pair("a"))
        XCTAssertEqual(mac.timesWaited, 2, "only the file says whose it is, so each save looks at it twice")
    }

    /// The account's own record goes before the copy: a save that fails loses nothing.
    func testTheRecordNamingNobodyStaysWhenTheAccountsOwnCannotBeStored() async throws {
        let mac = FakeMachine(names: ann, holds: pair("a"), saved: [anonymous(pair("a"))])
        mac.vault.saveFailure = CocoaError(.fileWriteUnknown)
        let error = await thrown { _ = try await mac.engine.saveLogin() }
        XCTAssertNotNil(error)
        XCTAssertEqual(mac.saved(user), pair("a"))
    }

    func testARecordNamingNobodyWithAnotherLoginIsKept() async throws {
        let mac = FakeMachine(names: ann, holds: pair("a"), saved: [anonymous(pair("other"))])
        _ = try await mac.engine.saveLogin()
        XCTAssertEqual(mac.saved(user), pair("other"))
        XCTAssertEqual(mac.saved(ann), pair("a"))
    }

    /// A sync or a switch that files the login makes the same second copy.
    func testASyncAndASwitchThatFileTheLoginLeaveNoSecondCopy() async throws {
        for switches in [false, true] {
            let mac = FakeMachine(
                names: ann, holds: pair("a-new"),
                saved: [login(ann, pair("a", hours: 1)), login(bob, pair("b")), anonymous(pair("a-new"))])
            if switches {
                _ = try await mac.engine.switchTo(account: bob)
            } else {
                _ = try await mac.sync()
            }
            XCTAssertEqual(mac.saved(ann), pair("a-new"))
            XCTAssertNil(mac.saved(user))
        }
    }

    /// A caller that goes on with the records it read must drop the deleted one,
    /// or it pushes a login that is gone and can store its rotation back.
    func testASyncSaysWhichRecordsItDeleted() async throws {
        for saved in ["a", "a-new"] {
            let mac = FakeMachine(
                names: ann, holds: pair("a-new"),
                saved: [login(ann, pair(saved)), login(bob, pair("b")), anonymous(pair("a-new"))])
            let read = try await mac.vault.all()
            let sync = try await mac.syncReporting()
            XCTAssertEqual(sync.removed.map(\.itemKey), ["oauth:\(user)"])
            let left = sync.applied(to: read)
            XCTAssertEqual(left.map(\.itemKey).sorted(), ["oauth:\(ann)", "oauth:\(bob)"])
            XCTAssertEqual(left.first { $0.account.name == ann }?.account.oauth, pair("a-new"))

            let next = try await mac.syncReporting()
            XCTAssertEqual(next.removed.count, 0)
        }
    }

    /// The same key in the other keychain is another record, and stays.
    func testOnlyTheDeletedRecordIsLeftOut() {
        let here = ClaudeAccountKeychainStore.Located(
            account: anonymous(pair("a")), location: .login, itemKey: "oauth:\(user)")
        let there = ClaudeAccountKeychainStore.Located(
            account: anonymous(pair("other")), location: .shared, itemKey: "oauth:\(user)")
        let left = ClaudeLiveLoginSync(saved: nil, removed: [here]).applied(to: [here, there])
        XCTAssertEqual(left.map(\.location), [.shared])
    }

    /// An item under a bare name that couldn't be split holds a login and a setup
    /// token, both addressed by that name.
    func testOnlyTheLoginOfAnUnsplitItemIsBroughtUpToDate() {
        func record(_ account: ClaudeSavedAccount, _ key: String) -> ClaudeAccountKeychainStore.Located {
            .init(account: account, location: .login, itemKey: key)
        }
        let token = ClaudeSavedAccount(name: ann, kind: .longLived, longLivedToken: "setup")
        let read = [record(login(ann, pair("a")), ann), record(token, ann)]
        for key in [ann, "oauth:\(ann)"] {
            let sync = ClaudeLiveLoginSync(saved: record(login(ann, pair("a-new")), key))
            let left = sync.applied(to: read)
            XCTAssertEqual(left.map(\.account.kind), [.oauth, .longLived], key)
            XCTAssertEqual(left.first?.account.oauth, pair("a-new"), key)
        }
    }

    /// A save that is tried again says whose the login was shown to be. Only a
    /// record of the named account's own clears that.
    func testASaveTriedAgainRefusesALoginThatMovedOnFromItsHolder() async throws {
        let mac = FakeMachine(names: ann, holds: pair("b-new"), saved: [login(bob, pair("b"))])
        let error = await thrown { _ = try await mac.engine.saveLogin(heldBy: self.bob) }
        XCTAssertEqual(error as? ClaudeLiveLoginError, .anothersLoginMoved(holder: bob, named: ann))
        XCTAssertEqual(mac.writes, [])

        mac.hold(pair("b"))
        let still = await thrown { _ = try await mac.engine.saveLogin(heldBy: self.bob) }
        XCTAssertEqual(still as? ClaudeLiveLoginError, .anotherAccounts(holder: bob, named: ann))

        let known = FakeMachine(names: ann, holds: pair("a"), saved: [login(ann, pair("a")), login(bob, pair("b"))])
        let saved = try await known.engine.saveLogin(heldBy: bob)
        XCTAssertEqual(saved.oauth, pair("a"))
    }

    /// Ann was never saved: the record naming nobody holds the only copy.
    func testASwitchAwayFromAnUnsavedAccountKeepsTheRecordThatNamesNobody() async throws {
        let mac = FakeMachine(names: ann, holds: pair("a"), saved: [login(bob, pair("b")), anonymous(pair("a"))])
        let outcome = try await mac.engine.switchTo(account: bob)
        XCTAssertEqual(outcome, .switched)
        XCTAssertEqual(mac.saved(user), pair("a"))
    }

    func testARecordNamingNobodyIsStillTheLoginsOwnWhileNobodyIsNamed() async throws {
        let mac = FakeMachine(names: "", holds: pair("a"), saved: [anonymous(pair("a"), unattended: true)])
        let result = try await mac.engine.saveLoginReporting()
        XCTAssertTrue(result.wasSaved)
        XCTAssertEqual(mac.vault.saved.map(\.itemKey), ["oauth:\(user)"])
        XCTAssertEqual(mac.timesWaited, 0)
    }

    /// "Switch to" is said only where that switch works.
    func testARefusalOffersASwitchOnlyToALoginSavedWithItsProfile() async throws {
        for block in [true, false] {
            let mac = FakeMachine(names: ann, holds: pair("b"), saved: [login(bob, pair("b"), block: block)])
            let error = await thrown { _ = try await mac.engine.saveLogin() }
            XCTAssertEqual(
                error as? ClaudeLiveLoginError, .anotherAccounts(holder: bob, named: ann, canSwitch: block))
            XCTAssertEqual(error?.localizedDescription.contains("Switch to"), block)
            let refused = await thrown { _ = try await mac.engine.switchTo(account: self.bob) }
            XCTAssertEqual(refused == nil, block)
        }
    }

    // MARK: - The account the file already names

    /// A crash between the two writes of a switch from A to B.
    private func crashed(marked: Bool = false, block: Bool = true) -> FakeMachine {
        FakeMachine(names: ann, holds: pair("b"), saved: [
            login(ann, pair("a", hours: 1), block: block, unattended: marked), login(bob, pair("b"))
        ])
    }

    func testASwitchToTheNamedAccountInstallsItWhenTheItemHoldsAnothersLogin() async throws {
        let mac = crashed()
        let outcome = try await mac.engine.switchTo(account: ann)
        XCTAssertEqual(outcome, .switched)
        XCTAssertEqual(mac.login?.refreshToken, "refresh-1", "claude went on running as the other account")
        XCTAssertEqual(mac.file, ann)
        XCTAssertEqual(mac.saved(bob), pair("b"))
        let again = try await mac.engine.switchTo(account: ann)
        XCTAssertEqual(again, .alreadyCurrent)
    }

    /// Claude Code refreshes Bob's login while the target is renewed, or while the
    /// switch looks a last time: no record holds the new token, and the file says
    /// Ann. It was shown to be Bob's, so it is never filed as hers or written over.
    func testALoginShownToBeAnothersIsNotTakenForTheNamedAccountsWhenItIsRefreshed() async throws {
        let carl = "c@x.com"
        for (target, isSaved) in [(ann, true), (carl, true), (carl, false)] {
            for refreshes in [true, false] {
                let mac = FakeMachine(
                    names: ann, holds: pair("b"),
                    saved: (isSaved ? [login(ann, pair("a", hours: 1))] : [])
                        + [login(bob, pair("b")), login(carl, pair("c"))])
                let rotated = pair("b-new", hours: 9)
                if refreshes {
                    mac.refresher.during = { mac.hold(rotated) }
                } else {
                    mac.whileSettling = [{ _ in }, { $0.hold(rotated) }]
                }
                let error = await thrown { _ = try await mac.engine.switchTo(account: target) }
                XCTAssertEqual(
                    error as? ClaudeLiveLoginError,
                    .switchLoginMoved(holder: bob, named: ann, isNamedSaved: isSaved), "\(target) \(refreshes)")
                let text = error?.localizedDescription ?? ""
                XCTAssertTrue(text.contains("Log in with `claude` now"), text)
                XCTAssertTrue(text.contains("may be saved under “\(ann)”"), text)
                XCTAssertTrue(text.contains("“\(bob)” may need a new login too"), text)
                XCTAssertEqual(text.contains("then save"), !isSaved, "the app can't save an account it has: \(text)")
                XCTAssertFalse(text.contains("ry again"), text)
                XCTAssertEqual(mac.login, rotated)
                XCTAssertEqual(mac.file, ann)
                let renewed = mac.saved(target)?.refreshToken
                XCTAssertEqual(renewed, "refresh-1", "the target's renewal is kept")
                if target != ann { XCTAssertEqual(mac.saved(ann), isSaved ? pair("a", hours: 1) : nil) }
            }
        }
    }

    func testThatSwitchIsHeldToWhatAnyOtherIs() async throws {
        let unmarked = crashed()
        let mark = await thrown { _ = try await unmarked.engine.switchTo(account: self.ann, requiringMark: true) }
        XCTAssertEqual(mark as? ClaudeAccountEngineError, .notMarked(ann))
        let bare = crashed(block: false)
        let profile = await thrown { _ = try await bare.engine.switchTo(account: self.ann) }
        XCTAssertEqual(profile as? ClaudeAuthStoreError, .noSavedProfile(ann))
        for mac in [unmarked, bare] {
            XCTAssertEqual(mac.login, pair("b"))
            XCTAssertEqual(mac.refresher.calls, 0)
        }
    }

    func testASwitchToTheLoginInUseChangesNothingAndWaitsOnlyForATokenNobodyHolds() async throws {
        for (live, waits) in [("a", 0), ("a-refreshed", 1)] {
            let mac = FakeMachine(names: ann, holds: pair(live), saved: [login(ann, pair("a")), login(bob, pair("b"))])
            let outcome = try await mac.engine.switchTo(account: ann, requiringMark: true)
            XCTAssertEqual(outcome, .alreadyCurrent)
            XCTAssertEqual(mac.timesWaited, waits)
            XCTAssertEqual(mac.login, pair(live))
            XCTAssertEqual(mac.writes, [])
            XCTAssertEqual(mac.refresher.calls, 0)
        }
    }

    func testASwitchToTheNamedAccountInDoubtSaysSo() async throws {
        let moving = FakeMachine(names: ann, holds: pair("b-new"), saved: [login(ann, pair("a"))])
        moving.whileSettling = [{ $0.name("b@x.com") }]
        let changing = await thrown { _ = try await moving.engine.switchTo(account: self.ann) }
        XCTAssertEqual(changing as? ClaudeLiveLoginError, .changing)

        let live = FakeLiveLogin(identity: FakeMachine.identity(ann), credential: pair("a"))
        live.credentialFailure = CocoaError(.fileReadUnknown)
        let engine = FakeAccounts.engine(vault: FakeVault([login(ann, pair("a"))]), live: live)
        let unread = await thrown { _ = try await engine.switchTo(account: self.ann) }
        XCTAssertEqual(unread as? ClaudeAccountEngineError, .currentLoginUnknown("oauth:\(ann)"))
        XCTAssertEqual(live.switchCount, 0)
    }

    // MARK: - Two accounts of one name

    func testASaveNeverReplacesTheLoginOfAnotherAccountOfTheSameName() async throws {
        let old = login(ann, pair("old", hours: 1), uuid: "uuid-before", unattended: true)
        let mac = FakeMachine(names: ann, holds: pair("a"), saved: [old])
        let error = await thrown { _ = try await mac.engine.saveLogin() }
        XCTAssertEqual(error as? ClaudeLiveLoginError, .savedForAnotherAccount(ann))
        XCTAssertEqual(error?.localizedDescription.contains("forget"), true)
        XCTAssertEqual(mac.vault.saved, [old])

        try await mac.engine.forget(itemKey: old.itemKey)
        let saved = try await mac.engine.saveLogin()
        XCTAssertEqual(saved.oauth, pair("a"))
        XCTAssertFalse(saved.unattended, "a mark outlived the credential it was given to")
    }

    /// Such a record with no login in it has nothing to lose, and its mark goes.
    func testARecordOfAnotherAccountWithNoLoginIsReplacedAndLosesItsMark() async throws {
        var empty = login(ann, pair("old"), uuid: "uuid-before", unattended: true)
        empty.oauth = nil
        let mac = FakeMachine(names: ann, holds: pair("a"), saved: [empty])
        let result = try await mac.engine.saveLoginReporting()
        XCTAssertTrue(result.wasSaved)
        XCTAssertEqual(mac.saved(ann), pair("a"))
        XCTAssertFalse(result.account.unattended)
    }

    func testTheRefusalForAnotherAccountOfTheSameNameSaysThat() {
        let text = ClaudeLiveLoginError.anotherAccounts(holder: ann, named: ann).localizedDescription
        XCTAssertTrue(text.contains("another account of that name"), text)
    }
}
