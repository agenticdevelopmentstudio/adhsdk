import AppKit
import AgenticDeveloperHubSDKCore
import AgenticDeveloperHubSDKUI

/// Settings > Features > Secrets: when the window locks itself
/// (``SecretsLockPolicy``), and in Debug builds only the switch onto a file
/// of testing words (``PrivacyTestingWords``). The window itself opens from
/// Window > Show Secrets Window and the privacy toolbar's Secrets button.
///
/// The Secrets window's gear shows the same panel in a popover.
@MainActor
public final class SecretsSettingsPanel: ComposableSettings.SettingsPanelViewController, UnscriptableSettingsPanel {

    static let lockInactiveIdentifier = "settings.secrets.lock.app-inactive"
    static let lockSleepIdentifier = "settings.secrets.lock.sleep"
    static let lockIdleIdentifier = "settings.secrets.lock.idle"
    static let testingWordsIdentifier = "settings.secrets.testing-words"
    static let testingWordsPathIdentifier = "settings.secrets.testing-words-path"

    static let privateWordsCountIdentifier = "settings.secrets.private-words.count"
    static let showSecretsWindowIdentifier = "settings.secrets.show-window"

    /// The title of the Private Words group.
    public static let privateWordsTitle = "Private Words"
    /// The Show Secrets Window button's title.
    public static let showSecretsWindowTitle = "Show Secrets Window…"

    /// In an app of a suite, the app's name: the private words and the
    /// locking settings are the suite's, under the Shared card, and the
    /// Debug testing words the app's own, under a card titled with it
    /// (`ComposableSettings.ScopeCard`). Nil: no cards.
    public let appCardTitle: String?

    /// The words whose count the Private Words group shows; nil: no Private
    /// Words group.
    private let vault: PrivacyWordsVault?

    /// Opens the Secrets window, from the Private Words group.
    private let showSecretsWindow: (@MainActor () -> Void)?

    /// - Parameters:
    ///   - appCardTitle: the app's name in a suite (see ``appCardTitle``).
    ///   - vault: the private words, counted in a Private Words group; nil
    ///     for none.
    ///   - showSecretsWindow: what Show Secrets Window… does; nil: the
    ///     toolkit's Secrets window over `vault`.
    public init(
        appCardTitle: String? = nil,
        vault: PrivacyWordsVault? = nil,
        showSecretsWindow: (@MainActor () -> Void)? = nil
    ) {
        self.appCardTitle = appCardTitle
        self.vault = vault
        self.showSecretsWindow = showSecretsWindow
        super.init(with: ComposableSettings.SettingsPanelDescriptor(
            title: "Secrets",
            icon: NSImage(systemSymbolName: "key", accessibilityDescription: nil)
        ))
    }

    @available(*, unavailable)
    public required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    public override var searchKeywords: [String] {
        ["secrets", "privacy words", "private words", "lock", "sleep", "idle", "inactivity",
         "background", "password", "terminal", "conceal", "stand-in"]
    }

    public override var helpContent: ComposableSettings.PanelHelp? {
        ComposableSettings.PanelHelp(topics: [
            .init(
                title: "Private Words",
                body: "The words are one list, kept in the keychain and shared by the web "
                    + "browsers' privacy and the private terminals. Each word can be turned off "
                    + "without deleting it. Sites says where on the web it applies, as "
                    + "comma-separated patterns: * is every page; google.com/* every page on "
                    + "google.com; foo.com/hi/* the pages under foo.com/hi; *.google.com any "
                    + "host ending in .google.com. Terminal says which private terminals it "
                    + "applies in, as .gitignore patterns over the directory each terminal "
                    + "started in: * is every one; a name such as adkitchen is any directory of "
                    + "that name and everything inside it; a pattern with a slash is anchored at "
                    + "the root of the disk, ~ being your home folder, so ~/work/** is "
                    + "everything under ~/work; ! takes a directory back out, and the last "
                    + "pattern that matches decides. An empty Terminal is no terminal. "
                    + "Every change is saved as you make it; a row with only one of its two "
                    + "words is tinted and saved once it has both."
            ),
            .init(
                title: "The Secrets Window",
                body: "Open it from Window > Show Secrets Window, or from Secrets in a web "
                    + "browser's privacy toolbar. It opens with its contents hidden behind an "
                    + "eye with a line through it; Unlock Secrets asks you to authenticate. "
                    + "Turning testing words on or off locks it again, so the other words need "
                    + "authenticating too. While it is not the front "
                    + "window its contents are hidden the same way. The eye in its toolbar hides "
                    + "them until pressed again; the lock hides them and needs you to "
                    + "authenticate before they show again. Nothing outside the app can read "
                    + "the words off it: it is closed to accessibility, and while the words "
                    + "show it is left out of screenshots and screen sharing."
            ),
            .init(
                title: "Locking",
                body: "The Secrets window locks itself when the app goes to the background, "
                    + "when the Mac sleeps, its display sleeps, its screen locks or you switch "
                    + "users, and after the chosen number of minutes without a key press, "
                    + "click or scroll anywhere in the app, whether the window is in front or "
                    + "not. Each can be turned off here."
            )
        ])
    }

    public override func viewDidLoad() {
        super.viewDidLoad()
        if appCardTitle != nil { settingsView.addCardHeading(.shared) }
        if vault != nil { addGroup(makePrivateWordsGroup()) }
        addGroup(makeLockingGroup())
        #if DEBUG
        if PrivacyTestingWords.isAvailable {
            if let appCardTitle { settingsView.addCardHeading(.app(appCardTitle)) }
            addGroup(makeTestingWordsGroup())
        }
        #endif
    }

    /// How many private words there are and the button that opens their
    /// window. Reading them never prompts; seeing them does, in the window.
    private func makePrivateWordsGroup() -> ComposableSettings.GroupView {
        let group = ComposableSettings.GroupView(withTitle: Self.privateWordsTitle)
        let label = ThemedLabel(string: Self.countText(vault.flatMap { Self.wordCount(in: $0) }))
        _ = label.accessibilityID(Self.privateWordsCountIdentifier)
        group.addSettingSubview(label)
        let button = ComposableSettings.ButtonView(
            viewModel: ComposableSettings.ButtonViewModel(
                title: Self.showSecretsWindowTitle,
                wasPressedCallback: { [weak self] in self?.openSecretsWindow() }),
            placement: .centered)
        _ = button.accessibilityID(Self.showSecretsWindowIdentifier)
        group.addSettingSubview(button)
        return group
    }

    /// The words' count, reading them from their store if they have not been
    /// read yet; nil when they cannot be read.
    static func wordCount(in vault: PrivacyWordsVault) -> Int? {
        if !vault.isLoaded { _ = try? vault.load() }
        return vault.words?.count
    }

    /// "Private words: 1 word", "… 14 words", or that they could not be read.
    nonisolated static func countText(_ count: Int?) -> String {
        guard let count else { return "Private words: not available" }
        return "Private words: \(count) \(count == 1 ? "word" : "words")"
    }

    private func openSecretsWindow() {
        if let showSecretsWindow { return showSecretsWindow() }
        guard let vault else { return }
        SecretsWindowController.show(vault: vault)
    }

    private func makeLockingGroup() -> ComposableSettings.GroupView {
        let group = ComposableSettings.GroupView(withTitle: "Locking")
        let inactive = ComposableSettings.CheckboxView(with: ComposableSettings.ViewModel<Bool>(
            title: "Lock when the app is in the background",
            setting: UserSettings.secretsLockWhenAppInactive))
        _ = inactive.toggle.accessibilityID(Self.lockInactiveIdentifier)
        group.addSettingSubview(inactive)

        let sleep = ComposableSettings.CheckboxView(with: ComposableSettings.ViewModel<Bool>(
            title: "Lock when the Mac sleeps or its screen locks",
            setting: UserSettings.secretsLockOnSleep))
        _ = sleep.toggle.accessibilityID(Self.lockSleepIdentifier)
        group.addSettingSubview(sleep)

        let idle = ComposableSettings.PopupMenuChoiceView(viewModel: ComposableSettings.ChoiceViewModel<Int>(
            title: "Lock after inactivity",
            setting: UserSettings.secretsLockAfterIdleMinutes,
            choices: UserSettings.secretsIdleMinuteChoices.map { minutes in
                .init(label: Self.idleLabel(minutes), value: minutes)
            }))
        _ = idle.accessibilityID(Self.lockIdleIdentifier)
        group.addSettingSubview(idle)
        return group
    }

    /// Pure, so callable off the main actor (the lock-policy tests are).
    nonisolated static func idleLabel(_ minutes: Int) -> String {
        switch minutes {
        case 0: "Never"
        case 1: "1 minute"
        default: "\(minutes) minutes"
        }
    }

    #if DEBUG
    /// Debug builds only: the switch onto a JSON file of testing words and
    /// the file's path (``PrivacyTestingWords``).
    private func makeTestingWordsGroup() -> ComposableSettings.GroupView {
        let group = ComposableSettings.GroupView(withTitle: "Testing Words")
        let enabled = ComposableSettings.CheckboxView(with: ComposableSettings.ViewModel<Bool>(
            title: "Use testing words", setting: UserSettings.privacyTestingWordsEnabled))
        _ = enabled.toggle.accessibilityID(Self.testingWordsIdentifier)
        group.addSettingSubview(enabled)

        let path = ComposableSettings.TextEditView(with: ComposableSettings.ViewModel<String>(
            title: "Testing words file", setting: UserSettings.privacyTestingWordsPath))
        path.textField.placeholderString = "~/privacy-testing-words.json"
        _ = path.textField.accessibilityID(Self.testingWordsPathIdentifier)
        group.addSettingSubview(path)
        return group
    }
    #endif
}
