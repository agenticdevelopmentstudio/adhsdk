import AIPluginKit
import AgenticDeveloperHubSDKCore
import AgenticDeveloperHubSDKPermissions
import AppKit
import OSLog

/// An app joining its suite while keeping its own app delegate: what
/// `ApplicationSuiteAppDelegate` does at launch, as parts an existing app
/// composes. An app whose delegate already has a base of its own (the
/// scripting delegate, a feature graph built before launch) opens its
/// membership first thing and builds the rest from it:
///
/// 1. ``open(definition:appName:environment:into:keyCommandRegistry:)`` opens
///    the app's suite settings and installs them into the settings store, so
///    a shared setting another app writes reaches this one, and installs the
///    suite's shared key commands (Settings…).
/// 2. ``settingsCoordinator(listedPanels:ownPanels:ownHeadingOrder:commandRegistry:)``
///    makes the settings window's coordinator in the suite's layout: the
///    listed System and Appearance panels (``ApplicationSuiteListedPanels``),
///    then the app's own; a panel the app adds later is filed by the same
///    layout.
/// 3. ``bindSettingsMenuItem(in:)`` binds the main menu's Settings… to the
///    shared command, once the app has installed its menu.
///
/// The app's stores are already the suite's: a bundle that names its suite's
/// App Group (`AppStorageLocation.suiteAppGroupInfoKey`) keeps its folder in
/// the data area.
@MainActor
public final class ApplicationSuiteMembership {

    /// The suite.
    public let definition: ApplicationSuiteDefinition

    /// This app's name in the suite.
    public let appName: String

    /// This app's suite settings, installed.
    public let settings: ApplicationSuiteSettings

    /// Where the shared key commands were installed.
    public let keyCommandRegistry: KeyCommandRegistry

    /// What Settings… does; set once the app's settings window exists
    /// (``settingsCoordinator(listedPanels:ownPanels:ownHeadingOrder:commandRegistry:)``
    /// sets it).
    public var showSettings: (@MainActor () -> Void)?

    /// The daemon's controller, once
    /// ``makeDaemonController(isHost:hostBundleURL:registration:connector:connectsUnderTestHome:)``
    /// made it; nil before, and for a suite that declares no daemon.
    public private(set) var daemonController: ApplicationSuiteDaemonController?

    private init(
        definition: ApplicationSuiteDefinition, appName: String, settings: ApplicationSuiteSettings,
        keyCommandRegistry: KeyCommandRegistry
    ) {
        self.definition = definition
        self.appName = appName
        self.settings = settings
        self.keyCommandRegistry = keyCommandRegistry
    }

    /// Opens the app's suite settings, installs them into `store` and the
    /// suite's shared key commands into `keyCommandRegistry`.
    /// - Throws: `ApplicationSuiteSettings.OpenError` for an app the suite
    ///   does not hold or preferences that will not open; nothing is
    ///   installed then.
    public static func open(
        definition: ApplicationSuiteDefinition,
        appName: String,
        environment: [String: String] = ProcessInfo.processInfo.environment,
        into store: SettingsStore = UserSettings.shared,
        keyCommandRegistry: KeyCommandRegistry = .shared
    ) throws -> ApplicationSuiteMembership {
        let settings = try ApplicationSuiteSettings(definition: definition, appName: appName, environment: environment)
        settings.install(into: store)
        let membership = ApplicationSuiteMembership(
            definition: definition, appName: appName, settings: settings, keyCommandRegistry: keyCommandRegistry)
        keyCommandRegistry.install(ApplicationSuiteKeyCommands.section { [weak membership] in
            membership?.showSettings?()
        })
        let area = settings.dataArea.url.path
        logger.info("\(appName, privacy: .public) joined its suite; data area \(area, privacy: .public)")
        return membership
    }

    /// The running bundle's suite (`ApplicationSuiteDefinition.mainBundle`),
    /// joined as the app its `CFBundleName` names; nil for a bundle that
    /// names no suite.
    public static func openMainBundle(
        environment: [String: String] = ProcessInfo.processInfo.environment,
        into store: SettingsStore = UserSettings.shared,
        keyCommandRegistry: KeyCommandRegistry = .shared
    ) throws -> ApplicationSuiteMembership? {
        guard let definition = ApplicationSuiteDefinition.mainBundle else { return nil }
        return try open(
            definition: definition, appName: AppStorageLocation.displayName, environment: environment,
            into: store, keyCommandRegistry: keyCommandRegistry)
    }

    /// Why a suite app could not join its suite.
    public enum JoinError: Error, Equatable, LocalizedError {
        /// The running bundle's Info.plist names no suite: a broken build of
        /// an app that is always one of a suite's.
        case bundleNamesNoSuite

        public var errorDescription: String? {
            "this bundle's Info.plist names no application suite"
        }
    }

    /// ``openMainBundle(environment:into:keyCommandRegistry:)`` for an app
    /// that is always one of a suite's: a bundle that names no suite throws.
    public static func openRequiredMainBundle(
        environment: [String: String] = ProcessInfo.processInfo.environment,
        into store: SettingsStore = UserSettings.shared,
        keyCommandRegistry: KeyCommandRegistry = .shared
    ) throws -> ApplicationSuiteMembership {
        guard let membership = try openMainBundle(
            environment: environment, into: store, keyCommandRegistry: keyCommandRegistry)
        else { throw JoinError.bundleNamesNoSuite }
        return membership
    }

    /// Makes the daemon's controller as `ApplicationSuiteAppDelegate` does
    /// (`ApplicationSuiteDaemonControllerFactory`), once, and keeps it in
    /// ``daemonController``; nil when the suite declares no daemon. Under a
    /// scratch home it never registers, and connects only with
    /// `connectsUnderTestHome`. The app starts it (`start()`) at launch.
    /// - Parameters:
    ///   - isHost: whether this app is the suite's host.
    ///   - hostBundleURL: the host's bundle; nil: found from this bundle.
    ///   - registration: nil: `SMAppService` in the host, the host's published
    ///     status in a helper.
    ///   - connector: makes the XPC connection.
    ///   - connectsUnderTestHome: lets a scratch home connect and attach.
    @discardableResult
    public func makeDaemonController(
        isHost: Bool = false,
        hostBundleURL: URL? = nil,
        registration: (any ApplicationSuiteDaemonRegistering)? = nil,
        connector: any ApplicationSuiteDaemonConnecting = ApplicationSuiteMachServiceConnector(),
        connectsUnderTestHome: Bool = false
    ) -> ApplicationSuiteDaemonController? {
        if let daemonController { return daemonController }
        daemonController = ApplicationSuiteDaemonControllerFactory.make(
            definition: definition, appName: appName, settings: settings, isHost: isHost,
            hostBundleURL: hostBundleURL, registration: registration, connector: connector,
            connectsUnderTestHome: connectsUnderTestHome)
        return daemonController
    }

    /// The listed panels' recipe for this app: its suite, name and key
    /// commands, with what the app hands in (see ``ApplicationSuiteListedPanels``).
    /// The Daemon panel shows `daemonController`, or with nil passed the
    /// membership's own ``daemonController``.
    public func listedPanels(
        accounts: AccountRegistry,
        privacyVault: PrivacyWordsVault?,
        showSecretsWindow: (@MainActor () -> Void)? = nil,
        pluginManager: AIPluginManager,
        permissions: [AgenticDeveloperHubSDKPermissions.Permission] = ApplicationSuitePermissionRecord.permissions,
        daemonController: (any ApplicationSuiteDaemonControlling)? = nil,
        makeGeneral: (@MainActor () -> GeneralSettingsPanelViewController)? = nil
    ) -> ApplicationSuiteListedPanels {
        ApplicationSuiteListedPanels(
            definition: definition, appName: appName, accounts: accounts, privacyVault: privacyVault,
            showSecretsWindow: showSecretsWindow, pluginManager: pluginManager,
            keyCommandRegistry: keyCommandRegistry, permissions: permissions,
            daemonController: daemonController ?? self.daemonController, makeGeneral: makeGeneral)
    }

    /// The layout this app's settings window follows.
    public var layout: ApplicationSuiteSettingsLayout {
        ApplicationSuiteSettingsLayout(definition: definition, appName: appName)
    }

    /// The settings window's coordinator in the suite's layout: the listed
    /// panels `listedPanels` makes, then `ownPanels` and every panel the app
    /// adds later (`addPanel`), each filed under its heading
    /// (`ApplicationSuiteSettingsLayout.arrange`). Settings… shows its window.
    public func settingsCoordinator(
        listedPanels: ApplicationSuiteListedPanels,
        ownPanels: [any ComposableSettingsPanel] = [],
        ownHeadingOrder: [String] = [],
        commandRegistry: CommandRegistry
    ) -> ComposableSettings.AppCoordinator {
        let listed = listedPanels.makeAll()
        let layout = self.layout
        let listedIDs = Set(listed.values.map { ObjectIdentifier($0) })
        let coordinator = ComposableSettings.AppCoordinator(
            settingsPanels: layout.listedPanels.compactMap { listed[$0] } + ownPanels,
            arrangement: { panels in
                layout.arrange(
                    listed: listed,
                    own: panels.filter { !listedIDs.contains(ObjectIdentifier($0)) },
                    ownHeadingOrder: ownHeadingOrder)
            },
            commandRegistry: commandRegistry)
        showSettings = { [weak coordinator] in coordinator?.showWindow() }
        return coordinator
    }

    /// Binds the main menu's Settings… (`menu.app.settings`) to the shared
    /// command, so it shows the command's chord and follows a rebind. Call
    /// after the app installs its main menu; false when it has no such item.
    @discardableResult
    public func bindSettingsMenuItem(in menu: NSMenu?) -> Bool {
        guard let item = Self.item(in: menu, identifier: "menu.app.settings") else { return false }
        KeyCommandMenuBridge.bind(
            item, toCommand: ApplicationSuiteKeyCommands.showSettingsID, registry: keyCommandRegistry)
        return true
    }

    private static func item(in menu: NSMenu?, identifier: String) -> NSMenuItem? {
        for item in menu?.items ?? [] {
            if item.accessibilityIdentifier() == identifier { return item }
            if let found = self.item(in: item.submenu, identifier: identifier) { return found }
        }
        return nil
    }
}

extension ApplicationSuiteMembership: Loggable {
    public static nonisolated let logger = makeLogger()
}
