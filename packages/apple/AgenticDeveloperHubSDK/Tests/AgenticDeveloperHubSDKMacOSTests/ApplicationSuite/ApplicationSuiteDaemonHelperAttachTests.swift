import AgenticDeveloperHubSDKCore
import AgenticDeveloperHubSDKMacOS
import AppKit
import XCTest

/// Phase 8 review, round 2, finding 3: a refresh that finds the daemon
/// running attaches the app to it, so the daemon's exit is noticed and the
/// app never shows a dead daemon as running. The daemon is in process.
@MainActor
final class ApplicationSuiteDaemonHelperAttachTests: XCTestCase {

    private var scratch: ApplicationSuiteScratch!

    override func setUp() async throws {
        try await super.setUp()
        scratch = try ApplicationSuiteScratch()
    }

    override func tearDown() async throws {
        scratch.remove()
        try await super.tearDown()
    }

    /// 8.14 (a): a helper's refresh (what a published status change runs)
    /// with the daemon running attaches to it.
    func test_8_14_k_helperRefreshAttachesToRunningDaemon() async {
        let daemon = InProcessDaemon()
        let rig = DaemonControllerRig(scratch: scratch, status: .enabled, endpoint: daemon.endpoint, isHost: false)
        await rig.controller.refresh()
        XCTAssertEqual(rig.controller.state, .running(pid: getpid(), version: "9.9.9"))
        let attached = await waitUntil(timeout: 2) { daemon.listener.attachedCount == 1 }
        XCTAssertTrue(attached, "the helper shows the daemon running without being attached to it")
    }

    /// 8.14 (b): the daemon exits after that refresh: the helper notices
    /// and stops showing it as running.
    func test_8_14_k_helperNoticesExitAfterRefresh() async {
        let daemon = InProcessDaemon()
        let rig = DaemonControllerRig(
            scratch: scratch, status: .enabled, endpoint: daemon.endpoint, isHost: false, recoveryLimit: 0.5)
        await rig.controller.refresh()
        XCTAssertTrue(rig.controller.state.isRunning)
        rig.connector.point(at: nil)
        daemon.listener.dropConnections()
        let settled = await waitUntil(timeout: 5) { rig.controller.state == .registeredNotRunning }
        XCTAssertTrue(settled, "a dead daemon is still shown as running: \(rig.controller.state)")
    }

    /// 8.14 (c): the daemon exits and another comes up: the helper's
    /// recovery attaches to the new one, as for an app attached at launch.
    func test_8_14_k_helperRecoversAfterRefresh() async {
        let first = InProcessDaemon()
        let rig = DaemonControllerRig(scratch: scratch, status: .enabled, endpoint: first.endpoint, isHost: false)
        await rig.controller.refresh()
        let second = InProcessDaemon()
        rig.connector.point(at: second.endpoint)
        first.listener.dropConnections()
        let back = await waitUntil(timeout: 10) { second.listener.attachedCount == 1 && rig.controller.state.isRunning }
        XCTAssertTrue(back)
    }

    /// 8.14 (d): an app that may not connect still makes no XPC call on refresh.
    func test_8_14_k_refreshWithoutConnectingMakesNoConnection() async {
        let rig = DaemonControllerRig(scratch: scratch, status: .enabled, isHost: false, connects: false)
        await rig.controller.refresh()
        XCTAssertEqual(rig.controller.state, .registeredNotRunning)
        XCTAssertEqual(rig.connector.connectionsMade, 0)
    }
}
