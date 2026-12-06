@testable import AgenticDeveloperHubSDKClaudeAccounts
import AgenticDeveloperHubSDKCore
import XCTest

/// A refresh re-reads the record under the lock and calls the refresher only
/// when the record it finds is still short of the lifetime asked for, so two
/// callers in a row, or a waiter behind another process, spend one token.
/// The lifetime every refresh here asks for.
private let lifetime: TimeInterval = 300

final class ClaudeAccountEngineRefreshTests: XCTestCase {

    func testLoneRefreshCallsTheRefresherOnce() async throws {
        let login = FakeAccounts.login("a@x.com", expiresIn: -60)
        let vault = FakeVault([login])
        let refresher = FakeRefresher()

        let account = try await FakeAccounts.engine(vault: vault, refresher: refresher)
            .refresh(itemKey: login.itemKey, ensuringLifetime: lifetime)

        XCTAssertEqual(refresher.calls, 1)
        XCTAssertEqual(account.oauth?.accessToken, "access-1")
        XCTAssertEqual(vault.account(login.itemKey)?.oauth?.accessToken, "access-1")
    }

    func testRenewedMeanwhilePastLifetimeSkipsTheNetwork() async throws {
        let login = FakeAccounts.login("a@x.com", expiresIn: 3600)
        let refresher = FakeRefresher()

        let account = try await FakeAccounts.engine(vault: FakeVault([login]), refresher: refresher)
            .refresh(itemKey: login.itemKey, ensuringLifetime: lifetime)

        XCTAssertEqual(refresher.calls, 0)
        XCTAssertEqual(account, login)
    }

    func testRenewedMeanwhileShortOfLifetimeStillRefreshes() async throws {
        let login = FakeAccounts.login("a@x.com", expiresIn: 100)
        let refresher = FakeRefresher()

        try await FakeAccounts.engine(vault: FakeVault([login]), refresher: refresher)
            .refresh(itemKey: login.itemKey, ensuringLifetime: lifetime)

        XCTAssertEqual(refresher.calls, 1)
    }

    func testExpiryExactlyAtTheBoundaryIsFresh() async throws {
        let login = FakeAccounts.login("a@x.com", expiresIn: lifetime)
        let refresher = FakeRefresher()

        try await FakeAccounts.engine(vault: FakeVault([login]), refresher: refresher)
            .refresh(itemKey: login.itemKey, ensuringLifetime: lifetime)

        XCTAssertEqual(refresher.calls, 0)
    }

    func testTwoSequentialRefreshesOfOneItemMakeOneCall() async throws {
        let login = FakeAccounts.login("a@x.com", expiresIn: -60)
        let refresher = FakeRefresher()
        let engine = FakeAccounts.engine(vault: FakeVault([login]), refresher: refresher)

        let first = try await engine.refresh(itemKey: login.itemKey, ensuringLifetime: lifetime)
        let second = try await engine.refresh(itemKey: login.itemKey, ensuringLifetime: lifetime)

        XCTAssertEqual(refresher.calls, 1)
        XCTAssertEqual(second, first)
    }

    func testTwoItemsMakeTwoCalls() async throws {
        let one = FakeAccounts.login("a@x.com", expiresIn: -60)
        let two = FakeAccounts.login("b@x.com", expiresIn: -60)
        let refresher = FakeRefresher()
        let engine = FakeAccounts.engine(vault: FakeVault([one, two]), refresher: refresher)

        try await engine.refresh(itemKey: one.itemKey, ensuringLifetime: lifetime)
        try await engine.refresh(itemKey: two.itemKey, ensuringLifetime: lifetime)

        XCTAssertEqual(refresher.calls, 2)
    }

    func testReReadHappensAfterTheLockIsTaken() async throws {
        let login = FakeAccounts.login("a@x.com", expiresIn: -60)
        let vault = FakeVault([login])
        let refresher = FakeRefresher()
        let lock = FakeLock()
        let engine = FakeAccounts.engine(vault: vault, refresher: refresher, lock: lock)

        // Another process holds the lock and renews the record while this
        // refresh waits for it.
        lock.hold()
        let waiter = Task { try await engine.refresh(itemKey: login.itemKey, ensuringLifetime: lifetime) }
        try await Task.sleep(for: .milliseconds(50))
        var renewed = login
        renewed.oauth = ClaudeOAuthCredential(
            accessToken: "renewed-elsewhere", refreshToken: "renewed-refresh",
            expiresAt: (FakeAccounts.now.timeIntervalSince1970 + 3600) * 1000)
        try await vault.save(renewed)
        lock.release()

        let account = try await waiter.value
        XCTAssertEqual(refresher.calls, 0, "the waiter found the other process's renewal")
        XCTAssertEqual(account.oauth?.accessToken, "renewed-elsewhere")
    }

    func testItemGoneThrowsWithNoRefresherCall() async throws {
        let refresher = FakeRefresher()
        do {
            try await FakeAccounts.engine(vault: FakeVault(), refresher: refresher)
                .refresh(itemKey: "oauth:gone@x.com", ensuringLifetime: lifetime)
            XCTFail("refreshing an item that isn't saved must throw")
        } catch let error as ClaudeAccountEngineError {
            XCTAssertEqual(error, .noSuchItem("oauth:gone@x.com"))
        }
        XCTAssertEqual(refresher.calls, 0)
    }

    func testRefresherFailureLeavesTheRecordUnchanged() async throws {
        let login = FakeAccounts.login("a@x.com", expiresIn: -60)
        let vault = FakeVault([login])
        let refresher = FakeRefresher(failure: URLError(.notConnectedToInternet))

        do {
            try await FakeAccounts.engine(vault: vault, refresher: refresher)
                .refresh(itemKey: login.itemKey, ensuringLifetime: lifetime)
            XCTFail("a failed refresh must throw")
        } catch is URLError {}
        XCTAssertEqual(vault.account(login.itemKey), login)
    }

    func testFailedSaveAfterARefreshStillReturnsTheFreshPair() async throws {
        let login = FakeAccounts.login("a@x.com", expiresIn: -60)
        let vault = FakeVault([login])
        vault.saveFailure = URLError(.cannotWriteToFile)
        let refresher = FakeRefresher()

        // The refresh spent the old refresh token; dropping the new pair would
        // leave nothing that works.
        let account = try await FakeAccounts.engine(vault: vault, refresher: refresher)
            .refresh(itemKey: login.itemKey, ensuringLifetime: lifetime)

        XCTAssertEqual(refresher.calls, 1)
        XCTAssertEqual(account.oauth?.accessToken, "access-1")
        XCTAssertEqual(account.oauth?.refreshToken, "refresh-1")
        XCTAssertEqual(vault.account(login.itemKey), login, "the failed write left the record as it was")
    }

    func testRenewedCredentialIsWrittenBeforeRelease() async throws {
        let login = FakeAccounts.login("a@x.com", expiresIn: -60)
        let log = FakeLog()
        let engine = FakeAccounts.engine(
            vault: FakeVault([login], log: log), refresher: FakeRefresher(log: log), lock: FakeLock(log: log))

        try await engine.refresh(itemKey: login.itemKey, ensuringLifetime: lifetime)

        let entries = log.all
        let write = try XCTUnwrap(entries.firstIndex(of: "write \(login.itemKey)"))
        let unlock = try XCTUnwrap(entries.firstIndex(of: "unlock"))
        XCTAssertLessThan(write, unlock)
    }

    func testSecondRequestReturnsTheFirstOnesWrite() async throws {
        let login = FakeAccounts.login("a@x.com", expiresIn: -60)
        let refresher = FakeRefresher()
        refresher.delay = .milliseconds(100)
        let engine = FakeAccounts.engine(vault: FakeVault([login]), refresher: refresher)

        async let first = engine.refresh(itemKey: login.itemKey, ensuringLifetime: lifetime)
        async let second = engine.refresh(itemKey: login.itemKey, ensuringLifetime: lifetime)
        let (one, two) = try await (first, second)

        XCTAssertEqual(refresher.calls, 1)
        XCTAssertEqual(one.oauth?.accessToken, "access-1")
        XCTAssertEqual(two.oauth?.accessToken, "access-1")
    }

    func testRefreshReportingSaysWhatHappened() async throws {
        let expired = FakeAccounts.login("a@x.com", expiresIn: -60)
        let fresh = FakeAccounts.login("b@x.com", expiresIn: 3600)
        let open = FakeAccounts.login("c@x.com", expiresIn: nil)
        let setup = FakeAccounts.setupToken("d@x.com")
        let refresher = FakeRefresher()
        let engine = FakeAccounts.engine(vault: FakeVault([expired, fresh, open, setup]), refresher: refresher)

        let outcomes = try await [expired, fresh, open, setup].asyncMap {
            try await engine.refreshReporting(itemKey: $0.itemKey, ensuringLifetime: lifetime).outcome
        }

        XCTAssertEqual(
            outcomes, [.refreshed(stored: true), .alreadyFresh(secondsLeft: 3600), .unknownExpiry, .setupToken])
        XCTAssertEqual(refresher.calls, 1, "only the expired login reached the token endpoint")
    }

    func testRefreshReportingSaysWhenTheFreshPairWasNotStored() async throws {
        let login = FakeAccounts.login("a@x.com", expiresIn: -60)
        let vault = FakeVault([login])
        vault.saveFailure = URLError(.cannotWriteToFile)

        let result = try await FakeAccounts.engine(vault: vault)
            .refreshReporting(itemKey: login.itemKey, ensuringLifetime: lifetime)

        XCTAssertEqual(result.outcome, .refreshed(stored: false))
        XCTAssertEqual(result.account.oauth?.accessToken, "access-1")
    }

    func testTokenForAnUnsavedItemIsNoSuchItem() async throws {
        let refresher = FakeRefresher()
        let answer = await FakeAccounts.engine(vault: FakeVault(), refresher: refresher)
            .token(itemKey: "oauth:gone@x.com", minimumLifetime: lifetime)
        XCTAssertEqual(answer, .noSuchItem)
        XCTAssertEqual(refresher.calls, 0)
    }

    func testTokenWhoseRefreshFailsIsUnavailable() async throws {
        let login = FakeAccounts.login("a@x.com", expiresIn: -60)
        let refresher = FakeRefresher(failure: URLError(.notConnectedToInternet))
        let answer = await FakeAccounts.engine(vault: FakeVault([login]), refresher: refresher)
            .token(itemKey: login.itemKey, minimumLifetime: lifetime)
        XCTAssertEqual(answer, .unavailable)
    }

    func testMachineLoginIsNeverRefreshed() async throws {
        let login = FakeAccounts.login("a@x.com", expiresIn: -60)
        let live = FakeLiveLogin(identity: ClaudeLoginIdentity(email: "a@x.com", uuid: ""))
        let refresher = FakeRefresher()
        let engine = FakeAccounts.engine(vault: FakeVault([login]), live: live, refresher: refresher)

        do {
            try await engine.refresh(itemKey: login.itemKey, ensuringLifetime: lifetime)
            XCTFail("the machine-wide login must not be refreshed")
        } catch let error as ClaudeAccountEngineError {
            XCTAssertEqual(error, .machineLogin(login.itemKey))
        }
        let answer = await engine.token(itemKey: login.itemKey, minimumLifetime: lifetime)
        XCTAssertEqual(answer, .machineLogin)
        XCTAssertEqual(refresher.calls, 0)
    }
}

private extension Array {
    /// `map` with an async transform, in order.
    func asyncMap<T>(_ transform: (Element) async throws -> T) async rethrows -> [T] {
        var result: [T] = []
        for element in self { result.append(try await transform(element)) }
        return result
    }
}
