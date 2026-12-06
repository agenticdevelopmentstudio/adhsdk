@testable import AgenticDeveloperHubSDKClaudeAccounts
import AgenticDeveloperHubSDKCore
import XCTest

/// A switch and a refresh hold the credential lock from their read to their
/// write; every other operation runs without it. One ``FakeLog`` shared by the
/// fakes records the order of lock, read, refresh, write and switch.
final class ClaudeAccountEngineLockingTests: XCTestCase {

    /// A saved login that has expired, so a switch to it or a refresh of it
    /// goes to the refresher.
    private let expired = FakeAccounts.login("b@x.com", expiresIn: -60)

    private func fixture(
        _ accounts: [ClaudeSavedAccount], lockTimeout: Duration = .seconds(5)
    ) -> (engine: ClaudeAccountEngine, log: FakeLog, lock: FakeLock, vault: FakeVault, live: FakeLiveLogin,
          refresher: FakeRefresher) {
        let log = FakeLog()
        let vault = FakeVault(accounts, log: log)
        let live = FakeLiveLogin(identity: ClaudeLoginIdentity(email: "a@x.com", uuid: ""), log: log)
        let refresher = FakeRefresher(log: log)
        let lock = FakeLock(log: log)
        let engine = FakeAccounts.engine(
            vault: vault, live: live, refresher: refresher, lock: lock, lockTimeout: lockTimeout)
        return (engine, log, lock, vault, live, refresher)
    }

    func testSwitchTakesTheLock() async throws {
        let fix = fixture([FakeAccounts.login("a@x.com"), FakeAccounts.login("b@x.com")])
        try await fix.engine.switchTo(account: "b@x.com")
        XCTAssertEqual(fix.lock.timesTaken, 1)
        XCTAssertFalse(fix.lock.isHeld)
    }

    func testRefreshTakesTheLock() async throws {
        let fix = fixture([expired])
        try await fix.engine.refresh(itemKey: expired.itemKey, ensuringLifetime: 300)
        XCTAssertEqual(fix.lock.timesTaken, 1)
        XCTAssertFalse(fix.lock.isHeld)
    }

    func testSwitchHoldsTheLockAcrossReadRenewWrite() async throws {
        let fix = fixture([expired])
        try await fix.engine.switchTo(account: "b@x.com")
        XCTAssertEqual(fix.log.all, ["lock", "read", "refresh", "write \(expired.itemKey)", "switch", "unlock"])
    }

    func testRefreshHoldsTheLockAcrossReadRefreshWrite() async throws {
        let fix = fixture([expired])
        try await fix.engine.refresh(itemKey: expired.itemKey, ensuringLifetime: 300)
        XCTAssertEqual(fix.log.all, ["lock", "read", "refresh", "write \(expired.itemKey)", "unlock"])
    }

    func testTimedOutRefreshReportsTheLockError() async throws {
        let fix = fixture([expired], lockTimeout: .milliseconds(50))
        fix.lock.hold()
        do {
            try await fix.engine.refresh(itemKey: expired.itemKey, ensuringLifetime: 300)
            XCTFail("a refresh that can't have the lock must throw")
        } catch let error as ClaudeCredentialLockError {
            XCTAssertEqual(error, .timedOut(path: FakeLock.path, waited: .milliseconds(50)))
            XCTAssertTrue(error.localizedDescription.contains(FakeLock.path))
        }
        XCTAssertEqual(fix.refresher.calls, 0)
        XCTAssertEqual(fix.vault.account(expired.itemKey), expired)
    }

    func testTimedOutSwitchWritesNothing() async throws {
        let fix = fixture([expired], lockTimeout: .milliseconds(50))
        fix.lock.hold()
        do {
            try await fix.engine.switchTo(account: "b@x.com")
            XCTFail("a switch that can't have the lock must throw")
        } catch is ClaudeCredentialLockError {}
        XCTAssertEqual(fix.log.all, [], "nothing was read, refreshed, written or switched")
        XCTAssertEqual(fix.live.switchCount, 0)
        XCTAssertEqual(fix.vault.account(expired.itemKey), expired)
    }

    func testFailedSwitchReleasesTheLock() async throws {
        let fix = fixture([expired])
        do {
            try await fix.engine.switchTo(account: "nobody@x.com")
            XCTFail("a switch to an unsaved account must throw")
        } catch ClaudeAuthStoreError.noSavedLogin(let name) {
            XCTAssertEqual(name, "nobody@x.com")
        }
        XCTAssertFalse(fix.lock.isHeld)
        XCTAssertEqual(fix.log.all.last, "unlock")
        // The lock is free for the next caller.
        try await fix.engine.refresh(itemKey: expired.itemKey, ensuringLifetime: 300)
        XCTAssertEqual(fix.lock.timesTaken, 2)
    }

    func testListingSavingAndForgettingTakeNoLock() async throws {
        let fix = fixture([FakeAccounts.login("a@x.com")])
        _ = try await fix.engine.listing()
        try await fix.engine.saveToken(name: "c@x.com", token: "setup-c")
        try await fix.engine.forget(itemKey: FakeAccounts.setupToken("c@x.com").itemKey)
        XCTAssertEqual(fix.lock.timesTaken, 0)
    }
}
