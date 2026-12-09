//
//  WebBrowserWindowsFeature.swift
//  AgenticDeveloperHubSDK
//

import AgenticDeveloperHubSDKCore
import AppKit
import os
import AgenticDeveloperHubSDKDatabase

/// File ▸ New Web Browser Window and New Private Web Browser Window: a
/// window with one browser in it (`WebBrowserWindowController`). The host
/// composes it once, after setting `WebBrowserWindowController.makePane`; the
/// items are hidden while there is no browser to build.
///
/// It also owns Show History, the command that brings up the History window
/// (`BrowserHistoryWindowController`), and registers that window with the
/// window manager so it comes back at launch as the other single windows do.
/// The host sets `BrowserHistoryWindowController.store` before composing it.
///
/// The Downloads window (`BrowserDownloadsWindowController`) is registered the
/// same way, and given a Show Downloads command, only when the host set
/// `BrowserDownloadsWindowController.store` first: a host that keeps no
/// download history (the Kitchen) gets neither.
///
/// And it contributes the Browser menu (`BrowserMenuCommands`): Reload, Stop,
/// Back, Forward, Show History and Show / Hide Privacy Toolbar, for the key
/// window's browser pane, installing Back and Forward in the key command
/// registry under "Web Browser" so the person can rebind them.
///
/// It opens the hidden-items store (`BrowserHiddenItemsStore.current`) once,
/// at launch, for every pane to share.
@MainActor
public final class WebBrowserWindowsFeature: AppFeature {

    /// The windows scripts name (`open window`, `close window`, `list windows`):
    /// every web browser window, as `web-browser`, and the History window, as
    /// `web-history`, when the host gave it a history.
    public override var scriptWindows: [ScriptWindow] {
        var entries: [ScriptWindow] = [
            .kind("web-browser",
                  windows: { WebBrowserWindowController.openWindows.compactMap(\.window) },
                  open: { WebBrowserWindowController.openNew() })
        ]
        if BrowserHistoryWindowController.canShow {
            entries.append(.single("web-history",
                                   controller: { BrowserHistoryWindowController.existing },
                                   present: { BrowserHistoryWindowController.show() }))
        }
        if BrowserDownloadsWindowController.canShow {
            entries.append(.single(BrowserDownloadsWindowController.windowID,
                                   controller: { BrowserDownloadsWindowController.existing },
                                   present: { BrowserDownloadsWindowController.show() }))
        }
        return entries
    }

    public enum CommandID {
        public static let newWindow = "browser.action.newWindow"
        public static let newPrivateWindow = "browser.action.newPrivateWindow"
        public static let showHistory = "browser.action.showHistory"
        public static let showDownloads = "browser.action.showDownloads"
    }

    /// The Browser menu's items and Back / Forward's key commands.
    public let browserMenu: BrowserMenuCommands

    public init(
        commandRegistry registry: CommandRegistry,
        keyCommands: KeyCommandRegistry = .shared
    ) {
        browserMenu = BrowserMenuCommands(
            keyPane: { WebBrowserPaneViewController.keyPane() },
            showHistory: { BrowserHistoryWindowController.show() })
        super.init()
        Self.openHiddenItemsStore()
        keyCommands.install(BrowserMenuCommands.keySection)
        registry.register(AppCommand(
            id: CommandID.newWindow,
            title: "New Web Browser Window",
            category: "Browser",
            run: { _ = WebBrowserWindowController.openNew() }
        ))
        registry.register(AppCommand(
            id: CommandID.newPrivateWindow,
            title: "New Private Web Browser Window",
            category: "Browser",
            run: { _ = WebBrowserWindowController.openNew(purpose: .privateBrowsing) }
        ))
        // Enabled whatever the key window is: the History window opens a
        // visit in a new browser window when no browser pane is in front.
        registry.register(AppCommand(
            id: CommandID.showHistory,
            title: "Show History",
            category: "Browser",
            run: { BrowserHistoryWindowController.show() }
        ))
        WindowManager.shared.register(id: BrowserHistoryWindowController.windowID) {
            _ = BrowserHistoryWindowController.shared()
        }
        if BrowserDownloadsWindowController.canShow {
            registry.register(AppCommand(
                id: CommandID.showDownloads,
                title: "Show Downloads",
                category: "Browser",
                run: { BrowserDownloadsWindowController.show() }
            ))
            WindowManager.shared.register(id: BrowserDownloadsWindowController.windowID) {
                _ = BrowserDownloadsWindowController.shared()
            }
        }
        menuContributions = [
            MenuContribution(
                slot: .fileNew, title: "New Web Browser",
                commandID: CommandID.newWindow, registry: registry,
                order: 20,
                isHidden: { !WebBrowserWindowController.canOpen }
            ),
            MenuContribution(
                slot: .fileNew, title: "New Private Web Browser",
                commandID: CommandID.newPrivateWindow, registry: registry,
                order: 21,
                isHidden: { !WebBrowserWindowController.canOpen }
            )
        ] + browserMenu.contributions()
    }

    /// `browser window`, `browser tab`, `history item`, `hidden item` and
    /// `extension` (`BrowserScripting`); the commands are `BrowserCommands`.
    public override func registerScripting(with router: ScriptingRouter) {
        BrowserScripting.register(with: router)
    }

    private static let logger = Logger(subsystem: "AgenticDeveloperHubSDK", category: "BrowserHiddenItems")

    /// Opens `BrowserHiddenItems.db` in the app home (following
    /// `APP_TEST_HOME`) off the main thread, unless a host or test already
    /// set one. A file that cannot be opened leaves `current` nil, which every
    /// consumer takes as "no store": a degraded mode, not a launch failure.
    private static func openHiddenItemsStore() {
        guard !BrowserHiddenItemsStore.hasCurrent else { return }
        let logger = logger
        BrowserHiddenItemsStore.openCurrent(at: BrowserHiddenItemsStore.defaultURL) { error in
            logger.error("hidden-items store unavailable: \(error.localizedDescription, privacy: .public)")
        }
    }
}
