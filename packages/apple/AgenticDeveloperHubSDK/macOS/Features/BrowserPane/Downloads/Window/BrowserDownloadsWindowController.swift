//
//  BrowserDownloadsWindowController.swift
//  AgenticDeveloperHubSDK
//

import AppKit
import os
import AgenticDeveloperHubSDKCore
import AgenticDeveloperHubSDKCoreUI
import AgenticDeveloperHubSDKCoreMacOS
import AgenticDeveloperHubSDKDatabase

/// Window ▸ Downloads: the download history in a window of its own
/// (`BrowserDownloadsViewController`).
///
/// One window, under the fixed id ``windowID``: showing it again brings the
/// same one up, and `SingleWindowController` saves and restores its frame and
/// visibility under that id. A host opts in by setting ``store`` before the
/// window can be shown; with none (the Kitchen) there is no window, no menu
/// item (`WebBrowserAppMenus.window`) and nothing to restore.
@MainActor
public final class BrowserDownloadsWindowController: SingleWindowController {

    public static let windowID = "web-downloads"

    /// The download history the window lists. The host sets it once, at
    /// launch; `nil` means no Downloads window.
    public static var store: (any BrowserDownloadsStoring)?

    /// Whether ``show()`` has a history to show.
    public static var canShow: Bool { store != nil }

    private static let logger = Logger(subsystem: "AgenticDeveloperHubSDK", category: "BrowserDownloads")
    private static var current: BrowserDownloadsWindowController?

    /// The one controller when it has been built; never builds it.
    public static var existing: BrowserDownloadsWindowController? { current }

    /// Shows the Downloads window, bringing it up when it is already open.
    public static func show() {
        guard let controller = shared() else {
            logger.info("downloads window not shown: no download history")
            return
        }
        controller.showWindow()
    }

    /// The one controller, built on first use without showing it: the launch
    /// restore's factory as well as ``show()``'s.
    @discardableResult
    public static func shared() -> BrowserDownloadsWindowController? {
        if let current { return current }
        guard let store else { return nil }
        let controller = BrowserDownloadsWindowController(store: store)
        current = controller
        return controller
    }

    /// Forgets the one controller, closing its window. For tests.
    static func resetForTesting() {
        current?.window?.close()
        current = nil
    }

    let content: BrowserDownloadsViewController
    private let retrier: BrowserDownloadRetrier

    private init(store: any BrowserDownloadsStoring) {
        let retrier = BrowserDownloadRetrier(history: store)
        self.retrier = retrier
        let content = BrowserDownloadsViewController(
            model: BrowserDownloadsListModel(store: store),
            actions: .standard(retrier: retrier))
        self.content = content
        super.init(windowID: Self.windowID, contentViewController: content)
        retrier.sheetWindow = { [weak self] in self?.window }
        windowTitle = "Downloads"
        windowStyleMask = [.titled, .closable, .resizable, .miniaturizable]
        windowSpec = WindowSpec(
            defaultSize: NSSize(width: 760, height: 620),
            minSize: NSSize(width: 520, height: 320),
            defaultPosition: .center
        )
        accessibilityIdentifier = "browser-downloads.window"
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) is not supported") }

    /// Kept out of AppKit's list of open windows: Window ▸ Downloads
    /// (`menu.window.downloads`) already names it, and listed again it showed
    /// a second Downloads item, `menu.window.downloads-2`.
    public override func configureWindow(_ window: NSWindow) {
        super.configureWindow(window)
        window.isExcludedFromWindowsMenu = true
    }
}
