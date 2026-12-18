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

    /// 10.5 (round 3: once the back-off has passed): a retired read that
    /// fails (a locked keychain) is not a search: the account is searched
    /// again on a later read, which recovers it.
    func test_10_5_k_aFailedRetiredReadLeavesTheAccountToSearchAgain() throws {
        let current = InMemoryKeychainLocation()
        let retired = InMemoryKeychainLocation(["key": "secret"])
        retired.failsReads = true
        let clock = RecoveryClock()
        let location = RecoveringKeychainLocation(
            current: current, retired: [retired], retryDelay: 60, now: clock.read)
        XCTAssertNil(location.value(forAccount: "key"))
        XCTAssertNil(try location.read(forAccount: "key"))
        XCTAssertFalse(location.exists(forAccount: "nothing-anywhere"))

        retired.failsReads = false
        clock.advance(by: 61)
        XCTAssertEqual(location.value(forAccount: "key"), "secret")
        XCTAssertEqual(current.value(forAccount: "key"), "secret")
    }

    /// 10.5 (round 3: the older location is no longer used): a group is
    /// never taken from a location where one of its reads failed, and the
    /// failure ends the search, so an older location's session never stands
    /// in for the newer one; once the newer reads, its group is recovered.
    func test_10_5_k_aLocationWithAFailedReadIsPassedOverWhole() {
        let current = InMemoryKeychainLocation()
        let failing = InMemoryKeychainLocation(["adh.api.token": "t-new", "adh.api.refresh": "r-new"])
        failing.failsReads = true
        let older = InMemoryKeychainLocation(["adh.api.token": "t-old", "adh.api.refresh": "r-old"])
        let clock = RecoveryClock()
        let location = RecoveringKeychainLocation(
            current: current, retired: [failing, older], accountGroups: [hubGroup], now: clock.read)
        XCTAssertNil(location.value(forAccount: "adh.api.token"))
        XCTAssertNil(current.value(forAccount: "adh.api.refresh"))

        failing.failsReads = false
        clock.advance(by: 61)
        XCTAssertEqual(location.value(forAccount: "adh.api.token"), "t-new")
        XCTAssertEqual(current.value(forAccount: "adh.api.refresh"), "r-new")
    }

    // MARK: - Phase 10 round 3

    /// Round 3, finding 4: a newer retired location whose read fails ends
    /// the search; the older location's stale value is neither returned nor
    /// copied into `current`, where it would mask the newer one for good.
    func test_10_r3_4_k_aFailedNewerLocationNeverLetsAnOlderStaleValueThrough() throws {
        let current = InMemoryKeychainLocation()
        let newer = InMemoryKeychainLocation(["key": "new"])
        newer.failsReads = true
        let older = InMemoryKeychainLocation(["key": "stale"])
        let location = RecoveringKeychainLocation(current: current, retired: [newer, older])
        XCTAssertNil(try location.read(forAccount: "key"))
        XCTAssertNil(location.value(forAccount: "key"))
        XCTAssertNil(current.value(forAccount: "key"), "the stale value was stored in current")
        XCTAssertEqual(older.readCount, 0, "an older location was consulted after a failure")
    }

    /// Round 3, finding 4: a location that fails every time is read at most
    /// once per back-off period, not on every read (each read could prompt).
    func test_10_r3_4_k_aLocationThatAlwaysFailsIsReadOncePerBackOff() {
        let failing = InMemoryKeychainLocation(["key": "secret"])
        failing.failsReads = true
        let clock = RecoveryClock()
        let location = RecoveringKeychainLocation(
            current: InMemoryKeychainLocation(), retired: [failing], retryDelay: 60, now: clock.read)
        for _ in 0..<5 { XCTAssertNil(location.value(forAccount: "key")) }
        XCTAssertEqual(failing.readCount, 1)
        XCTAssertFalse(location.exists(forAccount: "key"), "exists swept the failing location in the back-off")

        clock.advance(by: 59)
        XCTAssertNil(location.value(forAccount: "key"))
        XCTAssertEqual(failing.readCount, 1)

        clock.advance(by: 2)
        XCTAssertNil(location.value(forAccount: "key"))
        XCTAssertEqual(failing.readCount, 2, "the failed location was not tried again after the back-off")
    }

    // MARK: - Phase 10 round 4

    /// Round 4, finding 1: a refused read (a denied prompt, a cancelled
    /// one, a missing entitlement) is an answer: the search ends for good,
    /// so the location is never read (never prompts) again, however long
    /// the process runs, and no older location is consulted in its place.
    func test_10_r4_1_k_aRefusedRetiredReadEndsTheSearchForGood() throws {
        for status in [errSecAuthFailed, errSecUserCanceled, errSecMissingEntitlement] {
            let current = InMemoryKeychainLocation()
            let refusing = InMemoryKeychainLocation(["key": "secret"])
            refusing.failureStatus = status
            let older = InMemoryKeychainLocation(["key": "stale"])
            let clock = RecoveryClock()
            let location = RecoveringKeychainLocation(
                current: current, retired: [refusing, older], retryDelay: 60, now: clock.read)
            XCTAssertNil(try location.read(forAccount: "key"), "status \(status)")
            XCTAssertEqual(refusing.readCount, 1, "status \(status)")

            clock.advance(by: 3600)
            XCTAssertNil(location.value(forAccount: "key"), "status \(status)")
            XCTAssertNil(try location.read(forAccount: "key"), "status \(status)")
            XCTAssertFalse(location.exists(forAccount: "key"), "status \(status)")
            XCTAssertEqual(refusing.readCount, 1, "a refused location was asked again (status \(status))")
            XCTAssertEqual(older.readCount, 0, "an older location was consulted after a refusal (status \(status))")
            XCTAssertNil(current.value(forAccount: "key"), "status \(status)")
        }
    }

    /// Round 4, finding 1: a refusal of one account of a group ends the
    /// whole group's search for good, even when another of its reads only
    /// failed in passing.
    func test_10_r4_1_k_aRefusalInAGroupEndsTheGroupsSearch() {
        let refusing = InMemoryKeychainLocation(["adh.api.token": "t", "adh.api.refresh": "r"])
        refusing.failRead(ofAccount: "adh.api.token", status: errSecInteractionNotAllowed)
        refusing.failRead(ofAccount: "adh.api.refresh", status: errSecUserCanceled)
        let clock = RecoveryClock()
        let location = RecoveringKeychainLocation(
            current: InMemoryKeychainLocation(), retired: [refusing], accountGroups: [hubGroup],
            retryDelay: 60, now: clock.read)
        XCTAssertNil(location.value(forAccount: "adh.api.token"))
        let reads = refusing.readCount
        clock.advance(by: 120)
        XCTAssertNil(location.value(forAccount: "adh.api.token"))
        XCTAssertNil(location.value(forAccount: "adh.api.refresh"))
        XCTAssertEqual(refusing.readCount, reads, "a group with a refused read was searched again")
    }

    /// Round 4, finding 1: a passing failure (a locked keychain, the
    /// Keychain unavailable) keeps the 60 s back-off and is searched again
    /// after it, recovering the secret.
    func test_10_r4_1_k_aTransientFailureKeepsTheBackOff() {
        for status in [errSecInteractionNotAllowed, errSecNotAvailable] {
            let current = InMemoryKeychainLocation()
            let retired = InMemoryKeychainLocation(["key": "secret"])
            retired.failureStatus = status
            let clock = RecoveryClock()
            let location = RecoveringKeychainLocation(
                current: current, retired: [retired], retryDelay: 60, now: clock.read)
            XCTAssertNil(location.value(forAccount: "key"), "status \(status)")
            clock.advance(by: 30)
            XCTAssertNil(location.value(forAccount: "key"), "status \(status)")
            XCTAssertEqual(retired.readCount, 1, "status \(status)")

            retired.failureStatus = nil
            clock.advance(by: 31)
            XCTAssertEqual(location.value(forAccount: "key"), "secret", "status \(status)")
            XCTAssertEqual(current.value(forAccount: "key"), "secret", "status \(status)")
        }
    }

    /// Round 4, finding 1: the one classification. Only a locked keychain
    /// (`errSecInteractionNotAllowed`) and an unreachable Keychain
    /// (`errSecNotAvailable`) pass; every other status is an answer; an
    /// error with no status is taken to pass.
    func test_10_r4_1_k_onlyLockedAndUnavailableStatusesPass() {
        XCTAssertTrue(KeychainReadError(status: errSecInteractionNotAllowed).isTransient)
        XCTAssertTrue(KeychainReadError(status: errSecNotAvailable).isTransient)
        for status in [errSecAuthFailed, errSecUserCanceled, errSecMissingEntitlement, errSecDecode, errSecParam] {
            XCTAssertFalse(KeychainReadError(status: status).isTransient, "status \(status)")
            XCTAssertFalse(KeychainReadError.isTransient(KeychainReadError(status: status)), "status \(status)")
        }
        XCTAssertTrue(KeychainReadError.isTransient(CocoaError(.fileReadUnknown)))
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

/// A settable clock for the recovery's back-off.
private final class RecoveryClock: @unchecked Sendable {
    private let lock = NSLock()
    private var time = Date(timeIntervalSinceReferenceDate: 0)

    var read: @Sendable () -> Date { { [self] in lock.withLock { time } } }

    func advance(by seconds: TimeInterval) {
        lock.withLock { time.addTimeInterval(seconds) }
    }
}
