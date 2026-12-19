import AIPluginKit
import AgenticDeveloperHubSDKCore
import AgenticDeveloperHubSDKPermissions
import AgenticDeveloperHubSDKUI
import AppKit

/// Makes the suite's listed settings panels for one app, each panel's
/// settings split into the Shared card and the app's own card
/// (`ComposableSettings.ScopeCard`): the one recipe every app of a suite
/// builds its System and Appearance panels from, whether it starts from
/// `ApplicationSuiteAppDelegate` or keeps its own delegate and opens the suite
/// through `ApplicationSuiteMembership`.
@MainActor
public struct ApplicationSuiteListedPanels {

    /// The suite (whether it has a daemon decides the Daemon panel).
    public var definition: ApplicationSuiteDefinition

    /// The app's name: the title of its card.
    public var appName: String

    /// The accounts Accounts shows.
    public var accounts: AccountRegistry

    /// The private words Secrets counts; nil: no Private Words group.
    public var privacyVault: PrivacyWordsVault?

    /// What Secrets' Show Secrets Window… does; nil: the toolkit's window over
    /// ``privacyVault``.
    public var showSecretsWindow: (@MainActor () -> Void)?

    /// The AI providers AI Providers edits.
    public var pluginManager: AIPluginManager

    /// The key commands Keyboard Shortcuts lists.
    public var keyCommandRegistry: KeyCommandRegistry

    /// The permissions the app asks for, grouped by the suite's record
    /// (`ApplicationSuitePermissionRecord`).
    public var permissions: [AgenticDeveloperHubSDKPermissions.Permission]

    /// What the Daemon panel shows and acts through (registration, run mode);
    /// nil: the panel shows the daemon as not registered, its action off.
    public var daemonController: (any ApplicationSuiteDaemonControlling)?

    /// The General panel; the default is the app's card with Startup and
    /// Window Behavior only.
    public var makeGeneral: @MainActor () -> GeneralSettingsPanelViewController

    public init(
        definition: ApplicationSuiteDefinition,
        appName: String,
        accounts: AccountRegistry = AccountRegistry(),
        privacyVault: PrivacyWordsVault? = nil,
        showSecretsWindow: (@MainActor () -> Void)? = nil,
        pluginManager: AIPluginManager,
        keyCommandRegistry: KeyCommandRegistry = .shared,
        permissions: [AgenticDeveloperHubSDKPermissions.Permission] = ApplicationSuitePermissionRecord.permissions,
        daemonController: (any ApplicationSuiteDaemonControlling)? = nil,
        makeGeneral: (@MainActor () -> GeneralSettingsPanelViewController)? = nil
    ) {
        self.definition = definition
        self.appName = appName
        self.accounts = accounts
        self.privacyVault = privacyVault
        self.showSecretsWindow = showSecretsWindow
        self.pluginManager = pluginManager
        self.keyCommandRegistry = keyCommandRegistry
        self.permissions = permissions
        self.daemonController = daemonController
        self.makeGeneral = makeGeneral ?? {
            GeneralSettingsPanelViewController(showsTabBehavior: false, appCardTitle: appName)
        }
    }

    /// One listed panel; nil for the Daemon panel of a suite with no daemon.
    public func make(_ listed: ApplicationSuiteSettingsLayout.ListedPanel) -> (any ComposableSettingsPanel)? {
        switch listed {
        case .general:
            return makeGeneral()
        case .accounts:
            return ApplicationSuiteCardPanel(
                card: .shared, content: AccountsSettingsPanelViewController(registry: accounts))
        case .aiProviders:
            return ApplicationSuiteCardPanel(
                card: .shared, content: AIPanelViewController(pluginManager: pluginManager))
        case .daemon:
            return definition.daemon.map {
                ApplicationSuiteDaemonSettingsPanel(
                    daemon: $0, controller: daemonController, defaultRunMode: definition.daemonDefaultRunMode)
            }
        case .keyboardShortcuts:
            return KeyCommandsSettingsPanelViewController(
                registry: keyCommandRegistry, title: listed.title, appCardTitle: appName)
        case .permissions:
            return PermissionsSettingsPanelViewController(
                permissions: permissions,
                cards: .init(appCardTitle: appName, isShared: ApplicationSuitePermissionRecord.isShared))
        case .secrets:
            return SecretsSettingsPanel(
                appCardTitle: appName, vault: privacyVault, showSecretsWindow: showSecretsWindow)
        case .appearanceGeneral:
            return AppearanceSettingsPanelViewController(showsMenuBarGroup: false).headedByCard(.shared)
        case .spacing:
            return SpacingSettingsPanelViewController().headedByCard(.shared)
        case .themes:
            return ApplicationSuiteCardPanel(card: .shared, content: ThemeSettingsPanelViewController())
        }
    }

    /// Every listed panel of the suite's layout, by kind.
    public func makeAll() -> [ApplicationSuiteSettingsLayout.ListedPanel: any ComposableSettingsPanel] {
        let layout = ApplicationSuiteSettingsLayout(definition: definition, appName: appName)
        var panels: [ApplicationSuiteSettingsLayout.ListedPanel: any ComposableSettingsPanel] = [:]
        for kind in layout.listedPanels {
            panels[kind] = make(kind)
        }
        return panels
    }
}
