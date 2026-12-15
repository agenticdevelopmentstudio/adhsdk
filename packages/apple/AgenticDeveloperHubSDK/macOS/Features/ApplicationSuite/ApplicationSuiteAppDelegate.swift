import AIPluginKit
import AgenticDeveloperHubSDKCore
import AgenticDeveloperHubSDKCoreMacOS
import AgenticDeveloperHubSDKDatabase
import AgenticDeveloperHubSDKUI
import AppKit
import OSLog

/// What every app of a suite starts from: given the suite definition and the
/// app's name, it opens the app's suite settings and installs them into
/// `UserSettings.shared` (so a shared setting another app writes reaches
/// it), opens the app's own database in the data area, installs the
/// toolkit's standard main menu and gives the app the suite's settings
/// window (`ApplicationSuiteSettingsLayout`): System and Appearance with the
/// suite's listed panels, each panel's settings under a Shared card or a card
/// titled with the app's name, then the app's own panels.
///
/// An app is built from one of its two kinds: `ApplicationSuiteHelperAppDelegate`
/// or `ApplicationSuiteHostAppDelegate`. Its `main.swift` makes one and calls
/// ``run()``; the app's own windows and panels come in through ``didLaunch``
/// and ``additionalSettingsPanels``.
@MainActor
open class ApplicationSuiteAppDelegate: NSObject, NSApplicationDelegate {

    /// The suite.
    public let definition: ApplicationSuiteDefinition

    /// This app's name in the definition.
    public let appName: String

    /// The environment read for `APP_TEST_HOME`.
    public let environment: [String: String]

    /// This app's suite settings, installed at launch.
    public private(set) var settings: ApplicationSuiteSettings?

    /// This app's own database, `<area>/<App>/<App>.db`, opened at launch.
    public private(set) var database: AppDatabase?

    /// The settings window, made at launch.
    public private(set) var settingsWindow: ComposableSettings.SettingsWindow?

    /// The General panel, made at launch (its view loads when first shown).
    public private(set) var generalPanel: GeneralSettingsPanelViewController?

    /// The main menu installed at launch.
    public private(set) var mainMenu: NSMenu?

    /// Called once the suite's parts are in place: the app adds its own
    /// windows here.
    public var didLaunch: ((ApplicationSuiteAppDelegate) -> Void)?

    /// The app's own settings panels, each filed under the heading (and
    /// section) its descriptor names, shown after the suite's listed ones.
    /// One with no heading is filed under the app's name.
    public var additionalSettingsPanels: () -> [any ComposableSettingsPanel] = { [] }

    /// The order of the headings the app's own panels are filed under.
    public var additionalSettingsHeadings: [String] = []

    /// The settings window's topics, top to bottom, once it is made.
    public private(set) var settingsTopics: [any ComposableSettingsPanel] = []

    /// The listed panels of the window, once it is made.
    public private(set) var listedSettingsPanels:
        [ApplicationSuiteSettingsLayout.ListedPanel: any ComposableSettingsPanel] = [:]

    /// The accounts Accounts shows; the app adds the hub account, whose
    /// session is the suite's (`ApplicationSuiteHubSession`). Set before the
    /// window is made (``willMakeSettingsWindow``).
    public var accounts = AccountRegistry()

    /// The private words Secrets counts; nil: no Private Words group. Set
    /// before the window is made (``willMakeSettingsWindow``).
    public var privacyVault: PrivacyWordsVault?

    /// Called as the settings window is about to be made, once the suite's
    /// settings are open at launch: where the app sets ``accounts`` and
    /// ``privacyVault`` from ``settings``.
    public var willMakeSettingsWindow: ((ApplicationSuiteAppDelegate) -> Void)?

    /// Where the app's key commands are registered; the suite's shared
    /// section (`ApplicationSuiteKeyCommands`) is installed into it at
    /// launch. Set before ``run()``.
    public var keyCommandRegistry: KeyCommandRegistry = .shared

    /// The AI plugins, made at launch once the suite's settings are
    /// installed, so the AI provider configurations are the suite's.
    public private(set) var aiPlugins: AIPluginsCoordinator?

    /// The suite's layout for this app.
    public var settingsLayout: ApplicationSuiteSettingsLayout {
        ApplicationSuiteSettingsLayout(definition: definition, appName: appName)
    }

    /// Holds the app's activation policy at `.prohibited` whatever the suite
    /// asks for, recording the request in ``requestedActivationPolicy``
    /// instead: for a test that drives the app and must never let it come
    /// forward. Set before ``run()``.
    public var holdsActivationProhibited = false

    /// The activation policy the app last asked for.
    public private(set) var requestedActivationPolicy: NSApplication.ActivationPolicy?

    /// - Parameters:
    ///   - definition: the suite.
    ///   - appName: one of the definition's apps.
    ///   - environment: read for `APP_TEST_HOME`.
    public init(
        definition: ApplicationSuiteDefinition,
        appName: String,
        environment: [String: String] = ProcessInfo.processInfo.environment
    ) {
        self.definition = definition
        self.appName = appName
        self.environment = environment
        super.init()
    }

    /// This app's entry in the definition (name and bundle id); nil only for
    /// a name the definition does not hold, which fails at launch.
    public var member: ApplicationSuiteMember? {
        definition.apps.first { $0.name == appName }
    }

    /// Whether `appName` is one this kind of app may be. The helper type
    /// accepts the definition's helpers, the host type its host.
    open var acceptsAppName: Bool {
        definition.apps.contains { $0.name == appName }
    }

    /// The delegate kept alive for the run (`NSApplication.delegate` is weak).
    private static var running: ApplicationSuiteAppDelegate?

    /// Makes this the app's delegate and runs the app. Does not return.
    public func run() -> Never {
        Self.running = self
        let application = NSApplication.shared
        if holdsActivationProhibited {
            application.setActivationPolicy(.prohibited)
        }
        application.delegate = self
        application.run()
        exit(0)
    }

    // MARK: - Launch

    open func applicationDidFinishLaunching(_ notification: Notification) {
        do {
            try openSuite()
        } catch {
            let message = "\(appName) could not open its suite settings: \(error)"
            Self.logger.error("\(message, privacy: .public)")
            FileHandle.standardError.write(Data("error: \(message)\n".utf8))
            exit(1)
        }
        aiPlugins = AIPluginsCoordinator(appName: appName, providerStorage: .appSettings)
        keyCommandRegistry.install(ApplicationSuiteKeyCommands.section { [weak self] in self?.showSettings(nil) })
        installMainMenu()
        makeSettingsWindow()
        startPresentation()
        didLaunch?(self)
    }

    /// Opens the suite: the settings (installed into `store`) and the app's
    /// database. Throws the definition's error for a name it does not hold,
    /// before anything is installed.
    /// - Parameters:
    ///   - store: the settings store the suite's providers go into.
    ///   - realHome: the home without a scratch home; tests pass a scratch root.
    public func openSuite(
        into store: SettingsStore = UserSettings.shared,
        realHome: URL = ApplicationSuiteDataArea.realUserHome
    ) throws {
        guard acceptsAppName else {
            throw ApplicationSuiteSettings.OpenError.unknownApp(appName)
        }
        let settings = try ApplicationSuiteSettings(
            definition: definition, appName: appName, environment: environment, realHome: realHome)
        settings.install(into: store)
        self.settings = settings
        database = try settings.dataArea.openDatabase(forApp: appName)
        let name = appName, area = settings.dataArea.url.path
        Self.logger.info("\(name, privacy: .public) opened its suite settings in \(area, privacy: .public)")
    }

    // MARK: - Main menu

    /// The standard main menu: the app's name, Settings… (⌘,) and whatever
    /// a kind adds. A kind overrides to add its sections.
    open func mainMenuConfiguration() -> StandardMainMenu.Configuration {
        StandardMainMenu.Configuration(
            appName: appName,
            settings: MainMenuCommand("Settings…", action: #selector(showSettings(_:)), target: self, key: ","))
    }

    private func installMainMenu() {
        mainMenu = StandardMainMenu.install(mainMenuConfiguration())
        // Settings… shows the shared command's chord, and follows a rebind.
        if let item = Self.item(in: mainMenu, identifier: "menu.app.settings") {
            KeyCommandMenuBridge.bind(
                item, toCommand: ApplicationSuiteKeyCommands.showSettingsID, registry: keyCommandRegistry)
        }
    }

    private static func item(in menu: NSMenu?, identifier: String) -> NSMenuItem? {
        for item in menu?.items ?? [] {
            if item.accessibilityIdentifier() == identifier { return item }
            if let found = self.item(in: item.submenu, identifier: identifier) { return found }
        }
        return nil
    }

    // MARK: - Settings

    /// The General panel, its settings in a card titled with the app's
    /// name. The host type adds its Dock and Menu Bar group.
    open func makeGeneralPanel() -> GeneralSettingsPanelViewController {
        GeneralSettingsPanelViewController(showsTabBehavior: false, appCardTitle: appName)
    }

    /// One of the suite's listed panels, its settings split into the Shared
    /// card and the app's (`ComposableSettings.ScopeCard`).
    open func makeListedPanel(_ listed: ApplicationSuiteSettingsLayout.ListedPanel) -> (any ComposableSettingsPanel)? {
        switch listed {
        case .general:
            let general = makeGeneralPanel()
            generalPanel = general
            return general
        case .accounts:
            return ApplicationSuiteCardPanel(
                card: .shared, content: AccountsSettingsPanelViewController(registry: accounts))
        case .aiProviders:
            let manager = aiPlugins?.pluginManager ?? AIPluginManager(appName: appName)
            return ApplicationSuiteCardPanel(card: .shared, content: AIPanelViewController(pluginManager: manager))
        case .daemon:
            return definition.daemon.map { ApplicationSuiteDaemonSettingsPanel(daemon: $0) }
        case .keyboardShortcuts:
            return KeyCommandsSettingsPanelViewController(
                registry: keyCommandRegistry, title: listed.title, appCardTitle: appName)
        case .permissions:
            return PermissionsSettingsPanelViewController(
                permissions: ApplicationSuitePermissionRecord.permissions,
                cards: .init(appCardTitle: appName, shared: ApplicationSuitePermissionRecord.shared))
        case .secrets:
            return SecretsSettingsPanel(appCardTitle: appName, vault: privacyVault)
        case .appearanceGeneral:
            return AppearanceSettingsPanelViewController(showsMenuBarGroup: false).headedByCard(.shared)
        case .spacing:
            return SpacingSettingsPanelViewController().headedByCard(.shared)
        case .themes:
            return ApplicationSuiteCardPanel(card: .shared, content: ThemeSettingsPanelViewController())
        }
    }

    /// Builds the settings window from the suite's layout once: System and
    /// Appearance with the listed panels, then `additionalSettingsPanels`
    /// under their headings. Launching calls it; a test calls it without
    /// launching.
    public func makeSettingsWindow() {
        guard settingsWindow == nil else { return }
        willMakeSettingsWindow?(self)
        let layout = settingsLayout
        var listed: [ApplicationSuiteSettingsLayout.ListedPanel: any ComposableSettingsPanel] = [:]
        for kind in layout.listedPanels {
            listed[kind] = makeListedPanel(kind)
        }
        listedSettingsPanels = listed
        let topics = layout.arrange(
            listed: listed, own: additionalSettingsPanels(), ownHeadingOrder: additionalSettingsHeadings)
        settingsTopics = topics
        let window = ComposableSettings.SettingsWindow()
        // The layout's order is the order: an alphabetical pass would mix
        // the listed panels in with the app's own.
        window.viewController?.sortsPanelsByTitle = false
        window.settingPanels = topics
        settingsWindow = window
    }

    /// Opens the settings window (Settings…).
    @objc open func showSettings(_ sender: Any?) {
        settingsWindow?.showWindow()
    }

    // MARK: - Presentation

    /// Sets how the app shows itself (its activation policy, a status item).
    /// The helper type is a Dock app; the host type follows its switches.
    open func startPresentation() {
        applyActivationPolicy(.regular)
    }

    /// Asks for an activation policy: applied, unless the app is held at
    /// `.prohibited`, in which case it is only recorded.
    public func applyActivationPolicy(_ policy: NSApplication.ActivationPolicy) {
        requestedActivationPolicy = policy
        guard !holdsActivationProhibited else { return }
        NSApplication.shared.setActivationPolicy(policy)
    }
}

extension ApplicationSuiteAppDelegate: Loggable {
    public static nonisolated let logger = makeLogger()
}
