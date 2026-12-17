import AIPluginKit
import AgenticDeveloperHubSDKCore
import AgenticDeveloperHubSDKMacOS
import AppKit
import XCTest

/// Criterion 6.6: a suite that declares its daemon lists the Daemon panel in
/// the host and every helper, the panel shows its controller's state, the
/// while-apps-run mode exits only with no app attached, and the suite's own
/// default run mode applies while none is stored.
@MainActor
final class ApplicationSuiteDaemonSuiteDefaultsTests: XCTestCase {

    private var scratch: ApplicationSuiteScratch!

    override func setUp() async throws {
        try await super.setUp()
        scratch = try ApplicationSuiteScratch()
    }

    override func tearDown() async throws {
        scratch.remove()
        try await super.tearDown()
    }

    /// 6.6.1: with a daemon declared, the host and every helper list Daemon.
    func test_6_6_1_daemonPanelListedForHostAndEveryHelper() throws {
        let suite = ApplicationSuiteFixture.definition(helpers: ["ADEmail", "ADWeb"], daemon: "adhd")
        let bundle = try FakeHostBundle(helpers: suite.helpers.map(\.name))
        defer { bundle.remove() }
        try FakeHostBundle.makeApp(
            at: bundle.url.appendingPathComponent("Contents/Library/LoginItems/adhd.app"),
            name: "adhd", displayName: nil)
        let registration = FakeDaemonRegistration(status: .enabled)
        let connector = RecordingDaemonConnector()
        var apps: [ApplicationSuiteAppDelegate] = [
            try DaemonAppRig.host(
                suite, bundle: bundle.url, scratch: scratch, registration: registration, connector: connector,
                connects: false)
        ]
        for helper in suite.helpers {
            apps.append(try DaemonAppRig.helper(
                suite, name: helper.name, hostBundle: bundle.url, scratch: scratch,
                registration: registration, connector: connector, connects: false))
        }
        for app in apps {
            XCTAssertTrue(app.settingsLayout.listedPanels.contains(.daemon), app.appName)
            let panel = app.listedSettingsPanels[.daemon] as? ApplicationSuiteDaemonSettingsPanel
            XCTAssertEqual(panel?.daemon.name, "adhd", app.appName)
        }
    }

    /// 6.6.1 (a): a helper that keeps its own delegate gets the same
    /// controller through its membership: none with no daemon; under a scratch
    /// home without the opt-in it neither connects nor registers; its listed
    /// Daemon panel shows the membership's controller.
    func test_6_6_1_a_membership_makes_the_helper_daemon_controller() throws {
        let store = SettingsStore(
            with: InMemorySettingsStorageProvider(), secureSettingsProvider: InMemorySecureSettingsStorageProvider())
        let registry = KeyCommandRegistry(hotkeys: InertHotkeyStore())
        let plain = try ApplicationSuiteMembership.open(
            definition: ApplicationSuiteFixture.definition(daemon: nil), appName: "ADEmail",
            environment: scratch.testHomeEnvironment, into: store, keyCommandRegistry: registry)
        XCTAssertNil(plain.makeDaemonController(registration: FakeDaemonRegistration(status: .enabled)))
        XCTAssertNil(plain.daemonController)

        let suite = ApplicationSuiteFixture.definition(daemon: "adhd")
        let membership = try ApplicationSuiteMembership.open(
            definition: suite, appName: "ADEmail", environment: scratch.testHomeEnvironment,
            into: store, keyCommandRegistry: registry)
        let registration = FakeDaemonRegistration(status: .enabled)
        let connector = RecordingDaemonConnector()
        let controller = try XCTUnwrap(membership.makeDaemonController(
            hostBundleURL: scratch.root.appendingPathComponent("Host.app"), registration: registration,
            connector: connector, connectsUnderTestHome: false))
        XCTAssertTrue(membership.daemonController === controller)
        XCTAssertTrue(membership.makeDaemonController() === controller)
        XCTAssertFalse(controller.connects)
        XCTAssertFalse(controller.allowsRegistration)
        XCTAssertFalse(controller.isHost)
        XCTAssertEqual(controller.defaultRunMode, suite.daemonDefaultRunMode)
        XCTAssertEqual(connector.connectionsMade, 0)
        XCTAssertEqual(registration.registerCalls, 0)

        let listed = membership.listedPanels(
            accounts: AccountRegistry(), privacyVault: nil, pluginManager: AIPluginManager(appName: "ADEmail"))
        XCTAssertTrue((listed.daemonController as? ApplicationSuiteDaemonController) === controller)
    }

    /// 6.6.2: the panel shows the injected controller's state, and follows it.
    func test_6_6_2_panelShowsInjectedControllersState() {
        let control = FakeDaemonControl(state: .registeredNotRunning)
        let panel = ApplicationSuiteDaemonSettingsPanel(
            daemon: ApplicationSuiteMember(
                name: "adhd", bundleIdentifier: "com.agenticdevelopmentstudio.adkitchen.adhd"),
            controller: control)
        _ = panel.view
        XCTAssertEqual(panel.statusLabel?.stringValue, "Registered, not running")
        control.state = .running(pid: 4242, version: "1.2.3")
        XCTAssertEqual(panel.statusLabel?.stringValue, "Running — pid 4242, version 1.2.3")
    }

    /// Finding 24 of phase 9: with no controller the Daemon panel's Runs
    /// shows the suite definition's default run mode, not the toolkit's,
    /// whether it is made directly or listed for the suite.
    func test_9_24_1_panelWithoutControllerShowsSuiteDefaultRunMode() throws {
        let member = ApplicationSuiteMember(
            name: "adhd", bundleIdentifier: "com.agenticdevelopmentstudio.adkitchen.adhd")
        let direct = ApplicationSuiteDaemonSettingsPanel(daemon: member, defaultRunMode: .atLogin)
        _ = direct.view
        XCTAssertEqual(direct.runModePopup?.titleOfSelectedItem, "At Login")

        let suite = ApplicationSuiteDefinition.scheme(
            id: ApplicationSuiteFixture.suiteID, hostName: ApplicationSuiteFixture.hostName,
            helperNames: ["ADEmail"], daemonName: "adhd", appGroupID: ApplicationSuiteFixture.groupID,
            daemonDefaultRunMode: .atLogin)
        let listed = ApplicationSuiteListedPanels(
            definition: suite, appName: "ADEmail", pluginManager: AIPluginManager(appName: "ADEmail"),
            keyCommandRegistry: KeyCommandRegistry(hotkeys: InertHotkeyStore()))
        let panel = try XCTUnwrap(listed.make(.daemon) as? ApplicationSuiteDaemonSettingsPanel)
        XCTAssertNil(panel.controller)
        XCTAssertEqual(panel.defaultRunMode, .atLogin)
        _ = panel.view
        XCTAssertEqual(panel.runModePopup?.titleOfSelectedItem, "At Login")
    }

    /// Finding 25 of phase 9: a run mode an app sends the listener that
    /// names no mode, through attach or set run mode, leaves an at-login
    /// daemon at login, so no idle exit starts.
    func test_9_25_1_unknownRunModeFromCallerKeepsDaemonsMode() async throws {
        let daemon = InProcessDaemon(runMode: .atLogin, idleExitDelay: 0.2)
        let client = ApplicationSuiteDaemonClient(
            daemonName: "adhd", machServiceName: "unused",
            connector: RecordingDaemonConnector(endpoint: daemon.endpoint))
        let pid: Int32 = try await client.call { proxy, reply in
            proxy.attach(appName: "ADEmail", runMode: "sometimes") { pid in reply(pid) }
        }
        XCTAssertEqual(pid, getpid())
        XCTAssertEqual(daemon.listener.runMode, .atLogin)
        let _: Void = try await client.call { proxy, reply in proxy.setRunMode("") { reply(()) } }
        XCTAssertEqual(daemon.listener.runMode, .atLogin)
        client.invalidate()
        try await Task.sleep(nanoseconds: 800_000_000)
        XCTAssertEqual(daemon.exitCount, 0)

        try await client.setRunMode(.whileAppsRun)
        XCTAssertEqual(daemon.listener.runMode, .whileAppsRun, "a valid mode still switches it")
    }

    /// 6.6.5: while apps run, the daemon exits after the last attached
    /// session detaches (short injected idle delay, recorded exit).
    func test_6_6_5_whileAppsRunExitsAfterLastDetach() async {
        let daemon = InProcessDaemon(runMode: .whileAppsRun, idleExitDelay: 0.2)
        let rig = DaemonControllerRig(scratch: scratch, endpoint: daemon.endpoint)
        rig.controller.setRunMode(.whileAppsRun)
        await rig.controller.start()
        XCTAssertEqual(daemon.listener.attachedCount, 1)
        rig.controller.client.invalidate()
        let exited = await waitUntil(timeout: 5) { daemon.exitCount == 1 }
        XCTAssertTrue(exited)
    }

    /// 6.6.6: not while one session is attached.
    func test_6_6_6_noExitWhileOneAttached() async throws {
        let daemon = InProcessDaemon(runMode: .whileAppsRun, idleExitDelay: 0.2)
        let rig = DaemonControllerRig(scratch: scratch, endpoint: daemon.endpoint)
        rig.controller.setRunMode(.whileAppsRun)
        await rig.controller.start()
        try await Task.sleep(nanoseconds: 800_000_000)
        XCTAssertEqual(daemon.exitCount, 0)
        XCTAssertEqual(daemon.listener.attachedCount, 1)
    }

    /// The Info.plist keys name the daemon and its default run mode; absent,
    /// empty or unknown values fall back as the recipe says.
    func test_6_6_definition_parses_daemon_name_and_run_mode() throws {
        let base: [String: Any] = [
            ApplicationSuiteDefinition.InfoKey.identifier: ApplicationSuiteFixture.suiteID,
            ApplicationSuiteDefinition.InfoKey.hostName: "ADKitchen",
            ApplicationSuiteDefinition.InfoKey.appGroupIdentifier: ApplicationSuiteFixture.groupID
        ]
        var info = base
        info[ApplicationSuiteDefinition.InfoKey.daemonName] = "adhd"
        info[ApplicationSuiteDefinition.InfoKey.daemonRunMode] = "at-login"
        let kitchen = try XCTUnwrap(ApplicationSuiteDefinition(infoDictionary: info))
        XCTAssertEqual(kitchen.daemon?.name, "adhd")
        XCTAssertEqual(kitchen.daemon?.bundleIdentifier, "com.agenticdevelopmentstudio.adkitchen.adhd")
        XCTAssertEqual(kitchen.daemonDefaultRunMode, .atLogin)

        info[ApplicationSuiteDefinition.InfoKey.daemonRunMode] = "while-apps-run"
        XCTAssertEqual(ApplicationSuiteDefinition(infoDictionary: info)?.daemonDefaultRunMode, .whileAppsRun)
        info[ApplicationSuiteDefinition.InfoKey.daemonRunMode] = "sometimes"
        XCTAssertEqual(ApplicationSuiteDefinition(infoDictionary: info)?.daemonDefaultRunMode, .defaultMode)

        let none = try XCTUnwrap(ApplicationSuiteDefinition(infoDictionary: base))
        XCTAssertNil(none.daemon)
        XCTAssertEqual(none.daemonDefaultRunMode, .whileAppsRun)
        var empty = base
        empty[ApplicationSuiteDefinition.InfoKey.daemonName] = "  "
        XCTAssertNil(ApplicationSuiteDefinition(infoDictionary: empty)?.daemon)
        XCTAssertEqual(ApplicationSuiteDefinition.InfoKey.daemonName, "ApplicationSuiteDaemonName")
        XCTAssertEqual(ApplicationSuiteDefinition.InfoKey.daemonRunMode, "ApplicationSuiteDaemonRunMode")
    }

    /// With nothing stored, the controller uses the suite's default run mode;
    /// a stored mode wins over it.
    func test_6_6_controller_uses_suite_default_run_mode() {
        let rig = DaemonControllerRig(scratch: scratch, defaultRunMode: .atLogin)
        XCTAssertEqual(rig.controller.runMode, .atLogin)
        rig.controller.setRunMode(.whileAppsRun)
        XCTAssertEqual(rig.controller.runMode, .whileAppsRun)
        XCTAssertEqual(ApplicationSuiteDaemonRunMode(stored: nil, default: .atLogin), .atLogin)
        XCTAssertEqual(ApplicationSuiteDaemonRunMode(stored: "while-apps-run", default: .atLogin), .whileAppsRun)
    }

    /// The app delegate hands the definition's default to its controller,
    /// and the panel shows it while nothing is stored.
    func test_6_6_app_and_panel_use_suite_default_run_mode() throws {
        let suite = ApplicationSuiteDefinition.scheme(
            id: ApplicationSuiteFixture.suiteID, hostName: ApplicationSuiteFixture.hostName,
            helperNames: ["ADEmail"], daemonName: "adhd", appGroupID: ApplicationSuiteFixture.groupID,
            daemonDefaultRunMode: .atLogin)
        let bundle = try FakeHostBundle(helpers: ["ADEmail"])
        defer { bundle.remove() }
        let host = try DaemonAppRig.host(
            suite, bundle: bundle.url, scratch: scratch, registration: FakeDaemonRegistration(status: .notFound),
            connector: RecordingDaemonConnector(), connects: false)
        let controller = try XCTUnwrap(host.daemonController)
        XCTAssertEqual(controller.defaultRunMode, .atLogin)
        XCTAssertEqual(controller.runMode, .atLogin)
        let panel = try XCTUnwrap(host.listedSettingsPanels[.daemon] as? ApplicationSuiteDaemonSettingsPanel)
        _ = panel.view
        XCTAssertEqual(panel.runModePopup?.titleOfSelectedItem, ApplicationSuiteDaemonRunMode.atLogin.title)
    }
}
