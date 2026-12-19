import AgenticDeveloperHubSDKCore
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
/// Quitting the host quits no helper: Quit All Applications does that. The
/// one exception is an update Sparkle installs as the host quits: the host
/// then holds its exit until the helpers are quit
/// (`applicationShouldTerminate(_:)`).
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

    /// The host's bundle, whose path names its instance claim.
    private let hostBundleURL: URL

    /// This host's claim on its bundle in its data area
    /// (``ApplicationSuiteHostInstanceLock``), taken at launch and held for
    /// the run; nil before launch, and when the claim could not be taken.
    public private(set) var instanceLock: ApplicationSuiteHostInstanceLock?

    /// What a launch that finds the claim held does: exits quietly, before
    /// anything is made and without activating anything. Tests replace it.
    public var standsDown: () -> Void = { exit(0) }

    /// The host's own AppleScript terms, the suite's update terms
    /// (``ApplicationSuiteHostScripting``); a host with updates sets its
    /// `updates`. The host's dictionary holds the Standard Suite and these.
    public let hostScripting = ApplicationSuiteHostScripting()

    /// The ``ScriptingHost`` requirement: the host registers no element
    /// collections, so its router is empty.
    public let scriptingRouter = ScriptingRouter()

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
        hostBundleURL: URL = RunningAppBundle.current.bundleURL,
        environment: [String: String] = ProcessInfo.processInfo.environment,
        processes: any ApplicationSuiteProcessControl = WorkspaceApplicationSuiteProcessControl(),
        statusItemHost: any ApplicationSuiteStatusItemHost = SystemApplicationSuiteStatusItemHost(),
        presentationStore: (any ApplicationSuiteHostPresentationStore)? = nil
    ) {
        self.globalMenu = globalMenu
        self.statusItemHost = statusItemHost
        self.presentationStore = presentationStore
        self.hostBundleURL = hostBundleURL
        let launcher = ApplicationSuiteHelperLauncher(
            catalog: ApplicationSuiteHelperCatalog(definition: definition, hostBundleURL: hostBundleURL),
            processes: processes, environment: environment)
        self.launcher = launcher
        self.applicationsMenu = ApplicationSuiteApplicationsMenu(launcher: launcher)
        super.init(definition: definition, appName: definition.host.name, environment: environment)
        daemonHostBundleURL = hostBundleURL
    }

    /// Launches the host only when it holds the claim on its bundle
    /// (``claimHostInstance(realHome:)``): a second copy of the host started
    /// from the same bundle into the same data area (two helpers opening the
    /// host at once, or one opening it while it is still launching) stands
    /// down (``standsDown``) before its status item, its daemon registration
    /// or anything else is made.
    open override func applicationDidFinishLaunching(_ notification: Notification) {
        guard claimHostInstance() else {
            standsDown()
            return
        }
        super.applicationDidFinishLaunching(notification)
        // A mark left by a host that died mid-install: this host runs, so no
        // install is under way.
        clearUpdateInstallMark()
    }

    /// Takes this host's claim on its bundle in its data area: true when
    /// this copy holds it (now or already), false when another copy of the
    /// host from the same bundle, on the same home, holds it. A claim that
    /// cannot be taken for another reason (no data area, a file error) is
    /// logged and lets the launch go on: a host that never starts is worse
    /// than a duplicate one.
    /// - Parameter realHome: the home without a scratch home; tests pass a
    ///   scratch root. Nil: the system's container for the suite's group.
    @discardableResult
    public func claimHostInstance(realHome: URL? = nil) -> Bool {
        guard instanceLock == nil else { return true }
        let bundlePath = hostBundleURL.path
        do {
            let area = try ApplicationSuiteDataArea.resolve(
                definition: definition, environment: environment, realHome: realHome)
            guard let lock = try ApplicationSuiteHostInstanceLock.claim(
                hostFolder: area.folder(forApp: definition.host.name), hostBundleURL: hostBundleURL)
            else {
                Self.logger.info(
                    "another copy of the host runs from \(bundlePath, privacy: .public): standing down")
                return false
            }
            instanceLock = lock
            return true
        } catch {
            let reason = error.localizedDescription
            Self.logger.error(
                "could not claim the host at \(bundlePath, privacy: .public): \(reason, privacy: .public)")
            return true
        }
    }

    /// Has `updater` quit every running helper before it installs an
    /// update: an update replaces the whole host bundle, helpers included,
    /// so a helper left running, or launched while the install is under
    /// way, would go on as the old build (`prepareForUpdateInstall()`).
    /// Launches are allowed again when the update cycle aborts
    /// (`updateInstallDidEnd()`). An update installed as the host quits
    /// holds the quit until the helpers are quit, up to
    /// ``installOnQuitTimeout`` (`applicationShouldTerminate(_:)`).
    public func quitsHelpersBeforeInstalling(with updater: AppUpdater) {
        quitsHelpersBeforeInstalling(with: updater.policy)
    }

    /// `quitsHelpersBeforeInstalling(with:)` over Sparkle's delegate itself,
    /// which a test drives with Sparkle's own calls.
    func quitsHelpersBeforeInstalling(with policy: AppUpdaterPolicy) {
        policy.beforeInstall = { [weak self] in
            _ = await self?.prepareForUpdateInstall()
        }
        policy.updateDidAbort = { [weak self] in
            self?.updateInstallDidEnd()
        }
        installOnQuitPreparation = { [weak policy] in policy?.preparationForInstallOnQuit() }
    }

    /// The preparation an install on quit waits for; nil until
    /// `quitsHelpersBeforeInstalling(with:)`.
    private var installOnQuitPreparation: (@MainActor () -> Task<Void, Never>?)?

    /// The longest the host holds its quit for the helpers before an update
    /// installed on quit: the launcher's wait for the helpers to exit, and
    /// as long again for the launches in flight. Past it the host quits and
    /// Sparkle installs.
    public var installOnQuitTimeout: TimeInterval {
        launcher.quitTimeout * 2
    }

    /// With an update waiting for the host to quit, the quit is held
    /// (`terminateLater`) until every helper is quit, up to
    /// ``installOnQuitTimeout``, so Sparkle never replaces the bundle under
    /// a running helper; otherwise the host quits at once. A subclass that
    /// overrides this calls super.
    open func applicationShouldTerminate(_ sender: NSApplication) -> NSApplication.TerminateReply {
        terminationReply { sender.reply(toApplicationShouldTerminate: true) }
    }

    /// `applicationShouldTerminate(_:)`'s answer, with `reply` the call that
    /// lets a held quit go on.
    func terminationReply(_ reply: @escaping @MainActor () -> Void) -> NSApplication.TerminateReply {
        guard let preparation = installOnQuitPreparation?() else { return .terminateNow }
        Self.logger.info("an update installs as the host quits: quitting the helpers first")
        let timeout = installOnQuitTimeout
        let gate = TerminationGate(reply: reply)
        let timer = Task { @MainActor in
            try? await Task.sleep(for: .seconds(timeout))
            guard !Task.isCancelled else { return }
            if gate.open() {
                Self.logger.error("the helpers did not quit within \(timeout)s: quitting the host anyway")
            }
        }
        Task { @MainActor in
            await preparation.value
            timer.cancel()
            gate.open()
        }
        return .terminateLater
    }

    /// What runs before an update is installed: new helper launches are
    /// refused, the launches in flight are waited for, and each helper
    /// running from this host's bundle is asked to quit, by pid
    /// (`ApplicationSuiteProcessControl.terminate`), and waited for up to
    /// the launcher's `quitTimeout`; a helper that is not running is not
    /// asked. A helper still running when the wait ends is logged and named
    /// in its result's `stillRunning`; the install goes on. Launches stay
    /// refused until `updateInstallDidEnd()`, or at once when this
    /// preparation's task is cancelled. The suite's daemon is not stopped:
    /// it runs on through the swap, so Claude Code's `/mcp` stays up and an
    /// at-login daemon keeps running, and it restarts itself from the new
    /// bundle once it sees its bundle's version change
    /// (`ApplicationSuiteDaemonBundleWatcher`). So that it does not launch a
    /// helper for an app tool meanwhile, first of all the host writes its
    /// ``ApplicationSuiteUpdateInstallMark`` to the shared preferences,
    /// naming the bundled daemon's version, which the daemon reads before
    /// every launch; it is removed with `updateInstallDidEnd()`.
    @discardableResult
    public func prepareForUpdateInstall() async -> [ApplicationSuiteQuitResult] {
        writeUpdateInstallMark()
        let results = await launcher.refuseLaunchesForUpdateInstall()
        for result in results where !result.didQuit {
            Self.logger.error("""
                installing an update while \(result.name, privacy: .public) is still running: \
                pids \(result.stillRunning.map { String($0) }.joined(separator: ", "), privacy: .public)
                """)
        }
        if Task.isCancelled {
            Self.logger.info("update preparation cancelled: helpers may be launched again")
            updateInstallDidEnd()
        }
        return results
    }

    /// The update install ended without replacing the bundle (Sparkle
    /// aborted it): helpers may be launched again.
    public func updateInstallDidEnd() {
        launcher.allowLaunches()
        clearUpdateInstallMark()
    }

    /// Tells the suite's daemon an update of its bundled version is being
    /// installed (``ApplicationSuiteUpdateInstallMark``); nothing when the
    /// suite has no daemon, its version cannot be read or the suite is not
    /// open.
    private func writeUpdateInstallMark() {
        guard let daemon = definition.daemon, let defaults = settings?.sharedPreferences.defaults else { return }
        let bundle = ApplicationSuiteDaemonLocation.bundleURL(daemonName: daemon.name, hostBundleURL: hostBundleURL)
        guard let version = ApplicationSuiteDaemonBundleWatcher.Version.read(bundleAt: bundle) else {
            Self.logger.error("could not read the bundled daemon's version: no update mark written")
            return
        }
        ApplicationSuiteUpdateInstallMark(replacing: version, since: Date()).write(to: defaults)
    }

    /// Removes the update mark: no install is under way.
    private func clearUpdateInstallMark() {
        guard let defaults = settings?.sharedPreferences.defaults else { return }
        ApplicationSuiteUpdateInstallMark.clear(in: defaults)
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

    // MARK: - AppleScript

    /// Claims the host's update keys for Cocoa Scripting
    /// (``ApplicationSuiteHostScripting/keys``).
    @objc public func application(_ sender: NSApplication, delegateHandlesKey key: String) -> Bool {
        hostScripting.handles(key: key)
    }

    // Cocoa Scripting calls these on the main thread; Swift cannot prove it,
    // so each assumes isolation, as `ScriptingAppDelegate` does.

    open override nonisolated func value(forUndefinedKey key: String) -> Any? {
        let result = ScriptingValueBox<Any?>(nil)
        MainActor.assumeIsolated {
            guard hostScripting.handles(key: key) else {
                hostScripting.reportScriptingError(.unknownProperty(class: "application", key: key))
                return
            }
            result.value = hostScripting.value(forKey: key)
        }
        return result.value
    }

    open override nonisolated func setValue(_ value: Any?, forUndefinedKey key: String) {
        let input = ScriptingValueBox<Any?>(value)
        MainActor.assumeIsolated {
            guard hostScripting.handles(key: key) else {
                hostScripting.reportScriptingError(.unknownProperty(class: "application", key: key))
                return
            }
            hostScripting.setValue(input.value, forKey: key)
        }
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

extension ApplicationSuiteHostAppDelegate: ScriptingHost {

    /// The host's feature of `type` for a script command: its updates.
    public func feature<F: AnyObject>(_ type: F.Type) -> F? {
        hostScripting.feature(type)
    }
}

extension ApplicationSuiteHostAppDelegate {

    /// Lets a held quit go on once: by the first of the helpers' preparation
    /// and the timeout to finish.
    @MainActor
    final class TerminationGate {
        private var reply: (@MainActor () -> Void)?

        init(reply: @escaping @MainActor () -> Void) {
            self.reply = reply
        }

        /// Replies, the first time only; true when this call replied.
        @discardableResult
        func open() -> Bool {
            guard let reply else { return false }
            self.reply = nil
            reply()
            return true
        }
    }
}
