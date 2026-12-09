import AppKit

/// A web browser window (`WebBrowserWindowController`), as Cocoa Scripting
/// sees it: `browser window` in the dictionary.
///
/// Holds the controller weakly, as `ScriptableFileBrowserWindow` does, so a
/// script holding a window does not keep it open. Its id is the window's own
/// `windowID`, unique to the window and never reused.
@MainActor
@objc(ScriptableBrowserWindow)
public final class ScriptableBrowserWindow: NSObject {

    public private(set) weak var controller: WebBrowserWindowController?
    private let id: String

    public init(controller: WebBrowserWindowController) {
        self.controller = controller
        self.id = controller.browserWindowID
        super.init()
    }

    @objc var uniqueID: String { id }

    /// The window's title: its front page's.
    @objc var name: String { controller?.browserWindowTitle ?? "" }

    /// Whether the window browses privately (File ▸ New Private Web
    /// Browser): chosen when it is made, never changed.
    @objc var windowPrivate: Bool { controller?.pane.isPrivateBrowsing ?? false }

    /// The window's tabs, in bar order.
    @objc var browserTabs: [ScriptableBrowserTab] {
        guard let controller else { return [] }
        return ScriptableBrowserTab.tabs(of: controller)
    }

    /// The history this window answers: the shared history for a window that
    /// records, nothing at all for a private one, which never records a
    /// visit and is never answered one.
    @objc var historyItems: [ScriptableHistoryItem] {
        guard let controller, !controller.pane.isPrivateBrowsing else { return [] }
        return BrowserScripting.historyItems()
    }

    public override nonisolated var objectSpecifier: NSScriptObjectSpecifier? {
        applicationElementSpecifier(key: BrowserScripting.Key.windows) { self.uniqueID }
    }
}

/// One tab of a web browser window: `browser tab` in the dictionary.
///
/// A value made fresh on every read, as `ScriptableProjectTab` is: it carries
/// the tab's stored id and its window, and asks the pane for everything else,
/// so a tab a script holds follows its page and survives other tabs opening
/// and closing. Its id is the tab's (the strip's `tab-bar.select.<id>`),
/// unique across every window.
@MainActor
@objc(ScriptableBrowserTab)
public final class ScriptableBrowserTab: NSObject {

    public let tabID: UUID
    public private(set) weak var window: WebBrowserWindowController?

    public init(tabID: UUID, window: WebBrowserWindowController) {
        self.tabID = tabID
        self.window = window
        super.init()
    }

    /// Every tab of `window`, in bar order.
    static func tabs(of window: WebBrowserWindowController) -> [ScriptableBrowserTab] {
        window.pane.tabIDs.map { ScriptableBrowserTab(tabID: $0, window: window) }
    }

    var pane: WebBrowserPaneViewController? { window?.pane }

    /// Whether the tab is still open in its window.
    var isOpen: Bool { pane?.tabIDs.contains(tabID) ?? false }

    @objc var uniqueID: String { tabID.uuidString }

    /// The tab's name in the bar (concealed as the bar conceals it).
    @objc var tabTitle: String { pane?.title(ofTab: tabID) ?? "" }

    /// The page the tab shows, or is about to; empty for a blank tab.
    @objc var tabURL: String {
        guard let url = pane?.url(ofTab: tabID), url != WebBrowserPaneViewController.blankPage else { return "" }
        return url.absoluteString
    }

    /// Whether its page is still loading.
    @objc var tabLoading: Bool { pane?.engine(forTab: tabID)?.isLoading ?? false }

    /// Whether it is its window's front tab.
    @objc var tabSelected: Bool { pane?.activeTabID == tabID }

    /// Whether its window browses privately: its pages are never filed in
    /// the history.
    @objc var tabPrivate: Bool { pane?.isPrivateBrowsing ?? false }

    public override nonisolated var objectSpecifier: NSScriptObjectSpecifier? {
        applicationElementSpecifier(key: BrowserScripting.Key.tabs) { self.uniqueID }
    }
}
