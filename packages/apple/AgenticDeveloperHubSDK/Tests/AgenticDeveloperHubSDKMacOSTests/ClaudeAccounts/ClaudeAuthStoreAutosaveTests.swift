import AgenticDeveloperHubSDK
@testable import AgenticDeveloperHubSDKClaudeAccounts
@testable import AgenticDeveloperHubSDKMacOS
import Combine
import XCTest

/// An autosave the engine refused, because it could not tell whose login Claude
/// Code holds, is tried again: until it is saved, the next switch overwrites it.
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
        let store = ClaudeAuthStore(
            engine: mac.engine,
            machine: ClaudeAuthMachine(
                identity: { FakeMachine.identity(mac.file) }, configModified: { nil }, isLoggedIn: { true }))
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

    func testOnlyARefusalAboutWhoseTheLoginIsIsTriedAgain() async {
        let mac = refusing(), host = Host()
        mac.vault.failure = Locked()
        let store = store(on: mac, host: host)
        _ = await store.saveCurrentLogin(silentIfAlreadySaved: true)
        let attempts = await tick(store, from: 0, to: 600)
        XCTAssertEqual(attempts, 0)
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
