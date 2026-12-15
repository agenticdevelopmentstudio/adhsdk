import AppKit
import AgenticDeveloperHubSDKCore

/// Reusable Settings panel offering a theme picker and a text-size slider.
/// Reads/writes via `UserSettings.appearanceMode` and `UserSettings.textSize`;
/// system integration (applying `NSApp.appearance`, propagating text size)
/// is wired up by the host.
@MainActor
public final class AppearanceSettingsPanelViewController: ComposableSettings.SettingsPanelViewController {

    /// Whether the panel shows the Menu Bar group (the single-colour menu
    /// bar icon). Off in an app of a suite, whose host chooses its icon in
    /// General and whose helpers have no status item.
    public let showsMenuBarGroup: Bool

    public init(showsMenuBarGroup: Bool = true) {
        self.showsMenuBarGroup = showsMenuBarGroup
        super.init(with: ComposableSettings.SettingsPanelDescriptor(
            title: "Appearance",
            icon: NSImage(systemSymbolName: "paintbrush", accessibilityDescription: nil)
        ))
    }

    public required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    public override var helpContent: ComposableSettings.PanelHelp? {
        let topics: [ComposableSettings.PanelHelp.Topic] = [
            .init(
                title: "Light and Dark",
                body: "This is the system appearance the app asks macOS for — the one that "
                    + "decides how standard controls, menus and sheets are drawn. Auto "
                    + "follows whatever the Mac is currently doing, including the automatic "
                    + "switch at sunset."
            ),
            .init(
                title: "Appearance vs. Theme",
                body: "This is not the color theme. The theme (in Theme settings) sets the "
                    + "app's own colors and fonts; this setting decides which side of "
                    + "light/dark the *system* chrome around them is drawn on. A dark theme "
                    + "under a light appearance is legal and occasionally what you want."
            ),
            .init(
                title: "Rounded Corners",
                body: "Panes and the tab cards beside them are drawn square by default. "
                    + "Prefer rounded corners rounds them instead; settings cards are "
                    + "always rounded."
            ),
            .init(
                title: "Text Size",
                body: "A single scale applied across the app's text. It multiplies the "
                    + "theme's own type sizes rather than replacing them, so a theme with "
                    + "deliberately large headings keeps that relationship at every step."
            )
        ]
        let menuBar: [ComposableSettings.PanelHelp.Topic] = [
            .init(
                title: "Menu Bar Icon",
                body: "The app's icon in the menu bar is drawn in its own colours. Single "
                    + "colour draws it as a template instead: one shape the system tints to "
                    + "match the bar and every other status icon beside it."
            )
        ]
        return ComposableSettings.PanelHelp(topics: topics + (showsMenuBarGroup ? menuBar : []))
    }

    public override func viewDidLoad() {
        super.viewDidLoad()
        self.settingsView.addGroup(createAppearanceGroup())
        if showsMenuBarGroup {
            self.settingsView.addGroup(createMenuBarGroup())
        }
        self.settingsView.addGroup(createTextSizeGroup())
    }

    func createAppearanceGroup() -> ComposableSettings.GroupView {
        let group = ComposableSettings.GroupView(withTitle: "Appearance")

        let viewModel = ComposableSettings.ChoiceViewModel<AppearanceMode>(
            title: "Theme",
            setting: UserSettings.appearanceMode,
            choices: AppearanceMode.allCases.map {
                .init(label: $0.label, value: $0)
            }
        )
        group.addSettingSubview(ComposableSettings.PopupMenuChoiceView(viewModel: viewModel))

        let corners = ComposableSettings.ViewModel<Bool>(
            title: "Prefer rounded corners",
            setting: UserSettings.preferRoundedCorners,
            explanation: "Draw panes and tabs with rounded corners instead of square ones."
        )
        group.addSettingSubview(ComposableSettings.CheckboxView(with: corners))

        return group
    }

    func createMenuBarGroup() -> ComposableSettings.GroupView {
        let group = ComposableSettings.GroupView(withTitle: "Menu Bar")

        let viewModel = ComposableSettings.ViewModel<Bool>(
            title: "Single-colour menu bar icon",
            setting: UserSettings.singleColourMenuBarIcon,
            explanation: "Draw the icon as one shape the system tints to match the bar, "
                + "instead of in the app's own colours."
        )
        group.addSettingSubview(ComposableSettings.CheckboxView(with: viewModel))

        return group
    }

    func createTextSizeGroup() -> ComposableSettings.GroupView {
        let group = ComposableSettings.GroupView(withTitle: "Text Size")

        let viewModel = ComposableSettings.ChoiceViewModel<TextSize>(
            title: "Size",
            setting: UserSettings.textSize,
            choices: TextSize.allCases.map { .init(label: $0.label, value: $0) }
        )
        group.addSettingSubview(ComposableSettings.ChoiceSliderView(viewModel: viewModel))

        return group
    }
}

public enum AppearanceMode: String, CaseIterable, Sendable, Codable {
    case auto
    case light
    case dark

    public var label: String {
        switch self {
        case .auto:  return "Auto"
        case .light: return "Light"
        case .dark:  return "Dark"
        }
    }

    /// `nil` means "follow the system" — assign to `NSApp.appearance` to clear
    /// any prior override.
    public var nsAppearance: NSAppearance? {
        switch self {
        case .auto:  return nil
        case .light: return NSAppearance(named: .aqua)
        case .dark:  return NSAppearance(named: .darkAqua)
        }
    }
}

/// Discrete text-size scale exposed by the Appearance settings panel.
///
/// Apps decide how to map this to actual font sizes (point sizes, dynamic
/// type categories, multipliers) — this type just tracks the user's choice.
public enum TextSize: String, CaseIterable, Sendable, Codable, Equatable {
    case xSmall, small, medium, large, xLarge, xxLarge, xxxLarge

    public var label: String {
        switch self {
        case .xSmall:   return "Extra Small"
        case .small:    return "Small"
        case .medium:   return "Medium"
        case .large:    return "Large"
        case .xLarge:   return "Extra Large"
        case .xxLarge:  return "XX Large"
        case .xxxLarge: return "XXX Large"
        }
    }

    /// The multiplier this choice puts on every theme's type, through
    /// `ThemeManager.textScale`: `medium` leaves each theme as designed, and
    /// `xxxLarge` is the largest text size a layout has to hold.
    public var scale: Double {
        switch self {
        case .xSmall:   return 0.85
        case .small:    return 0.92
        case .medium:   return 1
        case .large:    return 1.12
        case .xLarge:   return 1.25
        case .xxLarge:  return 1.4
        case .xxxLarge: return 1.6
        }
    }

    /// The launch argument (`-ADHTextSize xxxLarge`) that sets the text size
    /// for one launch, read from the argument domain only and never saved,
    /// so a driven check can photograph an app at a size without a script
    /// (an app whose Automation grant is missing) and without writing any
    /// settings. The same shape as `AccessibilityDisplay`'s arguments.
    public static let argumentKey = "ADHTextSize"

    /// The size in effect: the launch argument's, when it names a size,
    /// otherwise `saved`.
    public static func effective(
        saved: TextSize,
        arguments: [String: Any] = UserDefaults.standard.volatileDomain(forName: UserDefaults.argumentDomain)
    ) -> TextSize {
        guard let raw = arguments[argumentKey] as? String, let size = TextSize(rawValue: raw) else {
            return saved
        }
        return size
    }
}

extension UserSettings {

    /// Whether the dock icon is visible.
    static public var showDockIcon = UserSetting<Bool>("show_dock_icon", default: false)

    /// Appearance mode: "light" / "dark" / "auto".
    static public var appearanceMode = UserSetting<AppearanceMode>(SharedSettingKeys.appearanceMode, default: .auto)

    /// Discrete text-size scale (xSmall…xxxLarge).
    static public var textSize = UserSetting<TextSize>("text_size", default: .medium)

    /// Whether the status item shows the app's icon as a one-colour template
    /// the system tints, rather than in the app's own colours. The host owns
    /// the two images and swaps them; this panel owns the switch.
    static public var singleColourMenuBarIcon = UserSetting<Bool>(
        "single_colour_menu_bar_icon", default: false
    )
}
