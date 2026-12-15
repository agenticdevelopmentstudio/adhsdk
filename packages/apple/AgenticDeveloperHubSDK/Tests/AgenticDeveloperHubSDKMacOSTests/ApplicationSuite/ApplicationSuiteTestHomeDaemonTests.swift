import AgenticDeveloperHubSDKCore
import AgenticDeveloperHubSDKMacOS
import AppKit
import XCTest

/// Criteria 6.8.6 to 6.8.8: under a scratch home an app reaches no daemon
/// unless it opts in (`connectsToDaemonUnderTestHome`); opted in it connects
/// and attaches, and never registers. The connector and the registration are
/// injected and recording.
@MainActor
final class ApplicationSuiteTestHomeDaemonTests: XCTestCase {

    private var scratch: ApplicationSuiteScratch!
    private var bundle: FakeHostBundle!

    override func setUp() async throws {
        try await super.setUp()
        scratch = try ApplicationSuiteScratch()
        bundle = try FakeHostBundle(helpers: ["ADEmail"])
        try FakeHostBundle.makeApp(
            at: bundle.url.appendingPathComponent("Contents/Library/LoginItems/adhd.app"),
            name: "adhd", displayName: nil)
    }

    override func tearDown() async throws {
        bundle.remove()
        scratch.remove()
        try await super.tearDown()
    }

    private var suite: ApplicationSuiteDefinition { ApplicationSuiteFixture.definition(daemon: "adhd") }

    /// 6.8.6: opt-in off: launch, refresh and the panel's action make no
    /// connection and no register call, host and helper alike.
    func test_6_8_6_testHomeWithoutOptInMakesNoConnectionAndNoRegister() async throws {
        let registration = FakeDaemonRegistration(status: .notRegistered)
        let connector = RecordingDaemonConnector()
        let host = try DaemonAppRig.host(
            suite, bundle: bundle.url, scratch: scratch, registration: registration, connector: connector,
            connects: false)
        let helper = try DaemonAppRig.helper(
            suite, name: "ADEmail", hostBundle: bundle.url, scratch: scratch, registration: registration,
            connector: connector, connects: false)
        for app in [host, helper] as [ApplicationSuiteAppDelegate] {
            let controller = try XCTUnwrap(app.daemonController)
            XCTAssertFalse(controller.connects)
            XCTAssertFalse(controller.allowsRegistration)
            await controller.start()
            await controller.refresh()
            await controller.performAction()
            XCTAssertEqual(controller.state, .notRegistered)
        }
        try await Task.sleep(nanoseconds: 200_000_000)
        XCTAssertEqual(connector.connectionsMade, 0)
        XCTAssertEqual(registration.registerCalls, 0)
    }

    /// 6.8.6: the state is still read from the login item: enabled shows
    /// registered, not running, with no XPC call.
    func test_6_8_6_stateReadWithoutConnecting() async throws {
        let registration = FakeDaemonRegistration(status: .enabled)
        let connector = RecordingDaemonConnector()
        let host = try DaemonAppRig.host(
            suite, bundle: bundle.url, scratch: scratch, registration: registration, connector: connector,
            connects: false)
        let controller = try XCTUnwrap(host.daemonController)
        await controller.start()
        XCTAssertEqual(controller.state, .registeredNotRunning)
        XCTAssertEqual(connector.connectionsMade, 0)
    }

    /// 6.8.7: opt-in on: launching connects and attaches to the daemon, and
    /// never registers.
    func test_6_8_7_testHomeWithOptInAttachesNeverRegisters() async throws {
        let daemon = InProcessDaemon(runMode: .atLogin, idleExitDelay: 5)
        let registration = FakeDaemonRegistration(status: .notRegistered)
        let connector = RecordingDaemonConnector(endpoint: daemon.endpoint)
        let host = try DaemonAppRig.host(
            suite, bundle: bundle.url, scratch: scratch, registration: registration, connector: connector,
            connects: true)
        let controller = try XCTUnwrap(host.daemonController)
        XCTAssertTrue(controller.connects)
        XCTAssertFalse(controller.allowsRegistration)
        await controller.start()
        XCTAssertGreaterThan(connector.connectionsMade, 0)
        XCTAssertEqual(daemon.listener.attachedCount, 1)
        XCTAssertTrue(controller.state.isRunning)
        XCTAssertEqual(registration.registerCalls, 0)
    }

    /// 6.8.8: opt-in on with no daemon answering: a connection is tried, the
    /// state is not running, and nothing was registered.
    func test_6_8_8_testHomeWithOptInNoDaemonIsNotRunningAndUnregistered() async throws {
        let registration = FakeDaemonRegistration(status: .notRegistered)
        let connector = RecordingDaemonConnector()
        let host = try DaemonAppRig.host(
            suite, bundle: bundle.url, scratch: scratch, registration: registration, connector: connector,
            connects: true)
        let controller = try XCTUnwrap(host.daemonController)
        await controller.start()
        XCTAssertGreaterThan(connector.connectionsMade, 0)
        XCTAssertFalse(controller.state.isRunning)
        XCTAssertEqual(registration.registerCalls, 0)
        XCTAssertEqual(registration.unregisterCalls, 0)
    }

    /// Registering under a scratch home implies connecting (the sample's
    /// opt-in keeps working).
    func test_6_8_7_registeringOptInImpliesConnecting() throws {
        let host = ApplicationSuiteHostAppDelegate(
            definition: suite, globalMenu: nil, hostBundleURL: bundle.url, environment: scratch.testHomeEnvironment)
        host.registersDaemonUnderTestHome = true
        host.daemonRegistration = FakeDaemonRegistration(status: .notRegistered)
        host.daemonConnector = RecordingDaemonConnector()
        host.daemonAlertPresenter = RecordingDaemonAlert()
        host.keyCommandRegistry = KeyCommandRegistry(hotkeys: InertHotkeyStore())
        let store = SettingsStore(
            with: InMemorySettingsStorageProvider(), secureSettingsProvider: InMemorySecureSettingsStorageProvider())
        try host.openSuite(into: store, realHome: scratch.realHome)
        host.makeDaemonController()
        let controller = try XCTUnwrap(host.daemonController)
        XCTAssertTrue(controller.connects)
        XCTAssertTrue(controller.allowsRegistration)
    }

    /// prepareDaemon runs before the controller's launch path.
    func test_6_8_prepareDaemonRunsBeforeStart() async throws {
        final class Preparing: ApplicationSuiteHostAppDelegate {
            var order: [String] = []
            override func prepareDaemon() async {
                order.append("prepare:\(daemonController?.state == .notRegistered)")
            }
        }
        let registration = FakeDaemonRegistration(status: .enabled)
        let host = Preparing(
            definition: suite, globalMenu: nil, hostBundleURL: bundle.url, environment: scratch.testHomeEnvironment)
        host.daemonRegistration = registration
        host.daemonConnector = RecordingDaemonConnector()
        host.daemonAlertPresenter = RecordingDaemonAlert()
        host.keyCommandRegistry = KeyCommandRegistry(hotkeys: InertHotkeyStore())
        let store = SettingsStore(
            with: InMemorySettingsStorageProvider(), secureSettingsProvider: InMemorySecureSettingsStorageProvider())
        try host.openSuite(into: store, realHome: scratch.realHome)
        host.makeDaemonController()
        host.startDaemon()
        let started = await waitUntil(timeout: 5) { host.daemonController?.state == .registeredNotRunning }
        XCTAssertTrue(started)
        // Before start, no status had been read and the state was the initial one.
        XCTAssertEqual(host.order, ["prepare:true"])
        XCTAssertGreaterThan(registration.statusCalls, 0)
    }
}
