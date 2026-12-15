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
/// is private. Every selector is checked at run time (`responds(to:)`), never
/// assumed: when WebKit stops answering one, `canPerform` is false, the menu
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

    /// Whether `action` can be sent for `webView`: its inspector object
    /// exists and answers the action's selector.
    public func canPerform(_ action: Action, on webView: NSObject) -> Bool {
        inspector(of: webView)?.responds(to: NSSelectorFromString(action.rawValue)) == true
    }

    /// Sends `action` to `webView`'s inspector. Returns false, sending
    /// nothing, when `canPerform` is false.
    @discardableResult
    public func perform(_ action: Action, on webView: NSObject) -> Bool {
        let selector = NSSelectorFromString(action.rawValue)
        guard let inspector = inspector(of: webView), inspector.responds(to: selector) else { return false }
        _ = inspector.perform(selector)
        return true
    }
}
