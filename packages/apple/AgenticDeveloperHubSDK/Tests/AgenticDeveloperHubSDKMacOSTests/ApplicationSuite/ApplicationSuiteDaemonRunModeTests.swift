import AgenticDeveloperHubSDKCore
import AgenticDeveloperHubSDKMacOS
import XCTest

/// Criterion 4.3, in process: the run mode as a shared setting, the
/// registration at login, and the daemon's idle exit over an anonymous
/// listener with a short delay. The same over the sample suite's real
/// daemon, with the 30-second bound, is `SampleSuiteDaemonTests`.
@MainActor
final class ApplicationSuiteDaemonRunModeTests: XCTestCase {

    private var scratch: ApplicationSuiteScratch!

    override func setUp() async throws {
        try await super.setUp()
        scratch = try ApplicationSuiteScratch()
    }

    override func tearDown() async throws {
        scratch.remove()
        try await super.tearDown()
    }

    /// 4.3.1: the run mode is a shared setting of the suite, with exactly two values.
    func test_4_3_1_runModeIsSharedWithTwoValues() {
        XCTAssertEqual(ApplicationSuiteDaemonRunMode.key, "application_suite.daemon_run_mode")
        XCTAssertTrue(SharedSettingKeys.applicationSuite.contains(ApplicationSuiteDaemonRunMode.key))
        XCTAssertEqual(ApplicationSuiteDaemonRunMode.allCases, [.atLogin, .whileAppsRun])
        XCTAssertEqual(ApplicationSuiteDaemonRunMode.allCases.map(\.title), ["At Login", "While Apps Are Running"])
        let rig = DaemonControllerRig(scratch: scratch, allowsRegistration: false)
        rig.controller.setRunMode(.atLogin)
        XCTAssertEqual(rig.preferences.defaults.string(forKey: ApplicationSuiteDaemonRunMode.key), "at-login")
        rig.controller.setRunMode(.whileAppsRun)
        XCTAssertEqual(rig.preferences.defaults.string(forKey: ApplicationSuiteDaemonRunMode.key), "while-apps-run")
    }

    /// 4.3.2 (a): at login, the daemon is registered as the login item.
    func test_4_3_2_atLoginRegistersLoginItem() async {
        let rig = DaemonControllerRig(scratch: scratch, status: .notRegistered)
        rig.controller.setRunMode(.atLogin)
        await rig.controller.start()
        XCTAssertGreaterThanOrEqual(rig.registration.registerCalls, 1)
        XCTAssertTrue(rig.registration.calls.contains(.register(DaemonControllerRig.daemon.bundleIdentifier)))
    }

    /// 4.3.3 (a): at login, with every app gone, the daemon stays.
    func test_4_3_3_atLoginDaemonStaysWhenAppsGo() async throws {
        let daemon = InProcessDaemon(runMode: .atLogin, idleExitDelay: 0.3)
        let rig = DaemonControllerRig(scratch: scratch, endpoint: daemon.endpoint)
        rig.controller.setRunMode(.atLogin)
        await rig.controller.start()
        XCTAssertEqual(daemon.listener.attachedCount, 1)
        rig.controller.client.invalidate()
        try await Task.sleep(nanoseconds: 1_200_000_000)
        XCTAssertEqual(daemon.listener.attachedCount, 0)
        XCTAssertEqual(daemon.exitCount, 0)
    }

    /// 4.3.4 (b): launching an app attaches it, which starts the daemon on demand.
    func test_4_3_4_launchingAppAttaches() async {
        let daemon = InProcessDaemon(runMode: .whileAppsRun, idleExitDelay: 5)
        let rig = DaemonControllerRig(scratch: scratch, endpoint: daemon.endpoint)
        await rig.controller.start()
        XCTAssertEqual(daemon.listener.attachedCount, 1)
        XCTAssertTrue(rig.controller.state.isRunning)
    }

    /// 4.3.5 (b): while apps run, the last app going makes the daemon exit
    /// within its idle delay.
    func test_4_3_5_whileAppsRunExitsAfterLastAppGoes() async throws {
        let daemon = InProcessDaemon(runMode: .whileAppsRun, idleExitDelay: 0.3)
        let rig = DaemonControllerRig(scratch: scratch, endpoint: daemon.endpoint)
        rig.controller.setRunMode(.whileAppsRun)
        await rig.controller.start()
        let gone = Date()
        rig.controller.client.invalidate()
        let exited = await waitUntil(timeout: 5) { daemon.exitCount == 1 }
        XCTAssertTrue(exited)
        XCTAssertLessThan(Date().timeIntervalSince(gone), 30)
        XCTAssertEqual(daemon.listener.idleExitDelay, 0.3)
        let standard = ApplicationSuiteDaemonListener(
            listener: .anonymous(), version: "1", runMode: .whileAppsRun, codeSigningRequirement: nil)
        XCTAssertLessThan(standard.idleExitDelay, 30)
    }

    /// 4.3.6 (b): while one app still runs, the daemon stays.
    func test_4_3_6_daemonStaysWhileOneAppRuns() async throws {
        let daemon = InProcessDaemon(runMode: .whileAppsRun, idleExitDelay: 0.3)
        let first = DaemonControllerRig(scratch: scratch, endpoint: daemon.endpoint)
        let second = DaemonControllerRig(scratch: scratch, endpoint: daemon.endpoint)
        await first.controller.start()
        await second.controller.start()
        XCTAssertEqual(daemon.listener.attachedCount, 2)
        first.controller.client.invalidate()
        try await Task.sleep(nanoseconds: 1_000_000_000)
        XCTAssertEqual(daemon.exitCount, 0)
        second.controller.client.invalidate()
        let exited = await waitUntil(timeout: 5) { daemon.exitCount == 1 }
        XCTAssertTrue(exited)
    }

    /// 4.3.6 (b): the rule itself.
    func test_4_3_6_exitRule() {
        XCTAssertTrue(ApplicationSuiteDaemonListener.shouldExit(mode: .whileAppsRun, attachedApps: 0))
        XCTAssertFalse(ApplicationSuiteDaemonListener.shouldExit(mode: .whileAppsRun, attachedApps: 1))
        XCTAssertFalse(ApplicationSuiteDaemonListener.shouldExit(mode: .atLogin, attachedApps: 0))
    }

    /// 4.3.7 (c): a change in one app reaches the daemon and the other app
    /// with no relaunch, and the next behaviour follows the new mode.
    func test_4_3_7_changeInOneAppReachesDaemonAndOtherApp() async throws {
        let daemon = InProcessDaemon(runMode: .atLogin, idleExitDelay: 0.3)
        let one = DaemonControllerRig(scratch: scratch, endpoint: daemon.endpoint)
        let other = DaemonControllerRig(scratch: scratch, endpoint: daemon.endpoint)
        one.controller.setRunMode(.atLogin)
        await one.controller.start()
        await other.controller.start()
        var seen = 0
        other.controller.addObserver { seen += 1 }
        one.controller.setRunMode(.whileAppsRun)
        let daemonFollowed = await waitUntil(timeout: 2) { daemon.listener.runMode == .whileAppsRun }
        XCTAssertTrue(daemonFollowed)
        let otherFollowed = await waitUntil(timeout: 2) { other.controller.runMode == .whileAppsRun && seen > 0 }
        XCTAssertTrue(otherFollowed)
        one.controller.client.invalidate()
        other.controller.client.invalidate()
        let exited = await waitUntil(timeout: 5) { daemon.exitCount == 1 }
        XCTAssertTrue(exited, "while-apps-run now: the daemon exits once both are gone")

        // And back: at login, the daemon stays.
        let again = InProcessDaemon(runMode: .whileAppsRun, idleExitDelay: 0.3)
        let three = DaemonControllerRig(scratch: scratch, endpoint: again.endpoint, preferencesFile: "Other.plist")
        await three.controller.start()
        three.controller.setRunMode(.atLogin)
        let followed = await waitUntil(timeout: 2) { again.listener.runMode == .atLogin }
        XCTAssertTrue(followed)
        three.controller.client.invalidate()
        try await Task.sleep(nanoseconds: 1_000_000_000)
        XCTAssertEqual(again.exitCount, 0)
    }

    /// 4.3.8: the change also moves the other app's open Daemon panel.
    func test_4_3_8_changeMovesOtherAppsPanel() async throws {
        let one = DaemonControllerRig(scratch: scratch, allowsRegistration: false)
        let other = DaemonControllerRig(scratch: scratch, allowsRegistration: false)
        let panel = ApplicationSuiteDaemonSettingsPanel(
            daemon: DaemonControllerRig.daemon, controller: other.controller)
        _ = panel.view
        one.controller.setRunMode(.atLogin)
        _ = await waitUntil(timeout: 2) { panel.runModePopup?.titleOfSelectedItem == "At Login" }
        one.controller.setRunMode(.whileAppsRun)
        let moved = await waitUntil(timeout: 2) { panel.runModePopup?.titleOfSelectedItem == "While Apps Are Running" }
        XCTAssertTrue(moved)
    }
}
