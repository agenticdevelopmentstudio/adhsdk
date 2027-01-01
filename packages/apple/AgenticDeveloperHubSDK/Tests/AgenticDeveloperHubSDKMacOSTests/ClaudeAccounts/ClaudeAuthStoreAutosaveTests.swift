import AgenticDeveloperHubSDK
@testable import AgenticDeveloperHubSDKClaudeAccounts
@testable import AgenticDeveloperHubSDKMacOS
import Combine
import XCTest

/// An autosave that failed, most often because the engine could not tell whose
/// login Claude Code holds, is tried again: until it is saved, the next switch
/// overwrites it.
@MainActor
final class ClaudeAuthStoreAutosaveTests: XCTestCase {
    private let ann = "a@x.com", bob = "b@x.com"
    private let start = Date()

    private final class Host: ClaudeAuthStoreDelegate {
        var autoSavesLogins = true
        func holdingCredentialRounds(_ body: () async throws -> Void) async throws { try await body() }
        func renewLogin(_ saved: ClaudeOAuthCredential) async -> ClaudeLoginRenewal { .refreshed(saved) }
    }

    private struct Locked: Error {}

    /// What `claude auth` answers.
    private final class Session: @unchecked Sendable {
        private let lock = NSLock()
        private var loggedIn = true, failure: (any Error)?
        var isLoggedIn: Bool {
            get { lock.withLock { loggedIn } }
            set { lock.withLock { loggedIn = newValue } }
        }
        var logoutFailure: (any Error)? {
            get { lock.withLock { failure } }
            set { lock.withLock { failure = newValue } }
        }
        func logOut() throws {
            if let logoutFailure { throw logoutFailure }
            isLoggedIn = false
        }
    }

    private let session = Session()

    private func pair(_ token: String) -> ClaudeOAuthCredential {
        ClaudeOAuthCredential(
            accessToken: "access-\(token)", refreshToken: "refresh-\(token)",
            expiresAt: (FakeAccounts.now.timeIntervalSince1970 + 3600) * 1000)
    }

    /// The file names Ann while the item still holds Bob's saved login.
    private func refusing() -> FakeMachine {
        FakeMachine(names: ann, holds: pair("b"), saved: [
            ClaudeSavedAccount(
                name: bob, kind: .oauth, identity: bob, accountUUID: "uuid-\(bob)", oauth: pair("b"),
                configAccount: bob)
        ])
    }

    private func store(on mac: FakeMachine, host: Host) -> ClaudeAuthStore {
        let session = session
        let store = ClaudeAuthStore(
            engine: mac.engine,
            machine: ClaudeAuthMachine(
                identity: { FakeMachine.identity(mac.file) }, configModified: { nil },
                isLoggedIn: { session.isLoggedIn }, logOut: { try session.logOut() }))
        store.prepare(delegate: host)
        return store
    }

    /// Ticks every three seconds from `from` to `to`, and counts the attempts.
    private func tick(_ store: ClaudeAuthStore, from: Int, to end: Int) async -> Int {
        var attempts = 0
        for second in stride(from: from, through: end, by: 3) {
            store.tick(at: start.addingTimeInterval(Double(second)))
            if let attempt = store.autosaveAttempt {
                attempts += 1
                await attempt.value
            }
        }
        return attempts
    }

    func testARefusedAutosaveIsTriedAgainAndSavesTheLoginOnceItCan() async {
        let mac = refusing(), host = Host()
        let store = store(on: mac, host: host)
        let first = await store.saveCurrentLogin(silentIfAlreadySaved: true)
        XCTAssertFalse(first)
        XCTAssertNotNil(store.lastError)

        mac.hold(pair("a"))
        let attempts = await tick(store, from: 0, to: 30)
        XCTAssertEqual(attempts, 1)
        XCTAssertEqual(mac.saved(ann), pair("a"))
        XCTAssertTrue(store.listing.currentLoginIsSaved)
        XCTAssertNil(store.lastError, "the refusal is over")
    }

    func testAnAutosaveThatGoesOnBeingRefusedIsTriedLessAndLessAndSaysSoOnce() async {
        let mac = refusing(), host = Host()
        let store = store(on: mac, host: host)
        _ = await store.saveCurrentLogin(silentIfAlreadySaved: true)
        let refusal = store.lastError
        var changes = 0
        let watching = store.changes.sink { changes += 1 }

        let attempts = await tick(store, from: 0, to: 3600)
        XCTAssertGreaterThan(attempts, 5)
        XCTAssertLessThan(attempts, 20, "an hour of watcher ticks is 1200")
        XCTAssertEqual(changes, 0, "a retry that is refused redraws nothing")
        XCTAssertEqual(store.lastError, refusal)
        XCTAssertFalse(store.isBusy)
        XCTAssertEqual(mac.writes, [])
        watching.cancel()
    }

    /// A busy lock or a keychain that can't be read is over sooner than a login in
    /// doubt is, whether it comes first or in the middle.
    func testAnyOtherFailureIsTriedAgainToo() async {
        for comesFirst in [true, false] {
            let mac = refusing(), host = Host()
            if comesFirst { mac.vault.failure = Locked() }
            let store = store(on: mac, host: host)
            _ = await store.saveCurrentLogin(silentIfAlreadySaved: true)
            mac.vault.failure = Locked()
            let failed = await tick(store, from: 0, to: 60)
            XCTAssertGreaterThan(failed, 0)

            mac.vault.failure = nil
            mac.hold(pair("a"))
            _ = await tick(store, from: 63, to: 300)
            XCTAssertEqual(mac.saved(ann), pair("a"))
            XCTAssertNil(store.lastError)
        }
    }

    func testARetryThatFailsForAnotherReasonShowsItOnce() async {
        let mac = refusing(), host = Host()
        let store = store(on: mac, host: host)
        _ = await store.saveCurrentLogin(silentIfAlreadySaved: true)
        let first = store.lastError
        var changes = 0
        let watching = store.changes.sink { changes += 1 }

        mac.vault.failure = Locked()
        let attempts = await tick(store, from: 0, to: 600)
        XCTAssertGreaterThan(attempts, 2)
        XCTAssertEqual(store.lastError, Locked().localizedDescription)
        XCTAssertNotEqual(store.lastError, first)
        XCTAssertEqual(changes, 1)
        watching.cancel()
    }

    func testALogoutEndsTheRetries() async {
        let mac = refusing(), host = Host()
        let store = store(on: mac, host: host)
        _ = await store.saveCurrentLogin(silentIfAlreadySaved: true)
        let isOut = await store.logout()
        XCTAssertTrue(isOut)
        // Logged in again as the same account, which the file doesn't show.
        session.isLoggedIn = true
        await store.reload()
        let attempts = await tick(store, from: 0, to: 600)
        XCTAssertEqual(attempts, 0)
        XCTAssertNil(store.lastError)
    }

    func testALogoutThatFailsLeavesTheRetryWaiting() async {
        let mac = refusing(), host = Host()
        let store = store(on: mac, host: host)
        _ = await store.saveCurrentLogin(silentIfAlreadySaved: true)
        session.logoutFailure = Locked()
        _ = await store.logout()
        let attempts = await tick(store, from: 0, to: 60)
        XCTAssertGreaterThan(attempts, 0)
    }

    /// The file goes on naming the account after `claude auth logout`.
    func testALogoutInATerminalEndsTheRetriesWithNoError() async {
        for isNoticed in [true, false] {
            session.isLoggedIn = true
            let mac = refusing(), host = Host()
            let store = store(on: mac, host: host)
            _ = await store.saveCurrentLogin(silentIfAlreadySaved: true)
            session.isLoggedIn = false
            mac.logOut()
            if isNoticed { await store.reload() }
            let attempts = await tick(store, from: 0, to: 600)
            XCTAssertEqual(attempts, isNoticed ? 0 : 1)
            XCTAssertNil(store.lastError)
            XCTAssertFalse(store.isLoggedIn)
        }
    }

    /// Nothing says whether a login that isn't saved at launch was forgotten on
    /// purpose, so it isn't saved until the next login.
    func testALoginThatIsNotSavedAtLaunchIsLeftAlone() async {
        let mac = FakeMachine(names: ann, holds: pair("a"), saved: []), host = Host()
        let store = store(on: mac, host: host)
        await store.reload()
        let attempts = await tick(store, from: 0, to: 600)
        XCTAssertEqual(attempts, 0)
        XCTAssertNil(mac.saved(ann))
    }

    func testALoginSavedAnotherWayAndThenForgottenIsNotSavedAgain() async throws {
        let mac = refusing(), host = Host()
        let store = store(on: mac, host: host)
        _ = await store.saveCurrentLogin(silentIfAlreadySaved: true)
        mac.hold(pair("a"))
        _ = try await mac.engine.saveLogin()
        await store.reload()
        let record = try XCTUnwrap(store.listing.accounts.first { $0.name == ann })
        let isForgotten = await store.forget(record)
        XCTAssertTrue(isForgotten)
        _ = await tick(store, from: 0, to: 600)
        XCTAssertNil(mac.saved(ann))
    }

    func testARetryStopsWhenAutosaveIsTurnedOffOrTheLoginIsSaved() async {
        for turnsOff in [true, false] {
            let mac = refusing(), host = Host()
            let store = store(on: mac, host: host)
            _ = await store.saveCurrentLogin(silentIfAlreadySaved: true)
            if turnsOff {
                host.autoSavesLogins = false
            } else {
                mac.hold(pair("a"))
                _ = try? await mac.engine.saveLogin()
                await store.reload()
            }
            let attempts = await tick(store, from: 0, to: 600)
            XCTAssertEqual(attempts, 0)
        }
    }

    func testASaveSomebodyAskedForIsNotTriedAgain() async {
        let mac = refusing(), host = Host()
        let store = store(on: mac, host: host)
        _ = await store.saveCurrentLogin(silentIfAlreadySaved: false)
        let attempts = await tick(store, from: 0, to: 600)
        XCTAssertEqual(attempts, 0)
    }
}
