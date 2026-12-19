import AgenticDeveloperHubSDKCore
import AgenticDeveloperHubSDKMacOS
import XCTest

/// Criterion 13.7 (b) to (e): how each run mode starts the daemon, over
/// `ApplicationSuiteDaemonController` with a fake registration and the
/// toolkit's listener in process. 13.7 (a) is parked with the owner: a
/// registered login item is started by launchd at login in either mode.
@MainActor
final class ApplicationSuiteDaemonModeStartTests: XCTestCase {

    private var scratch: ApplicationSuiteScratch!

    override func setUp() async throws {
        try await super.setUp()
        scratch = try ApplicationSuiteScratch()
    }

    override func tearDown() async throws {
        scratch.remove()
        try await super.tearDown()
    }

    /// 13.7 (b): While Apps Are Running, the first app to start attaches
    /// over XPC, which brings the daemon up, telling it the mode; the
    /// daemon exits its idle delay after that app goes, 10 s by default.
    func test_13_7_b_firstAppBringsTheDaemonUpAndItExitsAfterTheLast() async throws {
        let daemon = InProcessDaemon(runMode: .atLogin, idleExitDelay: 0.3)
        let rig = DaemonControllerRig(scratch: scratch, endpoint: daemon.endpoint, isHost: false)
        rig.controller.setRunMode(.whileAppsRun)
        await rig.controller.start()
        XCTAssertTrue(rig.controller.state.isRunning)
        XCTAssertEqual(daemon.listener.attachedCount, 1)
        XCTAssertEqual(daemon.listener.runMode, .whileAppsRun)
        XCTAssertEqual(rig.registration.registerCalls, 0, "a helper never registers")
        rig.controller.client.invalidate()
        let exited = await waitUntil(timeout: 5) { daemon.exitCount == 1 }
        XCTAssertTrue(exited)
        let standard = ApplicationSuiteDaemonListener(
            listener: .anonymous(), version: "1", runMode: .whileAppsRun, codeSigningRequirement: nil)
        XCTAssertEqual(standard.idleExitDelay, 10)
    }

    /// 13.7 (c): At Login is unchanged: the host registers the login item
    /// when it is not registered, attaches, and the daemon stays when every
    /// app has gone.
    func test_13_7_c_atLoginRegistersAndTheDaemonStays() async throws {
        let daemon = InProcessDaemon(runMode: .whileAppsRun, idleExitDelay: 0.3)
        let rig = DaemonControllerRig(scratch: scratch, status: .notRegistered, endpoint: daemon.endpoint)
        rig.controller.setRunMode(.atLogin)
        await rig.controller.start()
        XCTAssertTrue(rig.registration.calls.contains(.register(DaemonControllerRig.daemon.bundleIdentifier)))
        XCTAssertEqual(daemon.listener.runMode, .atLogin)
        rig.controller.client.invalidate()
        try await Task.sleep(nanoseconds: 1_000_000_000)
        XCTAssertEqual(daemon.exitCount, 0)
    }

    /// 13.7 (d): a change of mode in the Daemon panel takes effect at once,
    /// in both directions, with no reinstall: the running daemon follows,
    /// nothing is unregistered, and the login item stays the one registered.
    func test_13_7_d_aChangeOfModeTakesEffectWithNoReinstall() async throws {
        let daemon = InProcessDaemon(runMode: .atLogin, idleExitDelay: 0.3)
        let rig = DaemonControllerRig(scratch: scratch, endpoint: daemon.endpoint)
        rig.controller.setRunMode(.atLogin)
        await rig.controller.start()
        rig.controller.setRunMode(.whileAppsRun)
        let followed = await waitUntil(timeout: 2) { daemon.listener.runMode == .whileAppsRun }
        XCTAssertTrue(followed)
        rig.controller.setRunMode(.atLogin)
        let back = await waitUntil(timeout: 2) { daemon.listener.runMode == .atLogin }
        XCTAssertTrue(back)
        XCTAssertEqual(rig.registration.unregisterCalls, 0)
        XCTAssertEqual(rig.registration.currentStatus, .enabled)
        XCTAssertTrue(rig.controller.state.isRunning, "the daemon was never restarted for the change")
    }

    /// 13.7 (e): the daemon stays the host's login item, registered through
    /// `SMAppService.loginItem(identifier:)`; nothing in the feature uses a
    /// LaunchAgent, `SMAppService.agent` or `mainApp`.
    func test_13_7_e_theDaemonStaysTheHostsLoginItem() throws {
        let registration = try String(
            contentsOf: ApplicationSuiteDaemonRegistrationTests.featureFile("SMAppServiceDaemonRegistration.swift"),
            encoding: .utf8)
        XCTAssertTrue(registration.contains("SMAppService.loginItem(identifier: identifier).register()"))
        let folder = ApplicationSuiteDaemonRegistrationTests.featureFile("SMAppServiceDaemonRegistration.swift")
            .deletingLastPathComponent()
        for name in try FileManager.default.contentsOfDirectory(atPath: folder.path) where name.hasSuffix(".swift") {
            let source = try String(contentsOf: folder.appendingPathComponent(name), encoding: .utf8)
            XCTAssertFalse(source.contains("SMAppService.agent("), name)
            XCTAssertFalse(source.contains("SMAppService.mainApp.register"), name)
            XCTAssertFalse(source.contains("Library/LaunchAgents/"), name)
        }
    }
}
