import AgenticDeveloperHubSDKCore
import AppKit

/// The one way an app of a suite makes its daemon's controller, whether it
/// is built on `ApplicationSuiteAppDelegate` or keeps its own delegate and
/// joins through `ApplicationSuiteMembership`: the daemon's place in the
/// host's bundle, the registration (`SMAppService` in the host, the host's
/// published status in a helper), the XPC client, and whether the app may
/// register or connect under a scratch home.
@MainActor
public enum ApplicationSuiteDaemonControllerFactory {

    /// The controller for `settings`' suite daemon, or nil when the suite
    /// declares none.
    /// - Parameters:
    ///   - definition: the suite.
    ///   - appName: this app.
    ///   - settings: this app's opened suite settings (the data area, the
    ///     shared preferences).
    ///   - isHost: whether this app is the host, the only one that registers.
    ///   - hostBundleURL: the host's bundle; nil: this bundle in the host, the
    ///     bundle three levels up (`<host>/Contents/Helpers/<App>.app`) in a helper.
    ///   - registration: nil: `SMAppService` in the host, the host's published
    ///     status in a helper.
    ///   - connector: makes the XPC connection.
    ///   - alertPresenter: nil: an app-modal alert.
    ///   - registersUnderTestHome: lets a scratch home register (and so connect).
    ///   - connectsUnderTestHome: lets a scratch home connect and attach.
    public static func make(
        definition: ApplicationSuiteDefinition,
        appName: String,
        settings: ApplicationSuiteSettings,
        isHost: Bool,
        hostBundleURL: URL? = nil,
        registration: (any ApplicationSuiteDaemonRegistering)? = nil,
        connector: any ApplicationSuiteDaemonConnecting = ApplicationSuiteMachServiceConnector(),
        alertPresenter: (any ApplicationSuiteDaemonAlertPresenting)? = nil,
        registersUnderTestHome: Bool = false,
        connectsUnderTestHome: Bool = false
    ) -> ApplicationSuiteDaemonController? {
        guard let daemon = definition.daemon, let machService = definition.daemonMachServiceName else { return nil }
        let hostURL = hostBundleURL ?? (isHost
            ? Bundle.main.bundleURL
            : ApplicationSuiteDaemonLocation.hostBundleURL(ofHelperAt: Bundle.main.bundleURL))
        let daemonURL = ApplicationSuiteDaemonLocation.bundleURL(daemonName: daemon.name, hostBundleURL: hostURL)
        let preferences = settings.sharedPreferences
        let registration = registration ?? (isHost
            ? SMAppServiceDaemonRegistration()
            : ApplicationSuiteHelperDaemonRegistration(
                readPublished: { preferences.defaults.string(forKey: SharedSettingKeys.daemonLoginItemStatus) },
                openHost: { openQuietly(hostURL) }))
        let isTestHome = settings.dataArea.isTestHome
        return ApplicationSuiteDaemonController(
            daemon: daemon,
            appName: appName,
            suiteName: definition.host.name,
            isHost: isHost,
            daemonInBundle: FileManager.default.fileExists(atPath: daemonURL.path),
            registration: registration,
            client: ApplicationSuiteDaemonClient(
                daemonName: daemon.name, machServiceName: machService, connector: connector),
            sharedPreferences: preferences,
            alertPresenter: alertPresenter ?? ApplicationSuiteLoginItemAlert(),
            allowsRegistration: !isTestHome || registersUnderTestHome,
            connects: !isTestHome || connectsUnderTestHome || registersUnderTestHome,
            defaultRunMode: definition.daemonDefaultRunMode)
    }

    private static func openQuietly(_ url: URL) {
        let configuration = NSWorkspace.OpenConfiguration()
        configuration.activates = false
        NSWorkspace.shared.openApplication(at: url, configuration: configuration)
    }
}
