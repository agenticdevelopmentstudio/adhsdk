import AgenticDeveloperHubSDKCore
import AgenticDeveloperHubSDKMacOS
import AppKit
import XCTest

/// Criterion 4.5: an app notices a daemon that is not running and recovers
/// or prompts, with the registration state injected and the daemon in
/// process. The live kill of the sample's real daemon is `SampleSuiteDaemonTests`.
@MainActor
final class ApplicationSuiteDaemonRecoveryTests: XCTestCase {

    private var scratch: ApplicationSuiteScratch!

    override func setUp() async throws {
        try await super.setUp()
        scratch = try ApplicationSuiteScratch()
    }

    override func tearDown() async throws {
        scratch.remove()
        try await super.tearDown()
    }

    /// 4.5.1 (a): the daemon was killed: the app starts it again and
    /// reconnects within 10 seconds, with no prompt.
    func test_4_5_1_killedDaemonRecoveredWithoutPrompt() async throws {
        let first = InProcessDaemon()
        let rig = DaemonControllerRig(scratch: scratch, status: .enabled, endpoint: first.endpoint)
        await rig.controller.start()
        XCTAssertTrue(rig.controller.state.isRunning)
        let second = InProcessDaemon()
        rig.connector.point(at: second.endpoint)
        let killed = Date()
        first.listener.dropConnections()
        let back = await waitUntil(timeout: 10) { second.listener.attachedCount == 1 && rig.controller.state.isRunning }
        XCTAssertTrue(back)
        XCTAssertLessThan(Date().timeIntervalSince(killed), 10)
        XCTAssertTrue(rig.alert.shown.isEmpty)
        XCTAssertEqual(rig.registration.registerCalls, 0)
    }

    /// 4.5.3 (b): turned off in Login Items: one app-modal prompt naming the daemon.
    func test_4_5_3_turnedOffPromptsNamingDaemon() async throws {
        let daemon = InProcessDaemon()
        let rig = DaemonControllerRig(scratch: scratch, status: .enabled, endpoint: daemon.endpoint)
        await rig.controller.start()
        rig.registration.currentStatus = .requiresApproval
        daemon.listener.dropConnections()
        let prompted = await waitUntil(timeout: 5) { rig.alert.shown.count == 1 }
        XCTAssertTrue(prompted)
        XCTAssertEqual(rig.alert.shown.first?.daemon, "SampleDaemon")
        XCTAssertEqual(rig.controller.state, .needsApproval)

        let alert = ApplicationSuiteLoginItemAlert.makeAlert(
            daemonName: "adhd", appName: "ADNotes", suiteName: "Agentic Developer Kitchen")
        XCTAssertEqual(alert.messageText, "adhd is turned off in Login Items")
        XCTAssertTrue(alert.informativeText.contains("adhd"))
        XCTAssertTrue(alert.informativeText.contains("ADNotes"))
        XCTAssertEqual(alert.buttons.map(\.title), ["Open Login Items Settings", "Not Now"])
        XCTAssertEqual(alert.buttons.first?.keyEquivalent, "\r", "Open Login Items Settings is the default")
    }

    /// 4.5.4 (b): Open Login Items Settings opens them; Not Now opens nothing.
    func test_4_5_4_promptButtons() async {
        for choosesOpen in [true, false] {
            let rig = DaemonControllerRig(scratch: scratch, status: .requiresApproval)
            rig.alert.choosesOpen = choosesOpen
            await rig.controller.start()
            XCTAssertEqual(rig.alert.shown.count, 1)
            XCTAssertEqual(rig.registration.openedLoginItems, choosesOpen ? 1 : 0)
        }
    }

    /// 4.5.5: in that state the app starts nothing and does not prompt again.
    func test_4_5_5_noStartAndNoRepeatPrompt() async throws {
        let rig = DaemonControllerRig(scratch: scratch, status: .requiresApproval)
        await rig.controller.start()
        await rig.controller.start()
        await rig.controller.connectionLost(.invalidated)
        try await Task.sleep(nanoseconds: 500_000_000)
        XCTAssertEqual(rig.alert.shown.count, 1)
        XCTAssertEqual(rig.registration.registerCalls, 0)
        XCTAssertEqual(rig.connector.connectionsMade, 0)
    }

    /// 4.5.6 (c): the daemon's bundle is missing: reported (the state the
    /// panel shows), no prompt, and no start or register, however long and
    /// however often the connection is reported lost.
    func test_4_5_6_missingBundleReportedOnceNoRetry() async throws {
        let rig = DaemonControllerRig(scratch: scratch, status: .enabled, inBundle: false, recoveryLimit: 0.3)
        await rig.controller.start()
        for _ in 0..<5 { await rig.controller.connectionLost(.interrupted) }
        try await Task.sleep(nanoseconds: 1_000_000_000)
        XCTAssertEqual(rig.controller.state, .notFoundInBundle)
        XCTAssertTrue(rig.registration.calls.isEmpty)
        XCTAssertEqual(rig.connector.connectionsMade, 0)
        XCTAssertTrue(rig.alert.shown.isEmpty)
    }

    /// 4.5.7: the daemon comes back after the prompt was dismissed (the user
    /// allowed it): the app reconnects.
    func test_4_5_7_reconnectsOnceAllowed() async throws {
        let daemon = InProcessDaemon()
        let registration = FakeDaemonRegistration(status: .requiresApproval)
        let preferences = ApplicationSuiteSharedPreferences(
            // swiftlint:disable:next force_unwrapping
            defaults: UserDefaults(suiteName: scratch.root.appendingPathComponent("p.plist").path)!)
        let alert = RecordingDaemonAlert()
        let controller = ApplicationSuiteDaemonController(
            daemon: DaemonControllerRig.daemon, appName: "ADNotes", suiteName: "Kitchen", isHost: true,
            daemonInBundle: true, registration: registration,
            client: ApplicationSuiteDaemonClient(
                daemonName: "SampleDaemon", machServiceName: "unused",
                connector: RecordingDaemonConnector(endpoint: daemon.endpoint)),
            sharedPreferences: preferences, alertPresenter: alert, allowsRegistration: true,
            recoveryLimit: 2, retryInterval: 0.1, approvalPollInterval: 0.2)
        await controller.start()
        XCTAssertEqual(controller.state, .needsApproval)
        registration.currentStatus = .enabled
        let back = await waitUntil(timeout: 5) { controller.state.isRunning }
        XCTAssertTrue(back)
        XCTAssertEqual(alert.shown.count, 1)
    }

    /// 8.1 (phase 8 review, finding 1): a Restart whose attach fails (every
    /// in-process daemon answers with the test process's pid, so the "new"
    /// daemon always looks like the old one on its way out) reads the state
    /// again instead of leaving the old pid shown as running.
    func test_8_1_k_failedRestartAttachRefreshesState() async throws {
        let daemon = InProcessDaemon()
        let rig = DaemonControllerRig(
            scratch: scratch, status: .enabled, endpoint: daemon.endpoint, recoveryLimit: 0.5)
        await rig.controller.start()
        guard case let .running(oldPID, _) = rig.controller.state else {
            return XCTFail("the daemon did not attach: \(rig.controller.state)")
        }
        XCTAssertEqual(oldPID, getpid())
        await rig.controller.performAction()
        XCTAssertFalse(rig.controller.state.isRunning, "a dead daemon is shown as running")
        XCTAssertEqual(rig.controller.state, .registeredNotRunning)
    }

    /// 8.2 (phase 8 review, finding 2): unregistering closes the app's
    /// connection and takes the state from the login item, so a daemon still
    /// answering while it shuts down never reads as running.
    func test_8_2_k_unregisterClosesConnectionAndSettlesState() async throws {
        let daemon = InProcessDaemon()
        let rig = DaemonControllerRig(scratch: scratch, status: .enabled, endpoint: daemon.endpoint)
        await rig.controller.start()
        XCTAssertTrue(rig.controller.state.isRunning)
        XCTAssertEqual(daemon.listener.attachedCount, 1)
        let connectionsBefore = rig.connector.connectionsMade
        await rig.controller.unregister()
        XCTAssertEqual(rig.registration.unregisterCalls, 1)
        XCTAssertEqual(rig.controller.state, .notRegistered)
        XCTAssertEqual(rig.connector.connectionsMade, connectionsBefore, "the daemon was asked after unregistering")
        let detached = await waitUntil(timeout: 5) { daemon.listener.attachedCount == 0 }
        XCTAssertTrue(detached, "the app's connection stayed open")
    }
}
