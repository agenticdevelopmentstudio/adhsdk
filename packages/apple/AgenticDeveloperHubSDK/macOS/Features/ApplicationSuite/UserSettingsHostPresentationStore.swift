import AgenticDeveloperHubSDKCore
import Foundation

/// The host's Dock switch, menu bar switch and menu bar icon in its settings
/// store. The keys are outside the suite's shared key set, so in a suite
/// they are the host's own (`<area>/<Host>/Preferences.plist`).
@MainActor
public final class UserSettingsHostPresentationStore: ApplicationSuiteHostPresentationStore {

    /// The keys. An empty string stands for "nothing stored" in each, so a
    /// value written once is told apart from the default.
    public static let showsInDockKey = "application_suite.shows_in_dock"
    public static let showsInMenuBarKey = "application_suite.shows_in_menu_bar"
    public static let menuBarIconKey = "application_suite.menu_bar_icon"

    private let dock = UserSetting<String>(showsInDockKey, default: "")
    private let menuBar = UserSetting<String>(showsInMenuBarKey, default: "")
    private let icon = UserSetting<String>(menuBarIconKey, default: "")

    public init() {}

    public var showsInDock: Bool? {
        get { Self.bool(dock.value) }
        set { dock.value = Self.string(newValue) }
    }

    public var showsInMenuBar: Bool? {
        get { Self.bool(menuBar.value) }
        set { menuBar.value = Self.string(newValue) }
    }

    public var menuBarIconID: String? {
        get { icon.value.isEmpty ? nil : icon.value }
        set { icon.value = newValue ?? "" }
    }

    private static func bool(_ text: String) -> Bool? {
        switch text {
        case "on": true
        case "off": false
        default: nil
        }
    }

    private static func string(_ value: Bool?) -> String {
        value.map { $0 ? "on" : "off" } ?? ""
    }
}
