import AgenticDeveloperHubSDKCore
@testable import AgenticDeveloperHubSDKClaudeAccounts
import XCTest

/// Which saved record is the live account's — the one whose refresh token is
/// Claude Code's to spend, and the one a switch away must bring up to date.
final class ClaudeLiveLoginRecordTests: XCTestCase {

    private func located(
        _ name: String, _ kind: ClaudeCredentialKind, identity: String = ""
    ) -> ClaudeAccountKeychainStore.Located {
        let account = ClaudeSavedAccount(name: name, kind: kind, identity: identity)
        return .init(account: account, location: .login, itemKey: account.itemKey)
    }

    func testTheLoginFiledUnderTheLiveNameIsTheLiveRecord() {
        let records = [located("a@x.com", .oauth), located("b@x.com", .oauth)]
        let live = ClaudeLoginIdentity(email: "b@x.com", uuid: "u")
        XCTAssertEqual(
            ClaudeAccountKeychainStore.savedLogin(for: live, in: records)?.account.name, "b@x.com")
    }

    func testASetupTokenUnderTheSameNameIsNeverTheLiveRecord() {
        // A setup token is never refreshed and never installed — syncing the
        // live login into it would turn it into a second login record.
        let records = [located("b@x.com", .longLived), located("b@x.com", .oauth)]
        let live = ClaudeLoginIdentity(email: "b@x.com", uuid: "u")
        XCTAssertEqual(
            ClaudeAccountKeychainStore.savedLogin(for: live, in: records)?.account.kind, .oauth)
    }

    func testARecordRenamedByTheUserIsFoundByTheEmailItWasCapturedFrom() {
        let records = [located("work", .oauth, identity: "b@x.com")]
        let live = ClaudeLoginIdentity(email: "b@x.com", uuid: "u")
        XCTAssertEqual(
            ClaudeAccountKeychainStore.savedLogin(for: live, in: records)?.account.name, "work")
    }

    func testNoLoginMeansNoLiveRecord() {
        let records = [located("", .oauth)]
        XCTAssertNil(ClaudeAccountKeychainStore.savedLogin(for: ClaudeLoginIdentity(), in: records))
    }

    func testTheLiveRecordIsMatchedIgnoringCase() {
        let records = [located("B@X.com", .oauth)]
        let live = ClaudeLoginIdentity(email: "b@x.com", uuid: "")
        XCTAssertEqual(
            ClaudeAccountKeychainStore.savedLogin(for: live, in: records)?.account.name, "B@X.com")
    }

    func testTheUuidOutranksAStaleRecordSharingTheName() {
        // An email reassigned to a new account: the old record still carries the
        // name, but only the one with the live uuid is this login.
        var stale = ClaudeSavedAccount(name: "b@x.com", kind: .oauth, identity: "b@x.com")
        stale.accountUUID = "old"
        var current = ClaudeSavedAccount(name: "work", kind: .oauth, identity: "b@x.com")
        current.accountUUID = "new"
        let records = [stale, current].map {
            ClaudeAccountKeychainStore.Located(account: $0, location: .login, itemKey: $0.itemKey)
        }
        let live = ClaudeLoginIdentity(email: "b@x.com", uuid: "new")
        XCTAssertEqual(
            ClaudeAccountKeychainStore.savedLogin(for: live, in: records)?.account.name, "work")
    }

    // MARK: - Live against saved (whose it is: ClaudeLiveLoginOwnershipTests)

    /// The live pair is the one in use, so it is filed unless the saved one is
    /// known to be later.
    func testOnlyAKnownLaterExpiryMakesAPairNewer() {
        func pair(_ expiresAt: Double?) -> ClaudeOAuthCredential {
            ClaudeOAuthCredential(accessToken: "a", refreshToken: "r", expiresAt: expiresAt)
        }
        XCTAssertTrue(pair(2000).isNewer(than: pair(1000)))
        for (mine, theirs) in [(1000.0, 2000.0), (1000, 1000), (nil, 1000), (1000, nil), (nil, nil)] {
            XCTAssertFalse(pair(mine).isNewer(than: pair(theirs)))
        }
    }

    func testAnAccountThatWasNeverSavedHasNoLiveRecord() {
        // The sync updates an existing record only; saving is autosave's call.
        let records = [located("a@x.com", .oauth)]
        let live = ClaudeLoginIdentity(email: "b@x.com", uuid: "u")
        XCTAssertNil(ClaudeAccountKeychainStore.savedLogin(for: live, in: records))
    }
}
