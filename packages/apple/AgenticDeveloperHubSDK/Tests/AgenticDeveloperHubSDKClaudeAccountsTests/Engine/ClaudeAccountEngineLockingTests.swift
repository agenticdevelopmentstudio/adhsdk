@testable import AgenticDeveloperHubSDKClaudeAccounts
import AgenticDeveloperHubSDKCore
import XCTest

/// Every operation — a switch, a refresh, saving, forgetting and the reads —
/// holds the credential lock from its read to its write. One ``FakeLog`` shared by the
/// fakes records the order of lock, read, refresh, write and switch.
final class ClaudeAccountEngineLockingTests: XCTestCase {

    /// A saved login that has expired, so a switch to it or a refresh of it
    /// goes to the refresher.
    private let expired = FakeAccounts.login("b@x.com", expiresIn: -60)

    private typealias Fixture = (
        engine: ClaudeAccountEngine, log: FakeLog, lock: FakeLock, vault: FakeVault, live: FakeLiveLogin,
        refresher: FakeRefresher)

    private func fixture(
        _ accounts: [ClaudeSavedAccount], lockTimeout: Duration = .seconds(5),
        liveCredential: ClaudeOAuthCredential? = nil
    ) -> Fixture {
        let log = FakeLog()
        let vault = FakeVault(accounts, log: log)
        let live = FakeLiveLogin(
            identity: ClaudeLoginIdentity(email: "a@x.com", uuid: ""), credential: liveCredential,
            accountBlock: "a@x.com", log: log)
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

    func testSwitchToANameWithOnlyASetupTokenWritesNothing() async throws {
        for requiringMark in [false, true] {
            let token = FakeAccounts.setupToken("c@x.com", unattended: true)
            let fix = fixture([FakeAccounts.login("a@x.com"), token])
            do {
                try await fix.engine.switchTo(account: "c@x.com", requiringMark: requiringMark)
                XCTFail("a setup token is never a login to switch to")
            } catch ClaudeAuthStoreError.noSavedLogin(let name) {
                XCTAssertEqual(name, "c@x.com")
            }
            XCTAssertEqual(fix.log.all, ["lock", "read", "unlock"], "nothing was refreshed, written or switched")
            XCTAssertEqual(fix.live.switchCount, 0)
            XCTAssertEqual(fix.vault.account(token.itemKey), token)
        }
    }

    /// Runs `operation` while another holder has the lock: nothing is read or
    /// written until the holder lets go, then it runs under the lock.
    private func assertWaitsForTheLock(
        _ fix: Fixture, _ name: String,
        _ operation: @escaping @Sendable (ClaudeAccountEngine) async throws -> Void,
        file: StaticString = #filePath, line: UInt = #line
    ) async throws {
        fix.lock.hold()
        let engine = fix.engine
        let waiter = Task { try await operation(engine) }
        try await Task.sleep(for: .milliseconds(50))
        XCTAssertEqual(fix.log.all, [], "\(name) touched the store while another holder had the lock",
                       file: file, line: line)
        fix.lock.release()
        try await waiter.value
        XCTAssertEqual(fix.log.all.first, "lock", "\(name) ran without the lock", file: file, line: line)
        XCTAssertEqual(fix.log.all.last, "unlock", file: file, line: line)
        XCTAssertFalse(fix.lock.isHeld, file: file, line: line)
    }

    func testSaveTokenWaitsForTheLock() async throws {
        let fix = fixture([FakeAccounts.login("a@x.com")])
        try await assertWaitsForTheLock(fix, "saveToken") { try await $0.saveToken(name: "c@x.com", token: "setup-c") }
        XCTAssertEqual(fix.vault.account(FakeAccounts.setupToken("c@x.com").itemKey)?.longLivedToken, "setup-c")
    }

    func testSaveLoginWaitsForTheLock() async throws {
        let fix = fixture([], liveCredential: ClaudeOAuthCredential(accessToken: "live-access", refreshToken: "r"))
        try await assertWaitsForTheLock(fix, "saveLogin") { try await $0.saveLogin() }
        XCTAssertEqual(fix.vault.saved.first?.oauth?.accessToken, "live-access")
    }

    // Reading the store can move records (settle, migrate), so reads wait too.

    func testListingWaitsForTheLock() async throws {
        let fix = fixture([FakeAccounts.login("a@x.com")])
        try await assertWaitsForTheLock(fix, "listing") { _ = try await $0.listing() }
        XCTAssertEqual(fix.log.all, ["lock", "read", "unlock"])
    }

    func testRevealTokenWaitsForTheLock() async throws {
        let token = FakeAccounts.setupToken("c@x.com")
        let fix = fixture([token])
        try await assertWaitsForTheLock(fix, "revealToken") { _ = try await $0.revealToken(itemKey: token.itemKey) }
        XCTAssertEqual(fix.log.all, ["lock", "read", "unlock"])
    }

    func testTokenRunsUnderOneHoldOfTheLock() async throws {
        let fix = fixture([expired])
        try await assertWaitsForTheLock(fix, "token") {
            _ = await $0.token(itemKey: FakeAccounts.login("b@x.com").itemKey, minimumLifetime: 300)
        }
        // The nested refresh re-enters the same hold rather than taking it again.
        XCTAssertEqual(fix.lock.timesTaken, 1)
        XCTAssertEqual(fix.log.all, ["lock", "read", "read", "refresh", "write \(expired.itemKey)", "unlock"])
    }

    func testTokenPastTheLockDeadlineAnswersWithTheLockError() async throws {
        let fix = fixture([expired], lockTimeout: .milliseconds(30))
        fix.lock.hold()
        let answer = await fix.engine.token(itemKey: expired.itemKey, minimumLifetime: 300)
        XCTAssertEqual(answer, .lockUnavailable(ClaudeCredentialLockError.timedOut(
            path: FakeLock.path, waited: .milliseconds(30)).localizedDescription))
        XCTAssertEqual(fix.log.all, [], "nothing is read or refreshed without the lock")
        XCTAssertEqual(fix.refresher.calls, 0)
    }

    func testForgetWaitsForTheLock() async throws {
        let token = FakeAccounts.setupToken("c@x.com")
        let fix = fixture([token])
        try await assertWaitsForTheLock(fix, "forget") { try await $0.forget(itemKey: token.itemKey) }
        XCTAssertNil(fix.vault.account(token.itemKey))
    }
}
