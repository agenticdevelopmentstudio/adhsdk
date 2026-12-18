import AgenticDeveloperHubSDKCore
@testable import AgenticDeveloperHubSDKMacOS
import AppKit
import XCTest

/// Phase 10 round 2, finding 1: the suite's daemon never keeps running old
/// code from a bundle an update replaced. The host's update preparation
/// stops the daemon and holds it stopped until the update ends, and a host
/// that starts beside a daemon of another version than its bundle's
/// restarts it. Every daemon is in process (`InProcessDaemon`, whose exit is
/// recorded), the registration and the connector are fakes, and the home is
/// a scratch folder.
@MainActor
final class ApplicationSuiteDaemonUpdateTests: XCTestCase {

    private var scratch: ApplicationSuiteScratch!

    override func setUp() async throws {
        try await super.setUp()
        scratch = try ApplicationSuiteScratch()
    }

    override func tearDown() async throws {
        scratch.remove()
        try await super.tearDown()
    }

    func test_10_r2_1_k_aHostRestartsADaemonOfAnotherVersionThanItsBundles() async {
        let daemon = InProcessDaemon(idleExitDelay: 5, version: "0.4.584")
        let rig = DaemonControllerRig(
            scratch: scratch, status: .enabled, endpoint: daemon.endpoint, recoveryLimit: 0.5,
            bundledDaemonVersion: "0.4.585")
        await rig.controller.start()
        let exited = await waitUntil(timeout: 5) { daemon.exitCount == 1 }
        XCTAssertTrue(exited, "the outdated daemon was not told to exit")
    }

    func test_10_r2_1_k_aDaemonOfTheBundledVersionIsLeftRunning() async {
        let daemon = InProcessDaemon(idleExitDelay: 5, version: "0.4.585")
        let rig = DaemonControllerRig(
            scratch: scratch, status: .enabled, endpoint: daemon.endpoint, bundledDaemonVersion: "0.4.585")
        await rig.controller.start()
        XCTAssertEqual(daemon.exitCount, 0)
        XCTAssertEqual(rig.controller.state, .running(pid: getpid(), version: "0.4.585"))
    }

    func test_10_r2_1_k_aHelperNeverRestartsADaemonOfAnotherVersion() async {
        let daemon = InProcessDaemon(idleExitDelay: 5, version: "0.4.584")
        let rig = DaemonControllerRig(
            scratch: scratch, status: .enabled, endpoint: daemon.endpoint, isHost: false,
            bundledDaemonVersion: "0.4.585")
        await rig.controller.start()
        XCTAssertEqual(daemon.exitCount, 0)
        XCTAssertTrue(rig.controller.state.isRunning)
    }

    func test_10_r2_1_k_stoppingForAnUpdateStopsTheDaemonAndConnectsToNothingUntilItEnds() async {
        let daemon = InProcessDaemon(idleExitDelay: 5)
        let rig = DaemonControllerRig(scratch: scratch, status: .enabled, endpoint: daemon.endpoint)
        await rig.controller.start()
        XCTAssertTrue(rig.controller.state.isRunning)

        await rig.controller.stopForUpdateInstall()
        let exited = await waitUntil(timeout: 5) { daemon.exitCount == 1 }
        XCTAssertTrue(exited, "the daemon was not told to exit")
        XCTAssertEqual(rig.controller.state, .registeredNotRunning)
        XCTAssertEqual(rig.registration.unregisterCalls, 0, "the login item stays registered")
        let connections = rig.connector.connectionsMade
        await rig.controller.refresh()
        await rig.controller.performAction()
        await rig.controller.connectionLost(.invalidated)
        XCTAssertEqual(rig.connector.connectionsMade, connections, "a connection was made during the install")

        await rig.controller.resumeAfterUpdateInstall()
        XCTAssertTrue(rig.controller.state.isRunning, "an at-login daemon did not come back")
    }

    func test_10_r2_1_k_theHostsUpdatePreparationStopsTheDaemonUntilTheUpdateEnds() async throws {
        let bundle = try FakeHostBundle(helpers: ["ADEmail"])
        defer { bundle.remove() }
        try FakeHostBundle.makeApp(
            at: bundle.url.appendingPathComponent("Contents/Library/LoginItems/adhd.app"),
            name: "adhd", displayName: nil, version: "9.9.9")
        let daemon = InProcessDaemon(idleExitDelay: 5)
        let registration = FakeDaemonRegistration(status: .enabled)
        let host = try DaemonAppRig.host(
            ApplicationSuiteFixture.definition(daemon: "adhd"), bundle: bundle.url, scratch: scratch,
            registration: registration, connector: RecordingDaemonConnector(endpoint: daemon.endpoint),
            registers: true)
        let controller = try XCTUnwrap(host.daemonController)
        XCTAssertEqual(controller.bundledDaemonVersion, "9.9.9")
        let running = await waitUntil(timeout: 5) { controller.state.isRunning }
        XCTAssertTrue(running)

        await host.prepareForUpdateInstall()
        let exited = await waitUntil(timeout: 5) { daemon.exitCount == 1 }
        XCTAssertTrue(exited, "the daemon ran on through the update")
        XCTAssertFalse(controller.state.isRunning)

        host.updateInstallDidEnd()
        let back = await waitUntil(timeout: 5) { controller.state.isRunning }
        XCTAssertTrue(back, "the daemon did not come back after an aborted update")
    }
}
