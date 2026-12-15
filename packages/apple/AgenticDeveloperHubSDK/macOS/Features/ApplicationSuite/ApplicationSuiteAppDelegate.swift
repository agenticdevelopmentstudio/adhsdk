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
/// toolkit's standard main menu and gives the app a settings window with a
/// General panel.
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

    /// The app's own settings panels, shown after General.
    public var additionalSettingsPanels: () -> [any ComposableSettingsPanel] = { [] }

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
    }

    // MARK: - Settings

    /// The General panel. The host type adds its Dock and Menu Bar group.
    open func makeGeneralPanel() -> GeneralSettingsPanelViewController {
        GeneralSettingsPanelViewController(showsTabBehavior: false)
    }

    /// Builds the settings window (General, then `additionalSettingsPanels`)
    /// once; launching calls it, and a test calls it without launching.
    public func makeSettingsWindow() {
        guard settingsWindow == nil else { return }
        let window = ComposableSettings.SettingsWindow()
        let general = makeGeneralPanel()
        generalPanel = general
        window.settingPanels = [general] + additionalSettingsPanels()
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
