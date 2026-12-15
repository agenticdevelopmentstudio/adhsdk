import Foundation
import AgenticDeveloperHubSDKCore

/// Which user agent a Safari pane sends: the app's own (Safari's string with
/// the app's token before `Version/`), Safari's exactly, or the custom text.
public enum BrowserUserAgentChoice: String, Codable, Sendable, CaseIterable {
    case app
    case safari
    case custom
}

extension UserSettings {
    /// Which user agent a Safari pane sends. A store that has never held it
    /// and whose custom text is not empty reads as `.custom`
    /// (`BrowserUserAgent.choice(in:)`), so a custom string set before the
    /// picker existed keeps being sent.
    public static let browserUserAgentChoice = UserSetting<BrowserUserAgentChoice>(
        "browser.user_agent_choice", default: .app
    )
}

/// The user agent a Safari pane sends, decided in one place for the engine
/// and the settings picker alike (`dry`).
///
/// The app's string is Safari's with `<App>/<version>` before `Version/`:
/// sites that sniff for Safari (Google's homepage serves its legacy page to
/// WebKit's bare default, which has no `Version/` token) see Safari, and the
/// app is still named. Safari's version is read from the installed Safari's
/// Info.plist, never spelled here, so the string follows Safari's updates.
public enum BrowserUserAgent {

    /// The part every Safari on macOS sends, frozen by WebKit: the platform
    /// is always `Intel Mac OS X 10_15_7` and the engine `605.1.15`.
    static let prefix = "Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/605.1.15 (KHTML, like Gecko)"
    static let suffix = "Safari/605.1.15"

    /// Where the installed Safari says its version.
    public static let safariInfoPlist = URL(fileURLWithPath: "/Applications/Safari.app/Contents/Info.plist")

    /// The installed Safari's `CFBundleShortVersionString`, or nil when the
    /// plist cannot be read.
    public static func safariVersion(infoPlist: URL = safariInfoPlist) -> String? {
        guard let data = try? Data(contentsOf: infoPlist),
              let plist = try? PropertyListSerialization.propertyList(from: data, format: nil) as? [String: Any],
              let version = plist["CFBundleShortVersionString"] as? String,
              !version.isEmpty
        else { return nil }
        return version
    }

    /// Read once per process: Safari's version does not change under a
    /// running app often enough to read a file on every page load.
    @MainActor private static let installedSafariVersion: String? = safariVersion()

    /// The running app's name and version, the token the app's string adds.
    public static func appToken(bundle: Bundle = .main) -> String {
        let info = bundle.infoDictionary ?? [:]
        let name = (info["CFBundleName"] as? String).flatMap { $0.isEmpty ? nil : $0 } ?? "ADWeb"
        let version = (info["CFBundleShortVersionString"] as? String) ?? "0"
        return "\(name)/\(version)"
    }

    /// Safari's string, with `token` before `Version/` when given. Without a
    /// Safari version the `Version/` token is left out rather than invented.
    public static func string(token: String?, safariVersion: String?) -> String {
        var parts = [prefix]
        if let token { parts.append(token) }
        if let safariVersion { parts.append("Version/\(safariVersion)") }
        parts.append(suffix)
        return parts.joined(separator: " ")
    }

    /// The string a choice sends. Custom with empty (or whitespace-only)
    /// text sends the app's.
    public static func string(
        for choice: BrowserUserAgentChoice,
        custom: String,
        appToken: String,
        safariVersion: String?
    ) -> String {
        switch choice {
        case .app: string(token: appToken, safariVersion: safariVersion)
        case .safari: string(token: nil, safariVersion: safariVersion)
        case .custom:
            isBlank(custom) ? string(token: appToken, safariVersion: safariVersion) : custom
        }
    }

    /// The choice `store` holds. One that has never held a choice but has
    /// custom text reads as `.custom`. For a pane's layered store the nearest
    /// layer that sets either key decides: a pane that kept a custom string
    /// from before the picker, with no choice of its own, goes on sending it
    /// even after the Settings window stores a choice beneath it.
    @MainActor
    public static func choice(in store: SettingsStore) -> BrowserUserAgentChoice {
        // Read first, always: the settings window's scripting catalog lists
        // the settings a panel reads while it builds (`readObserver`).
        let stored = store.get(UserSettings.browserUserAgentChoice)
        if decidingLayer(store) == .choice { return stored }
        return isBlank(store.get(UserSettings.browserCustomUserAgent)) ? .app : .custom
    }

    /// What the nearest layer that sets a user agent key sets.
    enum DecidingLayer: Equatable {
        /// A choice was stored.
        case choice
        /// Only custom text, from before the picker.
        case customText
        /// Neither key anywhere.
        case none
    }

    /// Walks a pane's layered store from the pane down to the global store
    /// (a layered store's `contains` answers for its own overrides only):
    /// the first layer that overrides the choice or the custom text decides.
    @MainActor
    static func decidingLayer(_ store: SettingsStore) -> DecidingLayer {
        if let layered = store as? LayeredSettingsStore {
            if layered.hasOverride(UserSettings.browserUserAgentChoice) { return .choice }
            if layered.hasOverride(UserSettings.browserCustomUserAgent) { return .customText }
            return decidingLayer(layered.fallback)
        }
        return store.contains(UserSettings.browserUserAgentChoice) ? .choice : .none
    }

    /// The string `store`'s settings send, in this app, with this Safari.
    @MainActor
    public static func current(in store: SettingsStore, bundle: Bundle = .main) -> String {
        string(
            for: choice(in: store),
            custom: store.get(UserSettings.browserCustomUserAgent),
            appToken: appToken(bundle: bundle),
            safariVersion: installedSafariVersion
        )
    }

    /// The custom text when it is what `store` sends, else nil: for an
    /// engine that is not WebKit and keeps its own string otherwise.
    @MainActor
    public static func customOverride(in store: SettingsStore) -> String? {
        let custom = store.get(UserSettings.browserCustomUserAgent)
        return choice(in: store) == .custom && !isBlank(custom) ? custom : nil
    }

    /// Custom text of only whitespace is no user agent at all: it counts as
    /// empty, and anything else is sent exactly as typed.
    static func isBlank(_ text: String) -> Bool {
        text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }
}
