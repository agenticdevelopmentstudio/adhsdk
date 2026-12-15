import AgenticDeveloperHubSDKCore
import AgenticDeveloperHubSDKHubAuth
import AgenticDeveloperHubSDKMacOS
import AppKit

/// What the sample hands the suite's settings window: the hub account over
/// the suite's one session, the private words every app counts, and, for
/// each app, one key command and one settings panel of its own, so each card
/// of the layout has something in it.
extension SampleSuite {

    /// The private words file every app of the sample reads: `<area>/PrivateWords.json`.
    static let privateWordsFileName = "PrivateWords.json"

    /// The app's own command section's title and its one command.
    static let ownCommandSectionTitle = "Sample Window"
    static let ownCommandID = "sample_suite.show_window"

    /// The app's own settings panel's title.
    static let ownPanelTitle = "Sample"

    @MainActor
    static func attachSettingsParts(to app: ApplicationSuiteAppDelegate) {
        app.keyCommandRegistry.install(ownCommandSection(for: app))
        app.additionalSettingsPanels = { [ownPanel(for: app)] }
        app.willMakeSettingsWindow = { app in
            guard let settings = app.settings else { return }
            app.accounts = AccountRegistry(accounts: [hubAccount(settings: settings)])
            let words = settings.dataArea.url.appendingPathComponent(privateWordsFileName, isDirectory: false)
            let vault = PrivacyWordsVault(
                store: JSONFilePrivacyWordStore(fileURL: words), authenticator: UnattendedOwnerAuthenticator())
            app.privacyVault = vault
            #if DEBUG
            // Debug builds compose the testing words, as the Kitchen does, so
            // Secrets shows their rows in the app's card.
            let testing = PrivacyTestingWords(vault: vault)
            testing.start()
            testingWords = testing
            #endif
        }
    }

    #if DEBUG
    /// The Debug testing words, kept for the run.
    @MainActor private static var testingWords: PrivacyTestingWords?
    #endif

    /// The hub account, its session the suite's (`ApplicationSuiteHubSession`):
    /// signing in or out in one app does so in all.
    @MainActor
    static func hubAccount(settings: ApplicationSuiteSettings) -> HubAccount {
        let session = ApplicationSuiteHubSession(settings: settings)
        let store = KeyValueSessionStore(items: .init(
            get: { session.value(forKey: $0) },
            set: { value, key in session.set(value, forKey: key) },
            delete: { session.delete(forKey: $0) }))
        // The cached user and recents go to the app's own preferences in the
        // data area, never `.standard`: restoring the session there wrote an
        // empty `~/Library/Preferences/<bundle id>.plist` from scratch-home
        // runs (seen 2026-12-14).
        return HubAccount.live(sessionStore: store, defaults: settings.provider.perAppDefaults)
    }

    /// One command of the app's own (not shared): shows the sample window.
    /// It ships with no chord, listed until the user gives it one.
    @MainActor
    static func ownCommandSection(for app: ApplicationSuiteAppDelegate) -> KeyCommandSection {
        let appName = app.appName
        return KeyCommandSection(
            title: ownCommandSectionTitle,
            scope: .app,
            commands: [
                KeyCommandDescriptor(
                    id: ownCommandID,
                    title: "Show \(appName) Window",
                    run: { MainActor.assumeIsolated { SampleSuiteWindowKeeper.show(title: appName) } })
            ])
    }

    /// A panel of the app's own, filed under the app's own heading (its
    /// name, the layout's answer for a panel naming no heading).
    @MainActor
    static func ownPanel(for app: ApplicationSuiteAppDelegate) -> ComposableSettings.SettingsPanelViewController {
        SampleSuiteOwnPanel(appName: app.appName, bundleIdentifier: app.member?.bundleIdentifier ?? "")
    }
}

/// The sample's own panel: its one row, the app's bundle id, in the app's card.
@MainActor
final class SampleSuiteOwnPanel: ComposableSettings.SettingsPanelViewController {

    let appName: String
    let bundleIdentifier: String

    init(appName: String, bundleIdentifier: String) {
        self.appName = appName
        self.bundleIdentifier = bundleIdentifier
        super.init(with: ComposableSettings.SettingsPanelDescriptor(
            title: SampleSuite.ownPanelTitle,
            icon: NSImage(systemSymbolName: "square.grid.2x2", accessibilityDescription: nil)))
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    override func viewDidLoad() {
        super.viewDidLoad()
        settingsView.addCardHeading(.app(appName))
        let group = ComposableSettings.GroupView(withTitle: "Bundle")
        group.addSettingSubview(ThemedLabel(string: bundleIdentifier))
        addGroup(group)
    }
}
