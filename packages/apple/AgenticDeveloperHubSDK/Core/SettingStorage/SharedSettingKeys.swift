import Foundation

/// The settings every app in the suite shares, kept by adhd rather than in
/// each app's own defaults domain.
///
/// A key is shared when its name is one of `names` or starts with one of
/// `prefixes`. `all` is the suite's set: the theme, the terminal's look and
/// the AI provider registry. A secret AI field is never routed here, whatever
/// its name: `SettingsStore` sends a secure key to the secure provider (the
/// Keychain), so only the non-secret `aiplugin.config.<uuid>.*` fields reach
/// a `RoutedSettingsStorageProvider`.
public struct SharedSettingKeys: Sendable, Equatable {

    // MARK: - The key names, one spelling each

    /// The active theme's id (`UserSettings.activeThemeID`).
    public static let activeThemeID = "theme.active_theme_id"
    /// The user's own themes (`UserSettings.customThemes`).
    public static let customThemes = "theme.custom_themes"

    /// The terminal's PostScript font name.
    public static let terminalFontName = "terminal_font_name"
    /// The terminal's font size, in points.
    public static let terminalFontSize = "terminal_font_size"
    /// The terminal caret's shape.
    public static let terminalCursorShape = "terminal_cursor_shape"
    /// Whether the terminal caret blinks.
    public static let terminalCursorBlinks = "terminal_cursor_blinks"

    /// The AI provider registry: every configuration, in order.
    public static let aiProviderConfigurations = "aiplugin.configurations"
    /// The prefix of one AI configuration's own values
    /// (`aiplugin.config.<uuid>.field.<key>`, `aiplugin.config.<uuid>.model`).
    public static let aiProviderConfigPrefix = "aiplugin.config."

    /// The appearance mode, light, dark or auto (`UserSettings.appearanceMode`).
    /// Not in ``all``: adhd's shared settings never carried it. An application
    /// suite shares it (``applicationSuite``).
    public static let appearanceMode = "appearance_mode"

    // MARK: - An application suite's further shared settings
    //
    // Every setting a suite's Shared cards show (the Suite Settings Layout)
    // and nothing else. Spelled here, once, because the settings themselves
    // are declared in the frameworks above this one.

    /// The text size (`UserSettings.textSize`).
    public static let textSize = "text_size"
    /// Whether panes and tabs prefer rounded corners (`UserSettings.preferRoundedCorners`).
    public static let preferRoundedCorners = "prefer_rounded_corners"
    /// The ten spacing values (`PaneSpacing`): the frame's four insets, the
    /// two pane dividers and the pane content's four insets.
    public static let spacing: [String] = [
        "pane_spacing_top", "pane_spacing_leading", "pane_spacing_bottom", "pane_spacing_trailing",
        "pane_spacing_between_columns", "pane_spacing_between_rows",
        "pane_content_spacing_top", "pane_content_spacing_leading",
        "pane_content_spacing_bottom", "pane_content_spacing_trailing"
    ]
    /// The selected AI provider configuration (`UserSettings.selectedAIProviderConfigurationId`).
    public static let selectedAIProviderConfiguration = "aiplugin.selectedConfigurationId"
    /// The three secrets lock settings (`UserSettings.secretsLock…`).
    public static let secretsLock: [String] = [
        "secrets.lock.app_inactive", "secrets.lock.sleep", "secrets.lock.idle_minutes"
    ]
    /// The bindings of the key commands the toolkit registers in every app
    /// of a suite (`UserSettings.sharedKeyCommandBindings`); every other
    /// binding stays each app's own `keyCommandBindings`.
    public static let sharedKeyCommandBindings = "shared_key_command_bindings"
    /// The hub account's session, three secure items (`ApplicationSuiteHubSession`),
    /// named as `KeychainSessionStore(keyPrefix: "adh.api")` names them.
    public static let hubSession: [String] = ["adh.api.token", "adh.api.token.kind", "adh.api.refresh"]
    /// How the suite's daemon runs, `at-login` or `while-apps-run`
    /// (`ApplicationSuiteDaemonRunMode`).
    public static let daemonRunMode = "application_suite.daemon_run_mode"
    /// The daemon's login item registration as the host last read it
    /// (`ApplicationSuiteLoginItemStatus`), for the helpers, which cannot ask
    /// `SMAppService` about the host's login item.
    public static let daemonLoginItemStatus = "application_suite.daemon_login_item_status"

    /// The suite's shared set.
    public static let all = SharedSettingKeys(
        names: [
            activeThemeID, customThemes,
            terminalFontName, terminalFontSize, terminalCursorShape, terminalCursorBlinks,
            aiProviderConfigurations
        ],
        prefixes: [aiProviderConfigPrefix]
    )

    /// An application suite's shared set: ``all`` and every setting a
    /// suite's Shared cards show: the appearance mode, text size, rounded
    /// corners, the ten spacing values, the selected AI provider
    /// configuration, the three secrets lock settings, the shared key
    /// command bindings and the hub account's session. Every key in it is one
    /// value for the whole suite; every other key is each app's own
    /// (`ApplicationSuiteSettingScope`).
    public static let applicationSuite = SharedSettingKeys(
        names: all.names
            .union([appearanceMode, textSize, preferRoundedCorners, selectedAIProviderConfiguration,
                    sharedKeyCommandBindings, daemonRunMode, daemonLoginItemStatus])
            .union(spacing).union(secretsLock).union(hubSession),
        prefixes: all.prefixes
    )

    // MARK: - A set

    /// Exact key names.
    public let names: Set<String>
    /// Name prefixes: a key starting with one is in the set.
    public let prefixes: [String]

    public init(names: Set<String>, prefixes: [String] = []) {
        self.names = names
        self.prefixes = prefixes
    }

    /// Whether `key` is one of these settings.
    public func contains(_ key: String) -> Bool {
        names.contains(key) || prefixes.contains { key.hasPrefix($0) }
    }
}
