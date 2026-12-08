import AppKit

// The commands of `ProjectWindowsScripting.sdef-fragment` that are not a
// Standard Suite verb on an element: moving a pane in its split tree,
// restoring one, reopening a closed tab, and choosing the shelf's panel.
// Each answers through the feature the app registered; none activates the app.

private extension NSScriptCommand {

    func fail(_ number: Int, _ message: String) {
        self.scriptErrorNumber = number
        self.scriptErrorString = message
    }

    /// The pane the direct parameter names, or nil having reported why.
    @MainActor
    func scriptedPane() -> ScriptablePane? {
        let identifier = (self.directParameter as? ScriptablePane)?.uniqueID ?? self.directParameter as? String
        guard let identifier, let pane = ProjectWindowManager.shared.scriptablePane(uniqueID: identifier) else {
            fail(Int(errAENoSuchObject), "No pane with id \"\((self.directParameter as? String) ?? "")\".")
            return nil
        }
        return pane
    }

    /// The window the `in` argument names (the front one when none), or nil
    /// having reported why.
    @MainActor
    func scriptedWindow() -> ComposableTabsWindowController? {
        let reference = self.evaluatedArguments?["Window"]
        let window: ComposableTabsWindowController?
        if let feature = ProjectWindowsScripting.current {
            window = feature.window(for: reference)
        } else if reference == nil {
            window = ProjectWindowManager.shared.frontWindowController
        } else {
            window = (reference as? ScriptableProjectWindow)?.controller
        }
        guard let window else {
            fail(Int(errAENoSuchObject), reference == nil ? "No project window is open." : "No such project window.")
            return nil
        }
        return window
    }
}

/// `move pane "<id>" to left|right|above|below`: one step in the tab's split
/// tree, the layout's own move. Answers whether the pane moved.
@objc(MovePaneCommand)
public final class MovePaneCommand: MainActorScriptCommandBase {

    public override func performMain() -> Any? {
        guard let pane = scriptedPane() else { return false }
        let name = self.evaluatedArguments?["Direction"] as? String ?? ""
        guard let direction = ScriptablePane.direction(named: name) else {
            fail(errOSACantAssign, "The direction is “left”, “right”, “above” or “below”.")
            return false
        }
        guard pane.movePane(direction) else {
            fail(errOSACantAssign, "The pane cannot move \(name) from where it is.")
            return false
        }
        return true
    }
}

/// `restore pane "<id>"`: puts a minimized or zoomed pane back in its place.
/// Answers whether the pane is now neither.
@objc(RestorePaneCommand)
public final class RestorePaneCommand: MainActorScriptCommandBase {

    public override func performMain() -> Any? {
        guard let pane = scriptedPane() else { return false }
        if pane.paneZoomed {
            pane.zoomPane()
        } else if pane.paneMinimized != "no" {
            pane.restorePane()
        }
        return pane.paneMinimized == "no" && !pane.paneZoomed
    }
}

/// `reopen closed tab [in <project window>]`: brings back the tab the window
/// closed last. Answers the reopened tab, or fails when nothing was closed.
@objc(ReopenClosedTabCommand)
public final class ReopenClosedTabCommand: MainActorScriptCommandBase {

    public override func performMain() -> Any? {
        guard let window = scriptedWindow() else { return nil }
        guard let id = window.reopenClosedTab() else {
            fail(errOSACantAssign, "This window has no closed tab to reopen.")
            return nil
        }
        // The object, never its specifier: the sdef's result type is
        // `project tab`, and Cocoa packs a result of a class type by asking
        // the object for its specifier — handed a specifier instead, it has
        // nothing to ask and the script gets -1708 after the tab came back.
        guard let tab = ProjectWindowManager.shared.scriptableProjectTab(uniqueID: id.uuidString) else {
            fail(Int(errAENoSuchObject), "The tab was reopened but cannot be found.")
            return nil
        }
        return tab
    }
}

/// `toggle shelf panel "browser"|"active projects" [in <project window>]`:
/// shows that panel in the shelf, or puts the shelf away when it already
/// shows it, as the toolbar's buttons do. Answers the panel now shown
/// (`"none"` when the shelf is away).
@objc(ToggleShelfPanelCommand)
public final class ToggleShelfPanelCommand: MainActorScriptCommandBase {

    public override func performMain() -> Any? {
        guard let window = scriptedWindow() else { return nil }
        let name = self.directParameter as? String ?? ""
        guard let named = ScriptableProjectWindow.shelfPanel(named: name), let panel = named else {
            fail(errOSACantAssign, "The shelf panel is “browser” or “active projects”.")
            return nil
        }
        guard window.hasShelf else {
            fail(errAEEventNotHandled, "This project window has no shelf.")
            return nil
        }
        window.showShelfPanel(window.shownShelfPanel == panel ? nil : panel)
        return ScriptableProjectWindow.scriptName(of: window.shownShelfPanel)
    }
}
