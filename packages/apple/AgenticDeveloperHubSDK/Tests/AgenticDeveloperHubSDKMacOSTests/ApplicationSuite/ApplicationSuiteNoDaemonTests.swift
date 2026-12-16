import AgenticDeveloperHubSDKCore
import AgenticDeveloperHubSDKMacOS
import AppKit
import XCTest

/// Criterion 4.7: a suite that declares no daemon has none of the daemon's
/// parts, in the host and in a helper, with the registration service, the
/// connector and the prompt injected and recording.
@MainActor
final class ApplicationSuiteNoDaemonTests: XCTestCase {

    private var scratch: ApplicationSuiteScratch!
    private var bundle: FakeHostBundle!
    private var registration: FakeDaemonRegistration!
    private var connector: RecordingDaemonConnector!
    private var alert: RecordingDaemonAlert!

    override func setUp() async throws {
        try await super.setUp()
        scratch = try ApplicationSuiteScratch()
        bundle = try FakeHostBundle(helpers: ["ADEmail", "ADWeb"])
        registration = FakeDaemonRegistration(status: .enabled)
        connector = RecordingDaemonConnector()
        alert = RecordingDaemonAlert()
    }

    override func tearDown() async throws {
        bundle.remove()
        scratch.remove()
        try await super.tearDown()
    }

    private var suite: ApplicationSuiteDefinition { ApplicationSuiteFixture.definition(daemon: nil) }

    private func apps() throws -> [ApplicationSuiteAppDelegate] {
        [
            try DaemonAppRig.host(
                suite, bundle: bundle.url, scratch: scratch, registration: registration, connector: connector,
                alert: alert),
            try DaemonAppRig.helper(
                suite, name: "ADEmail", hostBundle: bundle.url, scratch: scratch, registration: registration,
                connector: connector, alert: alert)
        ]
    }

    /// 4.7.1 (a): no Daemon panel in System, in the host or a helper.
    func test_4_7_1_noDaemonPanel() throws {
        for app in try apps() {
            let system = ApplicationSuiteSettingsLayout.titles(
                under: ApplicationSuiteSettingsLayout.systemHeading, in: app.settingsTopics)
            XCTAssertEqual(
                system, ["General", "Accounts", "AI Providers", "Keyboard Shortcuts", "Permissions", "Secrets"],
                app.appName)
            XCTAssertFalse(app.settingsLayout.listedPanels.contains(.daemon), app.appName)
            XCTAssertFalse(app.settingsTopics.contains { $0 is ApplicationSuiteDaemonSettingsPanel }, app.appName)
        }
    }

    /// 4.7.2 (b): nothing registered: no register, unregister or status call,
    /// at launch, on a settings change or at quit.
    func test_4_7_2_noRegistrationCalls() async throws {
        let all = try apps()
        let shared = try XCTUnwrap(all.first?.settings?.sharedPreferences)
        shared.defaults.set("dark", forKey: SharedSettingKeys.appearanceMode)
        shared.noteLocalChange(keys: [SharedSettingKeys.appearanceMode])
        for app in all {
            XCTAssertNil(app.daemonController)
            app.startDaemon()
            (app as NSApplicationDelegate).applicationWillTerminate?(
                Notification(name: NSApplication.willTerminateNotification))
        }
        try await Task.sleep(nanoseconds: 300_000_000)
        XCTAssertTrue(registration.calls.isEmpty)
    }

    /// 4.7.3 (c): no XPC connection attempted: at launch, or where the app
    /// would otherwise recover.
    func test_4_7_3_noConnection() async throws {
        let all = try apps()
        for app in all {
            app.startDaemon()
            app.makeDaemonController()
        }
        try await Task.sleep(nanoseconds: 300_000_000)
        XCTAssertEqual(connector.connectionsMade, 0)
    }

    /// 4.7.4 (c): no recovery monitor and no Login Items prompt can be shown.
    func test_4_7_4_noMonitorNoPrompt() async throws {
        let all = try apps()
        try await Task.sleep(nanoseconds: 300_000_000)
        XCTAssertTrue(all.allSatisfy { $0.daemonController == nil })
        XCTAssertTrue(alert.shown.isEmpty)
    }
}
