import AppKit

/// The Window Discovery window's feature: the owner of its scripting terms.
///
/// The Kitchen's dictionary has carried `window discovery visible`,
/// `show window discovery` and `hide window discovery` since before the
/// dictionary was composed from feature fragments, with no code behind them.
/// This feature owns those terms (`Scripting/WindowDiscoveryFeature.sdef-fragment`)
/// so an app that composes it keeps them, and answers the property: nothing
/// opens the window yet, so it is never visible and setting it does nothing.
/// Showing and hiding the window for real is applescript-read-write phase 5's.
@MainActor
public final class WindowDiscoveryFeature: AppFeature {

    /// The application property the fragment's `window discovery visible` names.
    public static let visibleScriptingKey = "scriptingWindowDiscoveryVisible"

    public override init() {
        super.init()
        self.scriptingKeys.insert(Self.visibleScriptingKey)
    }

    public override func value(forScriptingKey key: String) -> Any? {
        switch key {
        case Self.visibleScriptingKey: return false
        default: return nil
        }
    }

    public override func setValue(_ value: Any?, forScriptingKey key: String) {
        // No window to show or hide until phase 5 wires one.
    }
}
