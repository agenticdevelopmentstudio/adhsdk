import AgenticDeveloperHubSDKCore
import AgenticDeveloperHubSDKMacOS
import AppKit
import Foundation

/// Builds a suite app as launching would, under the scratch home, with the
/// daemon's registration, connector and prompt injected, its suite opened
/// and its daemon controller and settings window made (never shown).
@MainActor
enum DaemonAppRig {

    static func host(
        _ suite: ApplicationSuiteDefinition, bundle: URL, scratch: ApplicationSuiteScratch,
        registration: FakeDaemonRegistration, connector: RecordingDaemonConnector,
        alert: RecordingDaemonAlert = RecordingDaemonAlert()
    ) throws -> ApplicationSuiteHostAppDelegate {
        let host = ApplicationSuiteHostAppDelegate(
            definition: suite, globalMenu: nil, hostBundleURL: bundle, environment: scratch.testHomeEnvironment)
        try prepare(host, scratch: scratch, registration: registration, connector: connector, alert: alert)
        return host
    }

    static func helper(
        _ suite: ApplicationSuiteDefinition, name: String, hostBundle: URL, scratch: ApplicationSuiteScratch,
        registration: FakeDaemonRegistration, connector: RecordingDaemonConnector,
        alert: RecordingDaemonAlert = RecordingDaemonAlert()
    ) throws -> ApplicationSuiteHelperAppDelegate {
        let helper = ApplicationSuiteHelperAppDelegate(
            definition: suite, helperName: name, environment: scratch.testHomeEnvironment)
        helper.daemonHostBundleURL = hostBundle
        try prepare(helper, scratch: scratch, registration: registration, connector: connector, alert: alert)
        return helper
    }

    private static func prepare(
        _ app: ApplicationSuiteAppDelegate, scratch: ApplicationSuiteScratch,
        registration: FakeDaemonRegistration, connector: RecordingDaemonConnector, alert: RecordingDaemonAlert
    ) throws {
        app.holdsActivationProhibited = true
        app.keyCommandRegistry = KeyCommandRegistry(hotkeys: InertHotkeyStore())
        app.daemonRegistration = registration
        app.daemonConnector = connector
        app.daemonAlertPresenter = alert
        let store = SettingsStore(
            with: InMemorySettingsStorageProvider(), secureSettingsProvider: InMemorySecureSettingsStorageProvider())
        try app.openSuite(into: store, realHome: scratch.realHome)
        app.makeDaemonController()
        app.makeSettingsWindow()
        app.startDaemon()
    }
}
