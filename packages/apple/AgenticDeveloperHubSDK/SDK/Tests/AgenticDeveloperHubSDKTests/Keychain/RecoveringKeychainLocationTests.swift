import XCTest
@testable import AgenticDeveloperHubSDK

/// Criterion 7.3 (a) and (d) for the one recovery every renamed app's secrets
/// go through: a secret under a retired location is found, the newest
/// retired location wins, it is stored again in the current location, and
/// the old item is left. All in memory; no test touches the real Keychain.
final class RecoveringKeychainLocationTests: XCTestCase {

    private let hubGroup = ["adh.api.token", "adh.api.token.kind", "adh.api.refresh"]

    /// 7.3.3: where two retired locations hold different values, the newest's
    /// (the first listed) is found.
    func test_7_3_3_newestRetiredLocationWins() {
        let current = InMemoryKeychainLocation()
        let newer = InMemoryKeychainLocation(["key": "newer"])
        let older = InMemoryKeychainLocation(["key": "older"])
        let location = RecoveringKeychainLocation(current: current, retired: [newer, older])
        XCTAssertEqual(location.value(forAccount: "key"), "newer")
        XCTAssertEqual(current.value(forAccount: "key"), "newer")
    }

    /// 7.3.8: a secret found in a retired location is stored again in the
    /// current one.
    func test_7_3_8_foundSecretStoredAgainInCurrent() {
        let current = InMemoryKeychainLocation()
        let retired = InMemoryKeychainLocation(["key": "secret"])
        let location = RecoveringKeychainLocation(current: current, retired: [retired])
        XCTAssertEqual(location.value(forAccount: "key"), "secret")
        XCTAssertEqual(current.value(forAccount: "key"), "secret")
        XCTAssertEqual(current.writes, 1)
    }

    /// 7.3.9: the retired item is still there after the recovery.
    func test_7_3_9_retiredItemLeftAfterRecovery() {
        let retired = InMemoryKeychainLocation(["key": "secret"])
        let location = RecoveringKeychainLocation(current: InMemoryKeychainLocation(), retired: [retired])
        _ = location.value(forAccount: "key")
        XCTAssertEqual(retired.value(forAccount: "key"), "secret")
        XCTAssertEqual(retired.writes, 0)
    }

    /// 7.3.10: a second read is answered by the current location and does not
    /// recover again.
    func test_7_3_10_secondReadAnsweredByCurrent() {
        let current = InMemoryKeychainLocation()
        let retired = InMemoryKeychainLocation(["key": "secret"])
        let location = RecoveringKeychainLocation(current: current, retired: [retired])
        XCTAssertEqual(location.value(forAccount: "key"), "secret")
        retired.delete(forAccount: "key")
        XCTAssertEqual(location.value(forAccount: "key"), "secret")
        XCTAssertEqual(current.writes, 1, "recovered once")
    }

    /// 7.3.10: a secret absent everywhere reads nil, exists is false, and
    /// nothing is written anywhere.
    func test_7_3_10_absentEverywhereReadsNilAndWritesNothing() throws {
        let current = InMemoryKeychainLocation()
        let retired = [InMemoryKeychainLocation(), InMemoryKeychainLocation()]
        let location = RecoveringKeychainLocation(current: current, retired: retired)
        XCTAssertNil(location.value(forAccount: "missing"))
        XCTAssertNil(try location.read(forAccount: "missing"))
        XCTAssertFalse(location.exists(forAccount: "missing"))
        XCTAssertEqual(current.writes + retired.map(\.writes).reduce(0, +), 0)
    }

    /// 7.3 (d): a write goes to the current location alone; a delete removes
    /// the retired copies too, so a cleared secret is not recovered again.
    func test_7_3_writeGoesToCurrentAndDeleteClearsRetired() {
        let current = InMemoryKeychainLocation()
        let retired = InMemoryKeychainLocation(["key": "old"])
        let location = RecoveringKeychainLocation(current: current, retired: [retired])
        XCTAssertTrue(location.exists(forAccount: "key"), "a recoverable item counts as present")
        location.set("new", forAccount: "key")
        XCTAssertEqual(retired.value(forAccount: "key"), "old")
        location.delete(forAccount: "key")
        XCTAssertNil(retired.value(forAccount: "key"))
        XCTAssertNil(location.value(forAccount: "key"))
        XCTAssertNil(RecoveringKeychainLocation(current: current, retired: [retired]).value(forAccount: "key"))
    }

    /// 7.3 (c): accounts that go together are recovered together from one
    /// retired location, and never while the current one holds one of them.
    func test_7_3_groupRecoveredTogetherFromOneLocation() {
        let current = InMemoryKeychainLocation()
        let newer = InMemoryKeychainLocation(["adh.api.token": "t-new"])
        let older = InMemoryKeychainLocation([
            "adh.api.token": "t-old", "adh.api.token.kind": "jwt", "adh.api.refresh": "r-old"
        ])
        let location = RecoveringKeychainLocation(current: current, retired: [newer, older], accountGroups: [hubGroup])
        XCTAssertNil(location.value(forAccount: "adh.api.refresh"), "never joined to the older token")
        XCTAssertEqual(current.value(forAccount: "adh.api.token"), "t-new")
        XCTAssertNil(current.value(forAccount: "adh.api.refresh"))

        let signedIn = InMemoryKeychainLocation(["adh.api.token": "api"])
        let other = RecoveringKeychainLocation(current: signedIn, retired: [older], accountGroups: [hubGroup])
        XCTAssertNil(other.value(forAccount: "adh.api.refresh"))
        XCTAssertFalse(other.exists(forAccount: "adh.api.refresh"))
        XCTAssertEqual(signedIn.writes, 0)
    }

    // MARK: - Phase 10

    /// 10.5: a retired read that fails (a locked keychain) is not a search:
    /// the account is searched again on the next read, which recovers it.
    func test_10_5_k_aFailedRetiredReadLeavesTheAccountToSearchAgain() throws {
        let current = InMemoryKeychainLocation()
        let retired = InMemoryKeychainLocation(["key": "secret"])
        retired.failsReads = true
        let location = RecoveringKeychainLocation(current: current, retired: [retired])
        XCTAssertNil(location.value(forAccount: "key"))
        XCTAssertNil(try location.read(forAccount: "key"))
        XCTAssertFalse(location.exists(forAccount: "nothing-anywhere"))

        retired.failsReads = false
        XCTAssertEqual(location.value(forAccount: "key"), "secret")
        XCTAssertEqual(current.value(forAccount: "key"), "secret")
    }

    /// 10.5: a group is never taken from a location where one of its reads
    /// failed; an older location that reads whole is used, as before.
    func test_10_5_k_aLocationWithAFailedReadIsPassedOverWhole() {
        let current = InMemoryKeychainLocation()
        let failing = InMemoryKeychainLocation(["adh.api.token": "t-new", "adh.api.refresh": "r-new"])
        failing.failsReads = true
        let older = InMemoryKeychainLocation(["adh.api.token": "t-old", "adh.api.refresh": "r-old"])
        let location = RecoveringKeychainLocation(
            current: current, retired: [failing, older], accountGroups: [hubGroup])
        XCTAssertEqual(location.value(forAccount: "adh.api.token"), "t-old")
        XCTAssertEqual(current.value(forAccount: "adh.api.refresh"), "r-old")
    }

    /// 10.6: a read-only retired location (one other apps still use) keeps
    /// its item when the secret is deleted, and the ledger keeps a later
    /// location, a later process's included, from recovering it again.
    func test_10_6_k_aReadOnlyLocationKeepsItsItemAndTheLedgerStopsRecovery() {
        let live = InMemoryKeychainLocation(["key": "shared"])
        let ledger = InMemoryRecoveryLedger()
        let location = RecoveringKeychainLocation(
            current: InMemoryKeychainLocation(), retired: [ReadOnlyKeychainLocation(live)], clearedAccounts: ledger)
        XCTAssertEqual(location.value(forAccount: "key"), "shared")
        XCTAssertTrue(location.delete(forAccount: "key"))
        XCTAssertEqual(live.value(forAccount: "key"), "shared", "the live location is never deleted from")
        XCTAssertTrue(ledger.isCleared("key"))

        let nextLaunch = RecoveringKeychainLocation(
            current: InMemoryKeychainLocation(), retired: [ReadOnlyKeychainLocation(live)], clearedAccounts: ledger)
        XCTAssertNil(nextLaunch.value(forAccount: "key"))
        XCTAssertFalse(nextLaunch.exists(forAccount: "key"))
        XCTAssertEqual(live.writes, 0, "nothing is written to the live location")
    }
}

/// A ledger in memory.
private final class InMemoryRecoveryLedger: KeychainRecoveryLedger, @unchecked Sendable {
    private let lock = NSLock()
    private var cleared: Set<String> = []

    func isCleared(_ account: String) -> Bool { lock.withLock { cleared.contains(account) } }
    func markCleared(_ account: String) { _ = lock.withLock { cleared.insert(account) } }
}
