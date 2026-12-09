import AppKit

/// A File Browser window, as Cocoa Scripting sees it.
///
/// Holds the controller weakly, as `ScriptableProjectWindow` does. Setting
/// `root` replaces the window with the one on the new folder (a window is on
/// one folder), and this wrapper follows it for the rest of the set. The id
/// changes with the window, so a reference a script holds by id no longer
/// resolves afterwards.
@MainActor
@objc(ScriptableFileBrowserWindow)
public final class ScriptableFileBrowserWindow: NSObject {

    public weak var controller: ComposableTabsWindowController?

    public init(controller: ComposableTabsWindowController) {
        self.controller = controller
        super.init()
    }

    /// The window's row id, which stays the window's across a relaunch.
    @objc var uniqueID: String { controller?.project.id.uuidString ?? "" }

    @objc var name: String { controller?.project.displayName ?? "" }

    /// The folder the window browses.
    @objc var browserRoot: String { controller?.project.repo.path ?? "" }

    /// The path of what the tree has selected; empty when nothing is.
    @objc var browserSelection: String { browser?.selection.selectedNode?.url.path ?? "" }

    /// The filter field's text.
    @objc var browserFilter: String { browser?.filterText ?? "" }

    /// Whether Hide Excluded Content is on.
    @objc var hidesExcluded: Bool { browser?.exclusionState.hidesExcludedContent ?? true }

    /// The window's file browser: the first File Browser pane in its tabs.
    var browser: FileBrowserViewController? {
        controller.flatMap(Self.browser(in:))
    }

    static func browser(in controller: ComposableTabsWindowController) -> FileBrowserViewController? {
        controller.allPanes().lazy.compactMap { $0.contentViewController as? FileBrowserViewController }.first
    }

    public override nonisolated var objectSpecifier: NSScriptObjectSpecifier? {
        applicationElementSpecifier(key: FileBrowserWindowsFeature.scriptingKey) { self.uniqueID }
    }
}
