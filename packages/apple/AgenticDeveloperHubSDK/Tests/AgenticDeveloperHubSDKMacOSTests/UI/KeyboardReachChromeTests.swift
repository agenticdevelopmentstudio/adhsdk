import AppKit
import Foundation
import Testing
@testable import AgenticDeveloperHubSDKCore
@testable import AgenticDeveloperHubSDKCoreMacOS
@testable import AgenticDeveloperHubSDKMacOS

/// applescript-read-write 3.9: with full keyboard access on, Tab reaches the
/// tab strips' close buttons and the git window's Commit, Amend and diff
/// controls, which a keyboard walk in the Kitchen, ADTerminal and ADGit never
/// reached while they were plain buttons.
@MainActor
@Suite("Keyboard reach of the chrome", .serialized)
struct KeyboardReachChromeTests {

    private func withAccess<T>(_ enabled: Bool = true, _ body: () throws -> T) rethrows -> T {
        let old = FullKeyboardAccess.override
        FullKeyboardAccess.override = enabled
        defer { FullKeyboardAccess.override = old }
        return try body()
    }

    /// `view` filling a window that is never ordered front.
    private func hosted(_ view: NSView, size: NSSize = NSSize(width: 900, height: 600)) -> NSWindow {
        let window = NSWindow(contentRect: NSRect(origin: .zero, size: size),
                              styleMask: [.titled], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        view.frame = NSRect(origin: .zero, size: size)
        view.autoresizingMask = [.width, .height]
        window.contentView?.addSubview(view)
        window.contentView?.layoutSubtreeIfNeeded()
        return window
    }

    private func identified(_ id: String, in root: NSView) -> NSView? {
        if root.accessibilityIdentifier() == id { return root }
        for sub in root.subviews {
            if let hit = identified(id, in: sub) { return hit }
        }
        return nil
    }

    @Test("Tab reaches each tab's close button, after the tab it closes")
    func tabCloseButtonsAreInTheLoop() throws {
        try withAccess {
            let controller = MultiTabbedViewController()
            controller.loadViewIfNeeded()
            var ids: [UUID] = []
            for title in ["One", "Two"] {
                let content = NSViewController()
                content.view = NSView()
                let id = UUID()
                ids.append(id)
                controller.addTab(.init(id: id, item: .title(title), viewController: content), on: .top)
            }
            let window = hosted(controller.view)
            defer { withExtendedLifetime(window) {} }
            let order = KeyViewNavigation.focusOrder(in: window)
            for id in ids {
                let close = try #require(identified("tab-bar.close.\(id.uuidString)", in: controller.view))
                let select = try #require(identified("tab-bar.select.\(id.uuidString)", in: controller.view))
                #expect(close is KeyboardReachableButton)
                let closeIndex = try #require(order.firstIndex { $0 === close })
                let selectIndex = try #require(order.firstIndex { $0 === select })
                #expect(selectIndex < closeIndex)
            }
        }
    }

    /// tab-bar-view-047: with full keyboard access off, Tab passes over the
    /// tabs and their close buttons, as it does any button.
    @Test("Without full keyboard access, Tab passes over the tabs")
    func tabsAreOutOfTheLoopWithoutAccess() throws {
        try withAccess(false) {
            let controller = MultiTabbedViewController()
            controller.loadViewIfNeeded()
            let content = NSViewController()
            let field = NSTextField(frame: NSRect(x: 20, y: 20, width: 200, height: 22))
            content.view = NSView()
            content.view.addSubview(field)
            let id = UUID()
            controller.addTab(.init(id: id, item: .title("One"), viewController: content), on: .top)
            let window = hosted(controller.view)
            defer { withExtendedLifetime(window) {} }
            let order = KeyViewNavigation.focusOrder(in: window)
            let select = try #require(identified("tab-bar.select.\(id.uuidString)", in: controller.view))
            let close = try #require(identified("tab-bar.close.\(id.uuidString)", in: controller.view))
            #expect(!order.contains { $0 === select })
            #expect(!order.contains { $0 === close })
            #expect(order.contains { $0 === field })
        }
    }

    /// tab-bar-view-048: with full keyboard access off a tab is no valid key
    /// view, so AppKit's own loop (a web page handing Tab on at its end,
    /// asked during the key press) never lands on it either; on, it is one.
    @Test("Without full keyboard access, a tab is no valid key view")
    func tabIsNoKeyViewWithoutAccess() throws {
        let controller = MultiTabbedViewController()
        controller.loadViewIfNeeded()
        let content = NSViewController()
        let field = NSTextField(frame: NSRect(x: 20, y: 20, width: 200, height: 22))
        content.view = NSView()
        content.view.addSubview(field)
        let id = UUID()
        controller.addTab(.init(id: id, item: .title("One"), viewController: content), on: .top)
        let window = hosted(controller.view)
        defer { withExtendedLifetime(window) {} }
        // Focus in the pane, as when Tab is pressed: a window still choosing
        // its initial key view never picks a tab, with access or without.
        #expect(window.makeFirstResponder(field))
        let select = try #require(identified("tab-bar.select.\(id.uuidString)", in: controller.view))
        withAccess(false) { #expect(!select.canBecomeKeyView) }
        withAccess(true) { #expect(select.canBecomeKeyView) }
    }

    @Test("Tab reaches Amend and Commit in the commit box")
    func commitBoxIsInTheLoop() {
        withAccess {
            let box = GitCommitBoxViewController()
            box.loadViewIfNeeded()
            box.canAmend = true
            box.hasStagedChanges = true
            box.messageView.string = "Fix"
            box.messageView.didChangeText()
            let window = hosted(box.view, size: NSSize(width: 400, height: 200))
            defer { withExtendedLifetime(window) {} }
            #expect(box.amendBox is KeyboardReachableButton)
            #expect(box.commitButton is KeyboardReachableButton)
            let order = KeyViewNavigation.focusOrder(in: window)
            #expect(order.contains { $0 === box.amendBox })
            #expect(order.contains { $0 === box.commitButton })
            #expect(window.makeFirstResponder(box.commitButton))
        }
    }

    @Test("the diff's controls take the focus with full keyboard access")
    func diffControlsAreReachable() {
        withAccess {
            let controller = GitDiffViewController(source: GitViewsFakeContentSource(), coloring: nil,
                                                   settings: UserSettings(with: InMemorySettingsStorageProvider()))
            controller.loadViewIfNeeded()
            #expect(controller.layoutControl is KeyboardReachableSegmentedControl)
            let controls: [NSControl] = [controller.layoutControl, controller.ignoreWhitespaceButton,
                                         controller.wordHighlightButton, controller.blameButton,
                                         controller.historyButton]
            for control in controls where control.isEnabled {
                #expect(control.acceptsFirstResponder, "\(control.accessibilityIdentifier())")
            }
            for button in [controller.ignoreWhitespaceButton, controller.wordHighlightButton,
                           controller.blameButton, controller.historyButton] {
                #expect(button is KeyboardReachableButton)
            }
        }
    }

    /// applescript-read-write 7.9: the Git settings' + and - buttons.
    @Test("Tab reaches the Git settings' add and remove buttons")
    func gitConfigButtonsAreInTheLoop() throws {
        try withAccess {
            let table = GitGlobalConfigTableView()
            table.setEntries([GitConfigEntry(key: "alias.st", value: "status")])
            table.tableView.selectRowIndexes(IndexSet(integer: 0), byExtendingSelection: false)
            let window = hosted(table, size: NSSize(width: 500, height: 300))
            defer { withExtendedLifetime(window) {} }
            let order = KeyViewNavigation.focusOrder(in: window)
            for id in ["settings.git.add-config", "settings.git.remove-config"] {
                let button = try #require(identified(id, in: table) as? NSButton)
                #expect(button is KeyboardReachableButton, "\(id)")
                #expect(button.acceptsFirstResponder, "\(id)")
                #expect(order.contains { $0 === button }, "\(id)")
            }
        }
    }
}
