import AgenticDeveloperHubSDKUI
import AppKit

/// The starting type of a suite's host app: the suite's parts
/// (`ApplicationSuiteAppDelegate`), the helper launcher, the Applications
/// menu in its main menu and, when it declares one, the global menu bar
/// menu with its Dock and Menu Bar group in General.
///
/// ```swift
/// ApplicationSuiteHostAppDelegate(definition: MySuite.definition, globalMenu: MySuite.globalMenu).run()
/// ```
///
/// Quitting the host quits no helper: Quit All Applications does that.
@MainActor
open class ApplicationSuiteHostAppDelegate: ApplicationSuiteAppDelegate {

    /// The global menu, when the host declares it.
    public let globalMenu: ApplicationSuiteGlobalMenu?

    /// Launches and quits the helpers in this host's bundle.
    public let launcher: ApplicationSuiteHelperLauncher

    /// The Applications menu (also the target of the status menu's helper items).
    public let applicationsMenu: ApplicationSuiteApplicationsMenu

    /// The Dock switch, the menu bar switch and the status item, when the
    /// host declares the global menu.
    public private(set) var presentation: ApplicationSuiteHostPresentation?

    /// The status item host the presentation uses; tests pass a fake.
    private let statusItemHost: any ApplicationSuiteStatusItemHost

    /// Where the presentation keeps its switches; nil: the host's settings.
    private let presentationStore: (any ApplicationSuiteHostPresentationStore)?

    /// - Parameters:
    ///   - definition: the suite; the app is its host.
    ///   - globalMenu: the global menu, or nil for none.
    ///   - hostBundleURL: the host's bundle, holding `Contents/Helpers/`.
    ///   - environment: read for `APP_TEST_HOME`, passed on to helpers.
    ///   - processes: opens, lists and quits helpers.
    ///   - statusItemHost: shows the status item.
    ///   - presentationStore: keeps the switches and the icon; nil: the
    ///     host's own settings (`UserSettingsHostPresentationStore`).
    public init(
        definition: ApplicationSuiteDefinition,
        globalMenu: ApplicationSuiteGlobalMenu? = nil,
        hostBundleURL: URL = Bundle.main.bundleURL,
        environment: [String: String] = ProcessInfo.processInfo.environment,
        processes: any ApplicationSuiteProcessControl = WorkspaceApplicationSuiteProcessControl(),
        statusItemHost: any ApplicationSuiteStatusItemHost = SystemApplicationSuiteStatusItemHost(),
        presentationStore: (any ApplicationSuiteHostPresentationStore)? = nil
    ) {
        self.globalMenu = globalMenu
        self.statusItemHost = statusItemHost
        self.presentationStore = presentationStore
        let launcher = ApplicationSuiteHelperLauncher(
            catalog: ApplicationSuiteHelperCatalog(definition: definition, hostBundleURL: hostBundleURL),
            processes: processes, environment: environment)
        self.launcher = launcher
        self.applicationsMenu = ApplicationSuiteApplicationsMenu(launcher: launcher)
        super.init(definition: definition, appName: definition.host.name, environment: environment)
        daemonHostBundleURL = hostBundleURL
    }

    /// Has `updater` quit every running helper before it installs an
    /// update: an update replaces the whole host bundle, helpers included,
    /// so a helper left running, or launched while the install is under
    /// way, would go on as the old build (`prepareForUpdateInstall()`).
    /// Launches are allowed again when the update cycle aborts
    /// (`updateInstallDidEnd()`).
    public func quitsHelpersBeforeInstalling(with updater: AppUpdater) {
        updater.beforeInstall = { [weak self] in
            _ = await self?.prepareForUpdateInstall()
        }
        updater.updateDidAbort = { [weak self] in
            self?.updateInstallDidEnd()
        }
    }

    /// What runs before an update is installed: new helper launches are
    /// refused, the launches in flight are waited for, and each helper
    /// running from this host's bundle is asked to quit, by pid
    /// (`ApplicationSuiteProcessControl.terminate`), and waited for up to
    /// the launcher's `quitTimeout`; a helper that is not running is not
    /// asked. A helper still running when the wait ends is logged and named
    /// in its result's `stillRunning`; the install goes on. Launches stay
    /// refused until `updateInstallDidEnd()`, or at once when this
    /// preparation's task is cancelled.
    @discardableResult
    public func prepareForUpdateInstall() async -> [ApplicationSuiteQuitResult] {
        let results = await launcher.refuseLaunchesForUpdateInstall()
        for result in results where !result.didQuit {
            Self.logger.error("""
                installing an update while \(result.name, privacy: .public) is still running: \
                pids \(result.stillRunning.map { String($0) }.joined(separator: ", "), privacy: .public)
                """)
        }
        if Task.isCancelled {
            Self.logger.info("update preparation cancelled: helpers may be launched again")
            launcher.allowLaunches()
        }
        return results
    }

    /// The update install ended without replacing the bundle (Sparkle
    /// aborted it): helpers may be launched again.
    public func updateInstallDidEnd() {
        launcher.allowLaunches()
    }

    /// A reopen (the app opened again from the Finder, Spotlight or the
    /// Dock) with no window visible shows `showWindowOnReopen()`: with Show
    /// in Dock off and the status item hidden (by the notch or the menu
    /// bar's own settings) it is the only way back to the host. With a
    /// window visible, AppKit's default handling.
    open func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        guard !flag else { return true }
        showWindowOnReopen()
        return false
    }

    /// What a reopen with no window visible shows: Settings. A host with a
    /// main window of its own overrides this to show it. Called only for
    /// the user's reopen, never from an automation path.
    open func showWindowOnReopen() {
        showSettings(nil)
    }

    /// The host registers the suite's daemon.
    open override var isSuiteHost: Bool { true }

    /// Only the definition's host.
    open override var acceptsAppName: Bool {
        appName == definition.host.name
    }

    /// The standard main menu with the Applications menu.
    open override func mainMenuConfiguration() -> StandardMainMenu.Configuration {
        var configuration = super.mainMenuConfiguration()
        configuration.sections.append(applicationsMenu.mainMenuSection)
        return configuration
    }

    /// General with the Dock and Menu Bar group when the host has the
    /// global menu, and neither switch nor the chooser when it does not.
    open override func makeGeneralPanel() -> GeneralSettingsPanelViewController {
        GeneralSettingsPanelViewController(
            showsTabBehavior: false, appCardTitle: appName, additionalGroups: { [weak self] in
            guard let presentation = self?.presentation else { return [] }
            let group = ApplicationSuiteDockAndMenuBarGroup(presentation: presentation)
            self?.dockAndMenuBarGroup = group
            return [group.view]
        })
    }

    /// The group shown in General, once its panel has loaded.
    public private(set) var dockAndMenuBarGroup: ApplicationSuiteDockAndMenuBarGroup?

    /// With the global menu: the stored switches and icon, applied. Without:
    /// a Dock app with no status item.
    open override func startPresentation() {
        guard let globalMenu else {
            applyActivationPolicy(.regular)
            return
        }
        let presentation = ApplicationSuiteHostPresentation(
            globalMenu: globalMenu,
            store: presentationStore ?? UserSettingsHostPresentationStore(),
            statusItemHost: statusItemHost,
            applyActivationPolicy: { [weak self] in self?.applyActivationPolicy($0) },
            makeMenu: { [weak self] in self?.makeStatusMenu() ?? NSMenu() })
        self.presentation = presentation
        presentation.start()
    }

    /// The global menu bar menu.
    public func makeStatusMenu() -> NSMenu {
        ApplicationSuiteStatusMenu.make(
            applications: applicationsMenu,
            hostName: appName,
            hostItems: globalMenu?.hostItems() ?? [],
            settingsTarget: self,
            settingsAction: #selector(showSettings(_:)))
    }
}
