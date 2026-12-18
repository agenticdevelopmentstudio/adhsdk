import AgenticDeveloperHubSDKCore
import AgenticDeveloperHubSDKMacOS
import AppKit
import Foundation

/// Builds a suite app as launching would, under the scratch home, with the
/// daemon's registration, connector and prompt injected, its suite opened
/// and its daemon controller and settings window made (never shown). It
/// connects to the daemon under the scratch home (`connects`, on by default,
/// as phase 4's cases need); phase 6's cases turn it off.
@MainActor
enum DaemonAppRig {

    static func host(
        _ suite: ApplicationSuiteDefinition, bundle: URL, scratch: ApplicationSuiteScratch,
        registration: FakeDaemonRegistration, connector: RecordingDaemonConnector,
        alert: RecordingDaemonAlert = RecordingDaemonAlert(), connects: Bool = true, registers: Bool = false
    ) throws -> ApplicationSuiteHostAppDelegate {
        let host = ApplicationSuiteHostAppDelegate(
            definition: suite, globalMenu: nil, hostBundleURL: bundle, environment: scratch.testHomeEnvironment)
        host.registersDaemonUnderTestHome = registers
        try prepare(
            host, scratch: scratch, registration: registration, connector: connector, alert: alert,
            connects: connects)
        return host
    }

    static func helper(
        _ suite: ApplicationSuiteDefinition, name: String, hostBundle: URL, scratch: ApplicationSuiteScratch,
        registration: FakeDaemonRegistration, connector: RecordingDaemonConnector,
        alert: RecordingDaemonAlert = RecordingDaemonAlert(), connects: Bool = true
    ) throws -> ApplicationSuiteHelperAppDelegate {
        let helper = ApplicationSuiteHelperAppDelegate(
            definition: suite, helperName: name, environment: scratch.testHomeEnvironment)
        helper.daemonHostBundleURL = hostBundle
        try prepare(
            helper, scratch: scratch, registration: registration, connector: connector, alert: alert,
            connects: connects)
        return helper
    }

    private static func prepare(
        _ app: ApplicationSuiteAppDelegate, scratch: ApplicationSuiteScratch,
        registration: FakeDaemonRegistration, connector: RecordingDaemonConnector, alert: RecordingDaemonAlert,
        connects: Bool
    ) throws {
        app.holdsActivationProhibited = true
        app.connectsToDaemonUnderTestHome = connects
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
