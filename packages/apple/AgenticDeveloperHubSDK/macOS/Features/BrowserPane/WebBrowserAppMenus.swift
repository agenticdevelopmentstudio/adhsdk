//
//  WebBrowserAppMenus.swift
//  AgenticDeveloperHubSDK
//

import AppKit
import AgenticDeveloperHubSDKCore
import AgenticDeveloperHubSDKUI

/// A web browser's own main-menu items. `file` is its whole File menu, with
/// the keys every browser has:
/// New Tab ⌘T, New Window ⌘N, New Private Window ⇧⌘N, Reopen Closed Tab ⇧⌘T,
/// Open File… ⌘O, Open Location… ⌘L, then Close Window ⇧⌘W, Close Tab ⌘W and
/// Save Page As… ⌘S. `view` is Refresh Page ⌘R and Always Show Privacy Bar,
/// for the top of View.
///
/// For an app that is a browser (ADWeb): it takes the File menu over, so
/// ⌘W closes a tab and ⇧⌘W the window (`StandardMainMenu.Configuration.file`).
/// It is the host's to choose, never part of `WebBrowserWindowsFeature`,
/// because an app with other windows (the Kitchen) keeps ⌘T and ⌘N for its
/// own (`separation-of-concerns`).
///
/// The tab commands act on the key window's browser pane (`keyPane`,
/// injected for tests, `dependency-injection`); with none in front, New Tab,
/// Open File, Open Location and Reopen Closed Tab open a new browser window
/// instead, and Close Tab closes the key window, so ⌘W still closes Settings.
/// Hold the menu for as long as its items are installed: they target it
/// weakly.
@MainActor
public final class WebBrowserAppMenus: NSObject, NSMenuItemValidation {

    /// The items' accessibility identifiers, under `menu.file.`.
    public enum ItemID {
        public static let newTab = "new-tab"
        public static let newWindow = "new-window"
        public static let newPrivateWindow = "new-private-window"
        public static let reopenClosedTab = "reopen-closed-tab"
        public static let openFile = "open-file"
        public static let openLocation = "open-location"
        public static let closeWindow = "close"
        public static let closeTab = "close-tab"
        public static let savePageAs = "save-page-as"
        public static let refreshPage = "refresh-page"
        public static let alwaysShowPrivacyBar = "always-show-privacy-bar"
        /// Window ▸ Downloads, `menu.window.downloads`.
        public static let downloads = "downloads"
    }

    private let keyPane: () -> WebBrowserPaneViewController?
    private let globalSettings: SettingsStore

    /// - Parameters:
    ///   - keyPane: The pane the tab and page commands act on, asked each
    ///     time an item is validated or chosen.
    ///   - globalSettings: Where Always Show Privacy Bar is kept: the global
    ///     value every pane without its own follows.
    public init(
        keyPane: @escaping () -> WebBrowserPaneViewController? = { WebBrowserPaneViewController.keyPane() },
        globalSettings: SettingsStore = UserSettings.shared
    ) {
        self.keyPane = keyPane
        self.globalSettings = globalSettings
        super.init()
    }

    /// The browser's View items, in order, for the top of View.
    public var view: [MainMenuCommand] {
        [
            MainMenuCommand("Refresh Page", action: #selector(refreshPage(_:)), target: self,
                            key: "r", identifier: ItemID.refreshPage),
            MainMenuCommand("Always Show Privacy Bar", action: #selector(toggleAlwaysShowPrivacyBar(_:)),
                            target: self, identifier: ItemID.alwaysShowPrivacyBar)
        ]
    }

    /// The browser's Window items, for `StandardMainMenu.Configuration.windowCommands`:
    /// Downloads, which opens the one Downloads window
    /// (`BrowserDownloadsWindowController`), when the host gave it a download
    /// history; none otherwise.
    public var window: [MainMenuCommand] {
        guard BrowserDownloadsWindowController.canShow else { return [] }
        return [
            MainMenuCommand("Downloads", action: #selector(showDownloads(_:)), target: self,
                            key: "l", modifiers: [.command, .option], identifier: ItemID.downloads)
        ]
    }

    /// The File menu, in order, for `StandardMainMenu.Configuration.file`.
    public var file: [MainMenuCommand] {
        [
            MainMenuCommand("New Tab", action: #selector(newTab(_:)), target: self,
                            key: "t", identifier: ItemID.newTab),
            MainMenuCommand("New Window", action: #selector(newWindow(_:)), target: self,
                            key: "n", identifier: ItemID.newWindow),
            MainMenuCommand("New Private Window", action: #selector(newPrivateWindow(_:)), target: self,
                            key: "n", modifiers: [.command, .shift], identifier: ItemID.newPrivateWindow),
            MainMenuCommand("Reopen Closed Tab", action: #selector(reopenClosedTab(_:)), target: self,
                            key: "t", modifiers: [.command, .shift], identifier: ItemID.reopenClosedTab),
            MainMenuCommand("Open File…", action: #selector(openFile(_:)), target: self,
                            key: "o", identifier: ItemID.openFile),
            MainMenuCommand("Open Location…", action: #selector(openLocation(_:)), target: self,
                            key: "l", identifier: ItemID.openLocation),
            .separator,
            // Through the responder chain, as the standard Close Window is,
            // so it closes whichever window is key, browser or not.
            MainMenuCommand("Close Window", action: #selector(NSWindow.performClose(_:)),
                            key: "w", modifiers: [.command, .shift], identifier: ItemID.closeWindow),
            MainMenuCommand("Close Tab", action: #selector(closeTab(_:)), target: self,
                            key: "w", identifier: ItemID.closeTab),
            MainMenuCommand("Save Page As…", action: #selector(savePageAs(_:)), target: self,
                            key: "s", identifier: ItemID.savePageAs)
        ]
    }

    // MARK: - Actions

    @objc func newTab(_ sender: Any?) {
        if let pane = keyPane() {
            pane.newTab(sender)
        } else {
            openWindow()?.pane.focusAddressField()
        }
    }

    @objc func showDownloads(_ sender: Any?) {
        BrowserDownloadsWindowController.show()
    }

    @objc func newWindow(_ sender: Any?) {
        openWindow()
    }

    @objc func newPrivateWindow(_ sender: Any?) {
        WebBrowserWindowController.openNew(purpose: .privateBrowsing)
    }

    @objc func reopenClosedTab(_ sender: Any?) {
        guard let url = WebBrowserPaneViewController.takeLastClosedURL() else { return }
        open(url)
    }

    @objc func openFile(_ sender: Any?) {
        let panel = NSOpenPanel()
        panel.canChooseFiles = true
        panel.canChooseDirectories = false
        panel.allowsMultipleSelection = true
        guard let window = keyPane()?.view.window else {
            if panel.runModal() == .OK { panel.urls.forEach(open) }
            return
        }
        Task { @MainActor [weak self] in
            guard await panel.beginSheetModal(for: window) == .OK else { return }
            panel.urls.forEach { self?.open($0) }
        }
    }

    @objc func openLocation(_ sender: Any?) {
        (keyPane() ?? openWindow()?.pane)?.focusAddressField()
    }

    /// The tab in front; a pane with one tab left closes its window, as
    /// every browser does, and a window with no browser in it closes itself.
    @objc func closeTab(_ sender: Any?) {
        guard let pane = keyPane(), pane.tabCount > 1 else {
            (keyPane()?.view.window ?? NSApp.keyWindow)?.performClose(sender)
            return
        }
        pane.closeActiveTab()
    }

    @objc func savePageAs(_ sender: Any?) {
        keyPane()?.savePageAs()
    }

    @objc func refreshPage(_ sender: Any?) {
        keyPane()?.engine.reload()
    }

    /// Flips the global privacy toolbar setting, the default every pane
    /// shows; a pane whose own toolbar toggle (Browser ▸ Show / Hide Privacy
    /// Toolbar) was used keeps its own value.
    @objc func toggleAlwaysShowPrivacyBar(_ sender: Any?) {
        let shown = globalSettings.get(UserSettings.browserPrivacyShowToolbar)
        globalSettings.set(!shown, for: UserSettings.browserPrivacyShowToolbar)
    }

    public func validateMenuItem(_ menuItem: NSMenuItem) -> Bool {
        switch menuItem.action {
        case #selector(newTab(_:)), #selector(newWindow(_:)), #selector(newPrivateWindow(_:)),
             #selector(openFile(_:)), #selector(openLocation(_:)):
            return keyPane() != nil || WebBrowserWindowController.canOpen
        case #selector(reopenClosedTab(_:)):
            return WebBrowserPaneViewController.lastClosedURL != nil
        case #selector(closeTab(_:)):
            return keyPane() != nil || NSApp.keyWindow != nil
        case #selector(savePageAs(_:)):
            return keyPane()?.canSavePage == true
        case #selector(refreshPage(_:)):
            return keyPane() != nil
        case #selector(toggleAlwaysShowPrivacyBar(_:)):
            menuItem.state = globalSettings.get(UserSettings.browserPrivacyShowToolbar) ? .on : .off
            return true
        default:
            return true
        }
    }

    // MARK: - Helpers

    @discardableResult
    private func openWindow(url: URL? = nil) -> WebBrowserWindowController? {
        WebBrowserWindowController.openNew(url: url)
    }

    /// `url` in a new tab of the pane in front, else in a new window.
    private func open(_ url: URL) {
        if let pane = keyPane() {
            pane.openInNewTab(url)
        } else {
            openWindow(url: url)
        }
    }
}
