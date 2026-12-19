import Combine
import Foundation
import AgenticDeveloperHubSDKCore

/// Which user agent a Safari pane sends: Safari's exactly (the default), the
/// app's own (Safari's string with the app's token before `Version/`), or the
/// custom text.
public enum BrowserUserAgentChoice: String, Codable, Sendable, CaseIterable {
    case app
    case safari
    case custom
}

extension UserSettings {
    /// Which user agent a Safari pane sends, Safari's own by default, so a
    /// pane is sent the pages the installed Safari is. When no layer holds it,
    /// the global store's custom text decides: non-empty text reads as `.custom`
    /// (`BrowserUserAgent.choice(in:)`), so a custom string set before the
    /// picker existed keeps being sent; a pane's own pre-picker text is
    /// adopted as that pane's Custom choice instead.
    public static let browserUserAgentChoice = UserSetting<BrowserUserAgentChoice>(
        "browser.user_agent_choice", default: .safari
    )
}

/// The user agent a Safari pane sends, decided in one place for the engine
/// and the settings picker alike (`dry`).
///
/// The default is Safari's string exactly, so sites see the installed
/// Safari (Google's homepage serves its legacy page to WebKit's bare default,
/// which has no `Version/` token). The app's string is Safari's with
/// `<App>/<version>` before `Version/`, for naming the app to sites.
/// Safari's version is read from the installed Safari's Info.plist, never
/// spelled here, so the string follows Safari's updates.
public enum BrowserUserAgent {

    /// The part every Safari on macOS sends, frozen by WebKit: the platform
    /// is always `Intel Mac OS X 10_15_7` and the engine `605.1.15`.
    static let prefix = "Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/605.1.15 (KHTML, like Gecko)"
    static let suffix = "Safari/605.1.15"

    /// Where the installed Safari says its version, tried in order. Since
    /// macOS 13 Safari itself is in the App cryptex and `/Applications` holds
    /// a link to it; the cryptex path is read when the link cannot be, since
    /// without a version the `Version/` token, which sites sniff, is dropped.
    public static let safariInfoPlists = [
        URL(fileURLWithPath: "/Applications/Safari.app/Contents/Info.plist"),
        URL(fileURLWithPath: "/System/Cryptexes/App/System/Applications/Safari.app/Contents/Info.plist"),
    ]

    /// The first version `infoPlists` gives, or nil when none can be read.
    public static func safariVersion(infoPlists: [URL] = safariInfoPlists) -> String? {
        infoPlists.lazy.compactMap { safariVersion(infoPlist: $0) }.first
    }

    /// The `CFBundleShortVersionString` in `infoPlist`, or nil when the
    /// plist cannot be read.
    public static func safariVersion(infoPlist: URL) -> String? {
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
    /// text sends Safari's, as a fresh store does.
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
            isBlank(custom) ? string(token: nil, safariVersion: safariVersion) : custom
        }
    }

    /// The choice `store` holds. When no layer holds a choice, the global
    /// store's custom text decides: non-empty text set before the picker
    /// existed reads as `.custom`. A pane's own pre-picker text is not read
    /// here: it gets its own Custom choice once, when its store is made
    /// (`ComposableTabsViewRegistry.paneSettings`), so reverting that choice
    /// in the pane's sheet makes the pane follow the global choice again; its
    /// custom-text override is a pane setting of its own, sent while the
    /// choice in use is Custom, until that row is reverted too.
    @MainActor
    public static func choice(in store: SettingsStore) -> BrowserUserAgentChoice {
        // Read first, always: the settings window's scripting catalog lists
        // the settings a panel reads while it builds (`readObserver`).
        let stored = store.get(UserSettings.browserUserAgentChoice)
        _ = store.get(UserSettings.browserCustomUserAgent)
        if holds(store, UserSettings.browserUserAgentChoice) { return stored }
        return isBlank(globalStore(of: store).get(UserSettings.browserCustomUserAgent)) ? .safari : .custom
    }

    /// The changes an engine follows to keep the user agent it sends in step:
    /// `store`'s own, plus the global store's custom text, which decides the
    /// choice while no layer holds one (`choice(in:)`) even when a pane's own
    /// custom-text override hides it from `store.changes`.
    @MainActor
    public static func settingChanges(of store: SettingsStore) -> AnyPublisher<String, Never> {
        guard store is LayeredSettingsStore else { return store.changes }
        let customText = globalStore(of: store).changes.filter { $0 == UserSettings.browserCustomUserAgent.name }
        return Publishers.Merge(store.changes, customText).eraseToAnyPublisher()
    }

    /// The store at the bottom of a pane's layers: the global one.
    @MainActor
    static func globalStore(of store: SettingsStore) -> SettingsStore {
        var current = store
        while let layered = current as? LayeredSettingsStore { current = layered.fallback }
        return current
    }

    /// Whether a choice was ever stored in `store` or, for a pane's layered
    /// store, in any layer under it: a layered store's `contains` answers
    /// for its own overrides only, and the Settings window's choice lives in
    /// the global store beneath every pane.
    @MainActor
    static func holds<Value: Codable & Sendable>(_ store: SettingsStore, _ key: UserSetting<Value>) -> Bool {
        if let layered = store as? LayeredSettingsStore {
            return layered.hasOverride(key) || holds(layered.fallback, key)
        }
        return store.contains(key)
    }

    /// Done once per pane, when its store is made: a pane override of the
    /// custom text with no choice of its own, which only a pane saved before
    /// the picker can hold, becomes that pane's own Custom choice. A marker
    /// outside the `browser.` keys records that it ran, so a choice the person
    /// later reverts in the pane's sheet is never put back.
    @MainActor
    static func adoptPrePickerCustomText(in pane: LayeredSettingsStore) {
        guard !pane.hasOverride(UserSettings.browserUserAgentPickerAdopted) else { return }
        if pane.hasOverride(UserSettings.browserCustomUserAgent),
           !pane.hasOverride(UserSettings.browserUserAgentChoice),
           !isBlank(pane.get(UserSettings.browserCustomUserAgent)) {
            pane.set(BrowserUserAgentChoice.custom, for: UserSettings.browserUserAgentChoice)
        }
        pane.set(true, for: UserSettings.browserUserAgentPickerAdopted)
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
