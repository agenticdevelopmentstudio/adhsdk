import AgenticDeveloperHubSDKCore
import AgenticDeveloperHubSDKMacOS
import AppKit
import XCTest

/// Criterion 4.1: the toolkit registers the suite's daemon from inside the
/// host's bundle and reports its state. The registration service is
/// injected (`FakeDaemonRegistration`), so nothing here registers anything
/// on the machine; the one live registration is the sample suite's
/// (`SampleSuiteDaemonTests.test_4_1_9_…`).
@MainActor
final class ApplicationSuiteDaemonRegistrationTests: XCTestCase {

    private var scratch: ApplicationSuiteScratch!

    override func setUp() async throws {
        try await super.setUp()
        scratch = try ApplicationSuiteScratch()
    }

    override func tearDown() async throws {
        scratch.remove()
        try await super.tearDown()
    }

    private var daemonID: String { DaemonControllerRig.daemon.bundleIdentifier }

    /// 4.1.2 (a): registering calls the injected service's register with the
    /// daemon's bundle id, once, from the launch path.
    func test_4_1_2_registerCallsLoginItemWithDaemonBundleID() async {
        let rig = DaemonControllerRig(scratch: scratch, status: .notRegistered)
        await rig.controller.start()
        XCTAssertEqual(rig.registration.calls.filter { if case .register = $0 { true } else { false } },
                       [.register(daemonID)])
    }

    /// 4.1.2 (a): the live service is `SMAppService.loginItem(identifier:)`,
    /// and nothing else: no `agent`, no `mainApp`, no launchd plist.
    func test_4_1_2_liveServiceIsLoginItemOnly() throws {
        let source = try String(contentsOf: Self.featureFile("SMAppServiceDaemonRegistration.swift"), encoding: .utf8)
        XCTAssertTrue(source.contains("SMAppService.loginItem(identifier: identifier).register()"))
        XCTAssertTrue(source.contains("SMAppService.loginItem(identifier: identifier).unregister()"))
        let code = source.components(separatedBy: "\n")
            .filter { !$0.trimmingCharacters(in: .whitespaces).hasPrefix("///") }
            .joined(separator: "\n")
        let forbidden = [
            "SMAppService.agent", "SMAppService.mainApp", "SMAppService.daemon", "plistName", "LaunchAgents/"
        ]
        for name in forbidden {
            XCTAssertFalse(code.contains(name), name)
        }
    }

    /// 4.1.4 (b): registering writes no file in `~/Library/LaunchAgents`.
    func test_4_1_4_registeringWritesNoLaunchAgent() async throws {
        let agents = ApplicationSuiteDataArea.realUserHome.appendingPathComponent("Library/LaunchAgents")
        let before = (try? FileManager.default.contentsOfDirectory(atPath: agents.path))?.sorted() ?? []
        let rig = DaemonControllerRig(scratch: scratch, status: .notRegistered)
        await rig.controller.start()
        XCTAssertEqual(rig.registration.registerCalls, 1)
        let after = (try? FileManager.default.contentsOfDirectory(atPath: agents.path))?.sorted() ?? []
        XCTAssertEqual(before, after)
    }

    /// 4.1.5 (c): enabled with a daemon that answers is running, with its pid and version.
    func test_4_1_5_enabledWithProcessIsRunning() async {
        let daemon = InProcessDaemon()
        let rig = DaemonControllerRig(scratch: scratch, status: .enabled, endpoint: daemon.endpoint)
        await rig.controller.refresh()
        XCTAssertEqual(rig.controller.state, .running(pid: getpid(), version: "9.9.9"))
    }

    /// 4.1.5 (c): enabled with no daemon answering is registered and not running.
    func test_4_1_5_enabledWithoutProcessIsRegisteredNotRunning() async {
        let rig = DaemonControllerRig(scratch: scratch, status: .enabled)
        await rig.controller.refresh()
        XCTAssertEqual(rig.controller.state, .registeredNotRunning)
    }

    /// 4.1.5 (c): requires approval is needs the user's approval.
    func test_4_1_5_requiresApprovalIsNeedsApproval() async {
        let rig = DaemonControllerRig(scratch: scratch, status: .requiresApproval)
        await rig.controller.refresh()
        XCTAssertEqual(rig.controller.state, .needsApproval)
    }

    /// 4.1.5 (c): not registered is not registered.
    func test_4_1_5_notRegisteredIsNotRegistered() async {
        let rig = DaemonControllerRig(scratch: scratch, status: .notRegistered)
        await rig.controller.refresh()
        XCTAssertEqual(rig.controller.state, .notRegistered)
    }

    /// 4.1.5 (c): SMAppService's not found, with the daemon in the bundle,
    /// is not registered (what it says for a login item never registered).
    func test_4_1_5_notFoundWithBundlePresentIsNotRegistered() async {
        let rig = DaemonControllerRig(scratch: scratch, status: .notFound)
        await rig.controller.refresh()
        XCTAssertEqual(rig.controller.state, .notRegistered)
    }

    /// 4.1.5 (c): each system status maps to exactly one toolkit status.
    func test_4_1_5_systemStatusesMapOneToOne() {
        XCTAssertEqual(SMAppServiceDaemonRegistration.status(.enabled), .enabled)
        XCTAssertEqual(SMAppServiceDaemonRegistration.status(.requiresApproval), .requiresApproval)
        XCTAssertEqual(SMAppServiceDaemonRegistration.status(.notRegistered), .notRegistered)
        XCTAssertEqual(SMAppServiceDaemonRegistration.status(.notFound), .notFound)
    }

    /// 4.1.6 (c): a host bundle with no daemon reports not found in the
    /// bundle, whatever SMAppService says, and never registers.
    func test_4_1_6_bundleWithoutDaemonIsNotFoundAndNeverRegisters() async {
        for status in ApplicationSuiteLoginItemStatus.allCases {
            let rig = DaemonControllerRig(scratch: scratch, status: status, inBundle: false)
            await rig.controller.start()
            await rig.controller.refresh()
            XCTAssertEqual(rig.controller.state, .notFoundInBundle, "\(status)")
            XCTAssertEqual(rig.registration.registerCalls, 0, "\(status)")
        }
    }

    /// 4.1.6 (c): the daemon's place is the host's `Contents/Library/LoginItems/`,
    /// and a helper finds its host three levels up.
    func test_4_1_6_daemonLocationIsLoginItemsOfHost() {
        let host = URL(fileURLWithPath: "/A/Suite.app")
        XCTAssertEqual(
            ApplicationSuiteDaemonLocation.bundleURL(daemonName: "adhd", hostBundleURL: host).path,
            "/A/Suite.app/Contents/Library/LoginItems/adhd.app")
        XCTAssertEqual(
            ApplicationSuiteDaemonLocation.hostBundleURL(
                ofHelperAt: URL(fileURLWithPath: "/A/Suite.app/Contents/Helpers/ADNotes.app")).path,
            "/A/Suite.app")
    }

    /// 4.1.7 (c): the state is only ever one of the five.
    func test_4_1_7_stateIsOneOfFiveExhaustively() {
        func name(_ state: ApplicationSuiteDaemonState) -> String {
            switch state {
            case .running: "running"
            case .registeredNotRunning: "registered-not-running"
            case .needsApproval: "needs-approval"
            case .notRegistered: "not-registered"
            case .notFoundInBundle: "not-found-in-bundle"
            }
        }
        let all: [ApplicationSuiteDaemonState] = [
            .running(pid: 1, version: "1"), .registeredNotRunning, .needsApproval, .notRegistered, .notFoundInBundle
        ]
        XCTAssertEqual(Set(all.map(name)).count, 5)
        XCTAssertEqual(Set(all.map(\.statusText)).count, 5)
    }

    /// 4.1.8 (d): under APP_TEST_HOME, register and unregister are never
    /// called: not at launch, not on a run mode change, not from Restart.
    func test_4_1_8_testHomeNeverRegisters() async throws {
        let bundle = try FakeHostBundle(helpers: ["ADEmail"])
        defer { bundle.remove() }
        try FakeHostBundle.makeApp(
            at: bundle.url.appendingPathComponent("Contents/Library/LoginItems/adhd.app"),
            name: "adhd", displayName: nil)
        let registration = FakeDaemonRegistration(status: .notRegistered)
        let connector = RecordingDaemonConnector()
        let host = try DaemonAppRig.host(
            ApplicationSuiteFixture.definition(daemon: "adhd"), bundle: bundle.url, scratch: scratch,
            registration: registration, connector: connector)
        let controller = try XCTUnwrap(host.daemonController)
        XCTAssertFalse(controller.allowsRegistration)
        await controller.start()
        controller.setRunMode(.atLogin)
        controller.setRunMode(.whileAppsRun)
        await controller.performAction()
        await controller.unregister()
        XCTAssertEqual(registration.registerCalls, 0)
        XCTAssertEqual(registration.unregisterCalls, 0)
    }

    /// 4.1.10: unregistering when nothing was registered changes nothing and
    /// reports not registered.
    func test_4_1_10_unregisterWithNothingRegisteredReportsNotRegistered() async {
        let rig = DaemonControllerRig(scratch: scratch, status: .notRegistered)
        await rig.controller.unregister()
        XCTAssertEqual(rig.controller.state, .notRegistered)
        XCTAssertEqual(rig.registration.registerCalls, 0)
    }

    /// The feature's source folder, from this file's path.
    static func featureFile(_ name: String, file: StaticString = #filePath) -> URL {
        URL(fileURLWithPath: "\(file)")
            .deletingLastPathComponent()   // ApplicationSuite
            .deletingLastPathComponent()   // AgenticDeveloperHubSDKMacOSTests
            .deletingLastPathComponent()   // Tests
            .deletingLastPathComponent()   // AgenticDeveloperHubSDK
            .appendingPathComponent("macOS/Features/ApplicationSuite/\(name)")
    }
}
