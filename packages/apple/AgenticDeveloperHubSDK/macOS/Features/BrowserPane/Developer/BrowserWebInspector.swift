//
//  BrowserWebInspector.swift
//  AgenticDeveloperHubSDK
//

import Foundation

/// Opens WebKit's Web Inspector for a web view from a menu item.
///
/// Public API first: `WKWebView.isInspectable` (Developer Mode) makes a page
/// inspectable, and from then on the public routes to the inspector are
/// Inspect Element in the page's context menu and Safari's own Develop menu.
/// Neither can be started from a menu item of the app's, so this goes through
/// WebKit's inspector object, `-[WKWebView _inspector]` (`_WKInspector`), which
/// is private, and turns on the web view's developer extras
/// (`-[WKPreferences _setDeveloperExtrasEnabled:]`), also private, without
/// which the inspector does not connect. Every selector is checked at run
/// time (`responds(to:)`), never assumed: when WebKit stops answering one, `canPerform` is false, the menu
/// item that needs it is disabled, and nothing is sent (`fail-fast` without a
/// crash). `docs/designs/adweb-developer-mode.md` in ADKitchen records the
/// choice.
public struct BrowserWebInspector: Sendable {

    /// What a menu item asks the inspector to do: the `_WKInspector`
    /// selector it sends.
    public enum Action: String, Sendable, CaseIterable {
        /// Connect Web Inspector: show the inspector for the page.
        case show
        /// Show JavaScript Console: show the inspector at its console.
        case showConsole
    }

    /// The `WKWebView` selector that answers the inspector object.
    public static let defaultInspectorSelector = "_inspector"

    /// Debug builds only: a selector name used in place of `_inspector`, so a
    /// check can see the items disabled when WebKit does not answer
    /// (`ADH_DEVELOPER_INSPECTOR_SELECTOR=_noSuchInspector`). Everything after
    /// the name is the shipping path.
    public static let selectorEnvironmentKey = "ADH_DEVELOPER_INSPECTOR_SELECTOR"

    /// The selector this value asks the web view for its inspector with.
    public let inspectorSelector: String

    public init(inspectorSelector: String = BrowserWebInspector.configuredInspectorSelector()) {
        self.inspectorSelector = inspectorSelector
    }

    /// `_inspector`, or in a Debug build the environment's override.
    public static func configuredInspectorSelector(
        environment: [String: String] = ProcessInfo.processInfo.environment
    ) -> String {
        #if DEBUG
        if let name = environment[selectorEnvironmentKey], !name.isEmpty { return name }
        #endif
        return defaultInspectorSelector
    }

    /// The web view's inspector object, or nil when the web view does not
    /// answer the selector or answers nothing.
    public func inspector(of webView: NSObject) -> NSObject? {
        let selector = NSSelectorFromString(inspectorSelector)
        guard webView.responds(to: selector),
              let answer = webView.perform(selector)?.takeUnretainedValue() as? NSObject
        else { return nil }
        return answer
    }

    /// The `WKPreferences` setter of WebKit's developer extras, the switch
    /// the inspector checks before it connects: `isInspectable` alone does
    /// not turn it on, and with it off `show` does nothing.
    public static let developerExtrasSetter = "_setDeveloperExtrasEnabled:"

    /// The preferences object whose developer extras the inspector needs:
    /// a web view's `configuration.preferences`, read by key so any object
    /// can stand in for a web view.
    static func preferences(of webView: NSObject) -> NSObject? {
        guard webView.responds(to: NSSelectorFromString("configuration")),
              let configuration = webView.value(forKey: "configuration") as? NSObject,
              configuration.responds(to: NSSelectorFromString("preferences"))
        else { return nil }
        return configuration.value(forKey: "preferences") as? NSObject
    }

    /// Whether `action` can be sent for `webView`: its inspector object
    /// exists and answers the action's selector, and its preferences answer
    /// the developer extras setter.
    public func canPerform(_ action: Action, on webView: NSObject) -> Bool {
        guard let preferences = Self.preferences(of: webView),
              preferences.responds(to: NSSelectorFromString(Self.developerExtrasSetter))
        else { return false }
        return inspector(of: webView)?.responds(to: NSSelectorFromString(action.rawValue)) == true
    }

    /// Turns `webView`'s developer extras off again, when its preferences
    /// answer the setter: Developer Mode going off undoes what `perform`
    /// turned on, so the inspector and Inspect Element go with it. Returns
    /// whether the setter was sent.
    @discardableResult
    public static func turnOffDeveloperExtras(of webView: NSObject) -> Bool {
        guard let preferences = preferences(of: webView),
              preferences.responds(to: NSSelectorFromString(developerExtrasSetter))
        else { return false }
        preferences.setValue(false, forKey: "developerExtrasEnabled")
        return true
    }

    /// Turns on `webView`'s developer extras and sends `action` to its
    /// inspector. Returns false, changing and sending nothing, when
    /// `canPerform` is false.
    @discardableResult
    public func perform(_ action: Action, on webView: NSObject) -> Bool {
        guard canPerform(action, on: webView),
              let preferences = Self.preferences(of: webView),
              let inspector = inspector(of: webView)
        else { return false }
        // Key-value coding finds `_setDeveloperExtrasEnabled:`, answered above.
        preferences.setValue(true, forKey: "developerExtrasEnabled")
        _ = inspector.perform(NSSelectorFromString(action.rawValue))
        return true
    }
}
