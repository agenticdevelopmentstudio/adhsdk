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
    private var start = Date()

    /// The store sets a retry's time by the clock, and XCTest makes every test's
    /// instance long before it runs.
    override func setUp() async throws { start = Date() }

    private final class Host: ClaudeAuthStoreDelegate {
        var autoSavesLogins = true
        func holdingCredentialRounds(_ body: () async throws -> Void) async throws { try await body() }
        func renewLogin(_ saved: ClaudeOAuthCredential) async -> ClaudeLoginRenewal { .refreshed(saved) }
    }

    private struct Locked: Error {}

    /// What `claude auth` answers.
    private final class Session: @unchecked Sendable {
        private let lock = NSLock()
        private var loggedIn: Bool? = true, failure: (any Error)?
        private var meanwhile: (@Sendable () async -> Void)?, asked: (@Sendable () async -> Void)?
        /// Nil when the check itself fails.
        var isLoggedIn: Bool? {
            get { lock.withLock { loggedIn } }
            set { lock.withLock { loggedIn = newValue } }
        }
        var logoutFailure: (any Error)? {
            get { lock.withLock { failure } }
            set { lock.withLock { failure = newValue } }
        }
        /// What goes on while `claude auth logout` runs.
        var duringLogout: (@Sendable () async -> Void)? {
            get { lock.withLock { meanwhile } }
            set { lock.withLock { meanwhile = newValue } }
        }
        /// What goes on during the next login check.
        var duringNextCheck: (@Sendable () async -> Void)? {
            get { lock.withLock { asked } }
            set { lock.withLock { asked = newValue } }
        }
        func check() async -> Bool? {
            let meanwhile = duringNextCheck
            duringNextCheck = nil
            await meanwhile?()
            return isLoggedIn
        }
        func logOut() async throws {
            await duringLogout?()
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

    /// Ann's login, refused while an older account's of her name is saved. Forgetting
    /// that one lets it be saved.
    private func refusingUntilForgotten() -> FakeMachine {
        FakeMachine(names: ann, holds: pair("a"), saved: [
            ClaudeSavedAccount(
                name: ann, kind: .oauth, identity: ann, accountUUID: "uuid-before", oauth: pair("old"))
        ])
    }

    private func forgetTheOlder(on mac: FakeMachine) async {
        do { try await mac.engine.forget(itemKey: "oauth:\(ann)") } catch { XCTFail("\(error)") }
    }

    private func store(on mac: FakeMachine, host: Host) -> ClaudeAuthStore {
        let session = session
        let store = ClaudeAuthStore(
            engine: mac.engine,
            machine: ClaudeAuthMachine(
                identity: { FakeMachine.identity(mac.file) }, configModified: { nil },
                isLoggedIn: { await session.check() }, logOut: { try await session.logOut() }))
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

    /// A `/login` from Bob to Ann whose file half was written first: the autosave it
    /// set off was refused, because the item still holds Bob's login.
    func testARefusedAutosaveIsTriedAgainAndSavesTheLoginOnceItCan() async {
        for landsAfter in [0, 90] {
            let mac = refusing(), host = Host()
            let store = await storeSeeingAChange(on: mac, host: host)
            XCTAssertEqual(
                store.lastError, ClaudeLiveLoginError.anotherAccounts(holder: bob, named: ann).localizedDescription)
            _ = await tick(store, from: 0, to: landsAfter)

            mac.hold(pair("a"))
            let attempts = await tick(store, from: landsAfter + 3, to: 600)
            XCTAssertEqual(attempts, 1, "saved by the first try after it landed")
            XCTAssertEqual(mac.saved(ann), pair("a"))
            XCTAssertEqual(mac.saved(bob), pair("b"))
            XCTAssertTrue(store.listing.currentLoginIsSaved)
            XCTAssertNil(store.lastError, "the refusal is over")
        }
    }

    /// Opening the accounts panel reloads, and that is where the refusal is read.
    func testAWaitingRefusalIsStillShownAfterAReloadUntilItIsOver() async {
        for isSaved in [true, false] {
            session.isLoggedIn = true
            let mac = refusing(), host = Host()
            let store = store(on: mac, host: host)
            _ = await store.saveCurrentLogin(silentIfAlreadySaved: true)
            let refusal = ClaudeLiveLoginError.anotherAccounts(holder: bob, named: ann).localizedDescription
            for _ in 1...2 {
                await store.reload()
                XCTAssertEqual(store.lastError, refusal)
            }
            mac.vault.failure = Locked()
            await store.reload()
            XCTAssertEqual(store.lastError, Locked().localizedDescription, "a read that fails comes first")
            mac.vault.failure = nil
            await store.reload()
            XCTAssertEqual(store.lastError, refusal)

            if isSaved {
                mac.hold(pair("a"))
                let saved = await store.saveCurrentLogin(silentIfAlreadySaved: false)
                XCTAssertTrue(saved)
            } else {
                session.isLoggedIn = false
                mac.logOut()
            }
            await store.reload()
            XCTAssertNil(store.lastError)
        }
    }

    /// A logout in a terminal in those two minutes may be the login still on its way,
    /// so the retries go on, but a refusal from before it is over. It comes back with
    /// the login it is about.
    func testARefusalIsNotShownWhileClaudeCodeIsLoggedOut() async {
        for isNoticedByAReload in [true, false] {
            session.isLoggedIn = true
            let mac = refusing(), host = Host()
            let store = await storeSeeingAChange(on: mac, host: host)
            let refusal = ClaudeLiveLoginError.anotherAccounts(holder: bob, named: ann).localizedDescription
            await store.reload()
            XCTAssertEqual(store.lastError, refusal)

            session.isLoggedIn = false
            mac.logOut()
            if isNoticedByAReload {
                await store.reload()
                XCTAssertNil(store.lastError)
            }
            _ = await tick(store, from: 0, to: 20)
            XCTAssertNil(store.lastError, "noticed by a reload: \(isNoticedByAReload)")
            XCTAssertNotNil(store.autosaveRetry)

            session.isLoggedIn = true
            mac.hold(pair("b"))
            _ = await tick(store, from: 23, to: 80)
            XCTAssertEqual(store.lastError, refusal)
            mac.hold(pair("a"))
            _ = await tick(store, from: 83, to: 140)
            XCTAssertEqual(mac.saved(ann), pair("a"))
            XCTAssertNil(store.lastError)
        }
    }

    /// The two minutes are the login's, whoever asks for a save meanwhile.
    func testASaveAskedForWhileALoginIsLandingLeavesItItsTime() async {
        let mac = refusing(), host = Host()
        let store = await storeSeeingAChange(on: mac, host: host)
        let isSaved = await store.saveCurrentLogin(silentIfAlreadySaved: true)
        XCTAssertFalse(isSaved)
        mac.hold(pair("a"))
        _ = await tick(store, from: 0, to: 600)
        XCTAssertEqual(mac.saved(ann), pair("a"))
    }

    /// Later than that, a token that moved is Bob's login, refreshed. What the
    /// message asks for works, through either way the app has to save.
    func testALoginThatMovesAfterTheWaitForOneIsRefusedUntilItIsSavedByHand() async {
        for isSilent in [true, false] {
            let mac = refusing(), host = Host()
            let store = await storeSeeingAChange(on: mac, host: host)
            _ = await tick(store, from: 0, to: 120)
            mac.hold(pair("b-new"))
            let attempts = await tick(store, from: 123, to: 3600)
            XCTAssertGreaterThan(attempts, 2)
            XCTAssertNil(mac.saved(ann), "Bob's login was saved as Ann's")
            XCTAssertEqual(
                store.lastError,
                ClaudeLiveLoginError.anothersLoginMoved(holder: bob, named: ann).localizedDescription)

            mac.hold(pair("a"))
            _ = await tick(store, from: 3603, to: 7200)
            XCTAssertNil(mac.saved(ann), "nothing tells a retry that this one is Ann's")
            let isSaved = await store.saveCurrentLogin(silentIfAlreadySaved: isSilent)
            XCTAssertTrue(isSaved)
            XCTAssertEqual(mac.saved(ann), pair("a"))
            XCTAssertNil(store.lastError)
            let after = await tick(store, from: 7203, to: 9000)
            XCTAssertEqual(after, 0)
        }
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
            let store = await storeSeeingAChange(on: mac, host: host)
            mac.vault.failure = Locked()
            let failed = await tick(store, from: 0, to: 20)
            XCTAssertEqual(failed, 1)

            mac.vault.failure = nil
            let refused = await tick(store, from: 23, to: 60)
            XCTAssertEqual(refused, 1, "Bob's login is still there")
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

    /// The retry fails for the reason the logout just took off the screen.
    func testARetryThatFailsDuringALogoutLeavesNoErrorBehind() async {
        let mac = refusing(), host = Host()
        let store = store(on: mac, host: host)
        _ = await store.saveCurrentLogin(silentIfAlreadySaved: true)
        let refusal = store.lastError
        XCTAssertNotNil(refusal)

        store.tick(at: start.addingTimeInterval(30))
        let retry = store.autosaveAttempt
        XCTAssertNotNil(retry)
        session.duringLogout = { @MainActor in
            await retry?.value
            XCTAssertEqual(store.lastError, refusal, "the retry failed while the logout ran")
        }
        let isOut = await store.logout()
        XCTAssertTrue(isOut)
        XCTAssertNil(store.lastError)
        XCTAssertNil(store.autosaveRetry)
    }

    /// The reload that ends the retries is waiting for `claude`'s answer when the
    /// retry fails.
    func testARetryThatFailsDuringTheReloadThatEndsItLeavesNoErrorBehind() async {
        let mac = refusing(), host = Host()
        let store = store(on: mac, host: host)
        _ = await store.saveCurrentLogin(silentIfAlreadySaved: true)

        store.tick(at: start.addingTimeInterval(30))
        let retry = store.autosaveAttempt
        XCTAssertNotNil(retry)
        session.isLoggedIn = false
        session.duringNextCheck = { await retry?.value }
        await store.reload()
        XCTAssertNil(store.autosaveRetry)
        XCTAssertNil(store.lastError)
    }

    /// What the person asked for, and why the login isn't saved yet, each shown in turn.
    func testAnOperationThatFailsIsShownAndThenTheWaitingRefusalAgain() async {
        let mac = refusing(), host = Host()
        let store = store(on: mac, host: host)
        _ = await store.saveCurrentLogin(silentIfAlreadySaved: true)
        let refusal = store.lastError
        XCTAssertNotNil(refusal)
        session.logoutFailure = Locked()
        _ = await store.logout()
        XCTAssertEqual(store.lastError, Locked().localizedDescription)
        await store.reload()
        XCTAssertEqual(store.lastError, refusal)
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

    /// Claude Code refreshes Bob's login between two tries: no record holds the new
    /// token and the file says Ann, so only the earlier refusal shows it is Bob's.
    func testALoginShownToBeAnothersIsNeverSavedUnderTheNameByARetry() async {
        for failsBetween in [false, true] {
            let mac = refusing(), host = Host()
            let store = store(on: mac, host: host)
            _ = await store.saveCurrentLogin(silentIfAlreadySaved: true)
            if failsBetween {
                mac.vault.failure = Locked()
                let failed = await tick(store, from: 0, to: 60)
                XCTAssertGreaterThan(failed, 0)
                mac.vault.failure = nil
            }
            mac.hold(pair("b-new"))
            var changes = 0
            let watching = store.changes.sink { changes += 1 }
            let attempts = await tick(store, from: 63, to: 3600)
            watching.cancel()
            XCTAssertGreaterThan(attempts, 3, "it goes on being refused")
            XCTAssertNil(mac.saved(ann), "Bob's login was saved as Ann's")
            XCTAssertEqual(mac.saved(bob), pair("b"))
            XCTAssertEqual(
                store.lastError,
                ClaudeLiveLoginError.anothersLoginMoved(holder: bob, named: ann).localizedDescription)
            XCTAssertEqual(changes, 1)

            // What the message asks for: a new login, then a save.
            mac.hold(pair("a"))
            let isSaved = await store.saveCurrentLogin(silentIfAlreadySaved: false)
            XCTAssertTrue(isSaved)
            XCTAssertEqual(mac.saved(ann), pair("a"))
            let after = await tick(store, from: 3603, to: 7200)
            XCTAssertEqual(after, 0)
        }
    }

    /// A check that fails says nothing about the login.
    func testALoginCheckThatFailsOnlyPostponesTheRetries() async {
        for failsFirst in [true, false] {
            session.isLoggedIn = failsFirst ? nil : true
            let mac = refusingUntilForgotten(), host = Host()
            let store = store(on: mac, host: host)
            _ = await store.saveCurrentLogin(silentIfAlreadySaved: true)
            session.isLoggedIn = nil
            await store.reload()
            XCTAssertFalse(store.isLoggedIn, "the Logout controls stay off, as for any failed check")
            mac.vault.failure = Locked()
            let failed = await tick(store, from: 0, to: 120)
            XCTAssertGreaterThan(failed, 1)

            mac.vault.failure = nil
            await forgetTheOlder(on: mac)
            _ = await tick(store, from: 123, to: 600)
            XCTAssertEqual(mac.saved(ann), pair("a"))
        }
    }

    /// `/login` writes the file before the item. Until the item is there, `claude`
    /// truthfully says it is logged out.
    private func storeSeeingTheFileFirst(on mac: FakeMachine, host: Host) async -> ClaudeAuthStore {
        session.isLoggedIn = false
        let store = await storeSeeingAChange(on: mac, host: host)
        XCTAssertNil(store.lastError, "a login on its way is not an error")
        return store
    }

    /// The store once the file went from Bob to Ann and the autosave that set off
    /// has failed.
    private func storeSeeingAChange(on mac: FakeMachine, host: Host) async -> ClaudeAuthStore {
        mac.name(bob)
        let store = store(on: mac, host: host)
        mac.name(ann)
        await store.reload()
        let deadline = ContinuousClock.now + .seconds(10)
        while store.autosaveRetry == nil, ContinuousClock.now < deadline {
            try? await Task.sleep(for: .milliseconds(10))
        }
        XCTAssertNotNil(store.autosaveRetry, "the autosave never ran, or isn't tried again")
        return store
    }

    func testALoginWhoseItemIsWrittenLateIsSaved() async {
        let mac = FakeMachine(names: bob, holds: nil, saved: []), host = Host()
        let store = await storeSeeingTheFileFirst(on: mac, host: host)
        await store.reload()
        let early = await tick(store, from: 0, to: 20)
        XCTAssertEqual(early, 1)
        mac.hold(pair("a"))
        session.isLoggedIn = true
        _ = await tick(store, from: 23, to: 120)
        XCTAssertEqual(mac.saved(ann), pair("a"))
        XCTAssertNil(store.lastError)
    }

    func testALoginThatNeverArrivesEndsTheRetriesWithNoError() async {
        let mac = FakeMachine(names: bob, holds: nil, saved: []), host = Host()
        let store = await storeSeeingTheFileFirst(on: mac, host: host)
        let attempts = await tick(store, from: 0, to: 600)
        XCTAssertGreaterThan(attempts, 1)
        XCTAssertLessThan(attempts, 6)
        XCTAssertNil(store.lastError)
        let later = await tick(store, from: 603, to: 7200)
        XCTAssertEqual(later, 0)
    }

    /// `claude auth status` exits 1 when it is logged out, so the answer is what it
    /// printed. Anything else is no answer.
    func testWhatClaudePrintsDecidesWhetherItIsLoggedIn() async throws {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent("auth-status-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        let cases: [(script: String, answer: Bool?)] = [
            (#"echo '{"loggedIn": true}'"#, true),
            (#"echo '{"loggedIn": false, "authMethod": "none"}'; exit 1"#, false),
            ("echo 'could not start' >&2; exit 1", nil),
            ("exit 0", nil),
            (#"echo '{"authMethod": "none"}'"#, nil),
            ("exec sleep 30", nil)
        ]
        for (index, item) in cases.enumerated() {
            let file = folder.appendingPathComponent("stand-in-\(index)")
            try Data("#!/bin/sh\n\(item.script)\n".utf8).write(to: file)
            try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: file.path)
            let isSlow = item.script.contains("sleep")
            let answer = await ClaudeAuthMachine.loginState(askedOf: file.path, timeout: isSlow ? 0.3 : 20)
            XCTAssertEqual(answer, item.answer, item.script)
        }
        let missing = await ClaudeAuthMachine.loginState(askedOf: nil)
        XCTAssertNil(missing, "no claude to ask")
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
            // A panel draws the message again only when told of a change.
            var drawn = store.lastError
            XCTAssertNotNil(drawn)
            let watching = store.changes.sink { drawn = store.lastError }
            defer { watching.cancel() }
            if turnsOff {
                host.autoSavesLogins = false
            } else {
                mac.hold(pair("a"))
                _ = try? await mac.engine.saveLogin()
                await store.reload()
            }
            let attempts = await tick(store, from: 0, to: 600)
            XCTAssertEqual(attempts, 0)
            XCTAssertNil(drawn, "turned off: \(turnsOff)")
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
