import AgenticDeveloperHubSDKCore
@testable import AgenticDeveloperHubSDKMacOS
import AppKit
import XCTest

/// Phase 10 round 2, finding 1, as round 3 changed it: the suite's daemon
/// runs on through an update (the host's preparation quits only the
/// helpers), restarts itself from the new bundle
/// (`ApplicationSuiteDaemonBundleWatcherTests`), and a host that starts
/// beside a daemon of another version than its bundle's restarts it.
/// Every daemon is in process (`InProcessDaemon`, whose exit is recorded),
/// the registration and the connector are fakes, and the home is a scratch
/// folder.
@MainActor
final class ApplicationSuiteDaemonUpdateTests: XCTestCase {

    private var scratch: ApplicationSuiteScratch!
    /// The connector of ``runningHost()``'s host.
    private var connector: RecordingDaemonConnector!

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

    /// Round 3, findings 1 and 2: the host's update preparation no longer
    /// stops the daemon (a running helper or a CLI would only start it again
    /// from the bundle being replaced): it runs on through the swap, so
    /// Claude Code's `/mcp` stays up and an at-login daemon is never left
    /// down, and it restarts itself from the new bundle
    /// (`ApplicationSuiteDaemonBundleWatcher`).
    func test_10_r3_1_k_theHostsUpdatePreparationLeavesTheDaemonRunning() async throws {
        let (host, controller, daemon, bundle) = try await runningHost()
        defer { bundle.remove() }

        await host.prepareForUpdateInstall()
        try? await Task.sleep(for: .milliseconds(300))
        XCTAssertEqual(daemon.exitCount, 0, "the daemon was stopped for the update")
        XCTAssertTrue(controller.state.isRunning)

        host.updateInstallDidEnd()
        XCTAssertEqual(daemon.exitCount, 0)
        XCTAssertTrue(controller.state.isRunning)
    }

    /// Round 3, finding 3: with no hold, nothing is half-held during an
    /// update: a connection lost during the preparation is recovered as at
    /// any other time, and the daemon it reaches is the one still running.
    func test_10_r3_3_k_aConnectionLostDuringAnUpdatePreparationRecoversAsAlways() async throws {
        let (host, controller, daemon, bundle) = try await runningHost()
        defer { bundle.remove() }

        await host.prepareForUpdateInstall()
        let before = connector.connectionsMade
        daemon.listener.dropConnections()
        let recovered = await waitUntil(timeout: 5) {
            self.connector.connectionsMade > before && controller.state.isRunning
        }
        XCTAssertTrue(recovered, "a connection lost during the update was not recovered")
        XCTAssertEqual(daemon.exitCount, 0)
    }

    /// Round 4, finding 2: the host's update preparation marks the install
    /// in the shared preferences, naming the bundled daemon's version, before
    /// the daemon could launch a helper the host has quit; the mark goes
    /// when the install ends without replacing the bundle.
    func test_10_r4_2_k_theHostsUpdatePreparationMarksTheInstallUntilItEnds() async throws {
        let (host, _, _, bundle) = try await runningHost()
        defer { bundle.remove() }
        let defaults = try XCTUnwrap(host.settings?.sharedPreferences.defaults)
        XCTAssertNil(ApplicationSuiteUpdateInstallMark.read(from: defaults))

        await host.prepareForUpdateInstall()
        let mark = try XCTUnwrap(ApplicationSuiteUpdateInstallMark.read(from: defaults))
        XCTAssertEqual(mark.replacing.shortVersion, "9.9.9")
        XCTAssertTrue(mark.holds(forRunning: mark.replacing, at: Date()))

        host.updateInstallDidEnd()
        XCTAssertNil(ApplicationSuiteUpdateInstallMark.read(from: defaults))
    }

    /// A host with a bundled adhd of version 9.9.9 (the in-process daemon's),
    /// attached to it.
    private func runningHost() async throws -> (
        ApplicationSuiteHostAppDelegate, ApplicationSuiteDaemonController, InProcessDaemon, FakeHostBundle
    ) {
        let bundle = try FakeHostBundle(helpers: ["ADEmail"])
        try FakeHostBundle.makeApp(
            at: bundle.url.appendingPathComponent("Contents/Library/LoginItems/adhd.app"),
            name: "adhd", displayName: nil, version: "9.9.9")
        let daemon = InProcessDaemon(idleExitDelay: 5)
        connector = RecordingDaemonConnector(endpoint: daemon.endpoint)
        let host = try DaemonAppRig.host(
            ApplicationSuiteFixture.definition(daemon: "adhd"), bundle: bundle.url, scratch: scratch,
            registration: FakeDaemonRegistration(status: .enabled), connector: connector, registers: true)
        let controller = try XCTUnwrap(host.daemonController)
        XCTAssertEqual(controller.bundledDaemonVersion, "9.9.9")
        let running = await waitUntil(timeout: 5) { controller.state.isRunning }
        XCTAssertTrue(running)
        return (host, controller, daemon, bundle)
    }
}
