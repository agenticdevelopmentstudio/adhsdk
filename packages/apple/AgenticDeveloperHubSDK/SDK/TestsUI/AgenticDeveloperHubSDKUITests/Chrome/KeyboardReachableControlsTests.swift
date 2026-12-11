import Testing
import AppKit
import AgenticDeveloperHubSDK
@testable import AgenticDeveloperHubSDKUI

/// With full keyboard access on, Tab reaches the pane chrome's buttons and the
/// toolbar's, Space presses them, and a click still leaves the keyboard where
/// it was (applescript-read-write 3.9).
@MainActor
@Suite("KeyboardReachableControls", .serialized)
struct KeyboardReachableControlsTests {

    /// A window that is never ordered front (`quiet-development`), holding
    /// `views` in a row, laid out so each has a visible rect.
    private func hosted(_ views: [NSView]) -> NSWindow {
        let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 600, height: 80),
                              styleMask: [.titled], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        let row = NSStackView(views: views)
        row.orientation = .horizontal
        row.translatesAutoresizingMaskIntoConstraints = false
        window.contentView?.addSubview(row)
        NSLayoutConstraint.activate([
            row.leadingAnchor.constraint(equalTo: window.contentView!.leadingAnchor, constant: 8),
            row.topAnchor.constraint(equalTo: window.contentView!.topAnchor, constant: 8),
        ])
        window.contentView?.layoutSubtreeIfNeeded()
        return window
    }

    private func withAccess<T>(_ on: Bool, _ body: () throws -> T) rethrows -> T {
        let old = FullKeyboardAccess.override
        FullKeyboardAccess.override = on
        defer { FullKeyboardAccess.override = old }
        return try body()
    }

    @Test("with full keyboard access a button takes the focus and is a key view")
    func buttonJoinsTheKeyLoop() {
        withAccess(true) {
            let button = KeyboardReachableButton(title: "Commit", target: nil, action: nil)
            let window = hosted([button])
            defer { withExtendedLifetime(window) {} }
            #expect(button.acceptsFirstResponder)
            #expect(button.canBecomeKeyView)
            #expect(window.makeFirstResponder(button))
            #expect(window.firstResponder === button)
        }
    }

    @Test("with full keyboard access off, Tab passes over buttons and pop-ups and stops at text fields")
    func offKeepsTabToTextAndLists() {
        withAccess(false) {
            let field = NSTextField(string: "name")
            // An editable field has no width of its own: a zero-width one is off screen.
            field.widthAnchor.constraint(equalToConstant: 120).isActive = true
            let button = NSButton(title: "OK", target: nil, action: nil)
            let mine = KeyboardReachableButton(title: "Close", target: nil, action: nil)
            let popUp = NSPopUpButton(frame: .zero, pullsDown: false)
            popUp.addItems(withTitles: ["One", "Two"])
            let check = NSButton(checkboxWithTitle: "On", target: nil, action: nil)
            let window = hosted([field, button, mine, popUp, check])
            defer { withExtendedLifetime(window) {} }
            let order = KeyViewNavigation.focusOrder(in: window)
            #expect(order.contains { $0 === field })
            for control in [button, mine, popUp, check] as [NSView] {
                #expect(!order.contains { $0 === control }, "\(type(of: control)) is a Tab stop")
            }
        }
    }

    @Test("with full keyboard access on, Tab stops at the buttons and pop-ups too")
    func onAddsTheControls() {
        withAccess(true) {
            let field = NSTextField(string: "name")
            // An editable field has no width of its own: a zero-width one is off screen.
            field.widthAnchor.constraint(equalToConstant: 120).isActive = true
            let button = NSButton(title: "OK", target: nil, action: nil)
            let popUp = NSPopUpButton(frame: .zero, pullsDown: false)
            popUp.addItems(withTitles: ["One", "Two"])
            let window = hosted([field, button, popUp])
            defer { withExtendedLifetime(window) {} }
            let order = KeyViewNavigation.focusOrder(in: window)
            for control in [field, button, popUp] as [NSView] {
                #expect(order.contains { $0 === control }, "\(type(of: control)) is not a Tab stop")
            }
        }
    }

    @Test("a launch argument's mode is read as text or a number, and absent is nil")
    func launchArgumentMode() {
        #expect(FullKeyboardAccess.mode(in: ["AppleKeyboardUIMode": "0"]) == 0)
        #expect(FullKeyboardAccess.mode(in: ["AppleKeyboardUIMode": "2"]) == 2)
        #expect(FullKeyboardAccess.mode(in: ["AppleKeyboardUIMode": 2]) == 2)
        #expect(FullKeyboardAccess.mode(in: ["Other": "2"]) == nil)
    }

    @Test("a disabled button stays out of the key loop")
    func disabledButtonIsSkipped() {
        withAccess(true) {
            let button = KeyboardReachableButton(title: "Commit", target: nil, action: nil)
            button.isEnabled = false
            let window = hosted([button])
            defer { withExtendedLifetime(window) {} }
            #expect(!button.canBecomeKeyView)
            #expect(!KeyViewNavigation.focusOrder(in: window).contains { $0 === button })
        }
    }

    @Test("Tab's order reaches every pane chrome button, left to right")
    func focusOrderReachesThePaneChrome() {
        withAccess(true) {
            let cluster = PaneControlCluster()
            let gear = WindowOptionsDialog.makeGearButton(tooltip: "Pane options")
            let window = hosted([cluster, gear])
            defer { withExtendedLifetime(window) {} }
            let order = KeyViewNavigation.focusOrder(in: window)
            let wanted: [NSView] = [cluster.closeButton, cluster.minimizeButton, cluster.zoomButton, gear]
            let indices = wanted.map { view in order.firstIndex { $0 === view } }
            #expect(indices.allSatisfy { $0 != nil })
            #expect(indices.compactMap { $0 } == indices.compactMap { $0 }.sorted())
        }
    }

    @Test("Tab walks from one pane button to the next and wraps round")
    func moveFocusWalksTheButtons() {
        withAccess(true) {
            let cluster = PaneControlCluster()
            let window = hosted([cluster])
            defer { withExtendedLifetime(window) {} }
            #expect(KeyViewNavigation.moveFocus(in: window, from: nil, forward: true))
            var visited: [NSResponder?] = [window.firstResponder]
            for _ in 0..<3 {
                KeyViewNavigation.moveFocus(in: window, from: window.firstResponder as? NSView, forward: true)
                visited.append(window.firstResponder)
            }
            #expect(visited.contains { $0 === cluster.closeButton })
            #expect(visited.contains { $0 === cluster.minimizeButton })
            #expect(visited.contains { $0 === cluster.zoomButton })
            // Three stops: the fourth Tab is back at the first.
            #expect(visited.first! === visited.last!)
        }
    }

    /// A Tab key event as one posted to the app arrives, naming `window`.
    private func tabEvent(in window: NSWindow) -> NSEvent? {
        NSEvent.keyEvent(with: .keyDown, location: .zero, modifierFlags: [], timestamp: 0,
                         windowNumber: window.windowNumber, context: nil, characters: "\t",
                         charactersIgnoringModifiers: "\t", isARepeat: false, keyCode: 48)
    }

    @Test("Tab moves the focus in the key window, not the window the event names")
    func tabFollowsTheKeyWindow() throws {
        try withAccess(true) {
            // A popover's window is key while a key event posted to the app
            // names the window it opened from: Tab goes round the popover.
            let under = KeyboardReachableButton(title: "Under", target: nil, action: nil)
            let first = KeyboardReachableButton(title: "First", target: nil, action: nil)
            let second = KeyboardReachableButton(title: "Second", target: nil, action: nil)
            let parent = hosted([under])
            let popover = hosted([first, second])
            defer { withExtendedLifetime((parent, popover)) {} }
            #expect(parent.makeFirstResponder(under))
            #expect(popover.makeFirstResponder(first))
            let event = try #require(tabEvent(in: parent))
            #expect(KeyViewNavigation.moveKeyView(for: event, keyWindow: popover))
            #expect(popover.firstResponder === second)
            #expect(parent.firstResponder === under)
        }
    }

    @Test("with full keyboard access off, Tab from a window's one stop stays there and AppKit never takes it")
    func tabFromTheOnlyStopIsKept() throws {
        try withAccess(false) {
            // AppKit's loop, asked during a key press, would stop at a custom
            // control that takes the focus on a key: this walk keeps the Tab.
            let field = NSTextField(string: "name")
            field.widthAnchor.constraint(equalToConstant: 120).isActive = true
            let button = NSButton(title: "OK", target: nil, action: nil)
            let window = hosted([field, button])
            defer { withExtendedLifetime(window) {} }
            #expect(window.makeFirstResponder(field))
            #expect(KeyViewNavigation.hasNoOtherStop(in: window, than: field))
            let event = try #require(tabEvent(in: window))
            #expect(KeyViewNavigation.moveKeyView(for: event, keyWindow: window))
            let editor = window.firstResponder as? NSTextView
            #expect(editor?.delegate as? NSTextField === field)
        }
    }

    @Test("Tab goes round an attached window that holds the focus, though the window under it is key")
    func tabFollowsTheFocusIntoAnAttachedWindow() throws {
        try withAccess(true) {
            // A popover's field focused by an accessibility client while the
            // window it opened from stayed key: Tab stays in the popover.
            let under = KeyboardReachableButton(title: "Under", target: nil, action: nil)
            let first = KeyboardReachableButton(title: "First", target: nil, action: nil)
            let second = KeyboardReachableButton(title: "Second", target: nil, action: nil)
            let parent = hosted([under])
            let popover = hosted([first, second])
            // On screen, out of sight and never in front: only a shown
            // window's attached windows are walked.
            parent.setFrameOrigin(NSPoint(x: -20_000, y: -20_000))
            parent.orderBack(nil)
            parent.addChildWindow(popover, ordered: .above)
            defer {
                parent.removeChildWindow(popover)
                popover.orderOut(nil)
                parent.orderOut(nil)
                withExtendedLifetime((parent, popover)) {}
            }
            #expect(parent.makeFirstResponder(under))
            #expect(popover.makeFirstResponder(first))
            #expect(KeyViewNavigation.focusedChild(of: parent) === popover)
            let event = try #require(tabEvent(in: parent))
            #expect(KeyViewNavigation.moveKeyView(for: event, keyWindow: parent))
            #expect(popover.firstResponder === second)
            #expect(parent.firstResponder === under)
        }
    }

    @Test("an attached window whose focus is on no view of its own leaves Tab in the window under it")
    func attachedWindowWithoutFocusIsPassedOver() throws {
        try withAccess(true) {
            let first = KeyboardReachableButton(title: "First", target: nil, action: nil)
            let second = KeyboardReachableButton(title: "Second", target: nil, action: nil)
            let parent = hosted([first, second])
            let attached = hosted([])
            // On screen, out of sight and never in front: only a shown
            // window's attached windows are walked.
            parent.setFrameOrigin(NSPoint(x: -20_000, y: -20_000))
            parent.orderBack(nil)
            parent.addChildWindow(attached, ordered: .above)
            defer {
                parent.removeChildWindow(attached)
                attached.orderOut(nil)
                parent.orderOut(nil)
                withExtendedLifetime((parent, attached)) {}
            }
            #expect(attached.makeFirstResponder(nil))
            #expect(KeyViewNavigation.focusedChild(of: parent) == nil)
            #expect(parent.makeFirstResponder(first))
            let event = try #require(tabEvent(in: parent))
            #expect(KeyViewNavigation.moveKeyView(for: event, keyWindow: parent))
            #expect(parent.firstResponder === second)
        }
    }

    @Test("a button that answers an accessibility press first clicks on the next turn")
    func accessibilityPressAnsweredBeforeTheClick() {
        let target = PressCounter()
        let button = KeyboardReachableButton(title: "Open", target: target, action: #selector(PressCounter.press(_:)))
        let window = hosted([button])
        defer { withExtendedLifetime(window) {} }
        #expect(button.cell is KeyboardReachableButtonCell)
        _ = button.cell?.accessibilityPerformPress()
        #expect(target.count == 1)
        button.answersAccessibilityPressFirst = true
        #expect(button.cell?.accessibilityPerformPress() == true)
        #expect(target.count == 1)
        for _ in 0..<20 where target.count == 1 {
            RunLoop.main.run(until: Date(timeIntervalSinceNow: 0.05))
        }
        #expect(target.count == 2)
        button.isEnabled = false
        #expect(button.cell?.accessibilityPerformPress() == false)
    }

    @Test("with no key window, Tab moves the focus in the window the event names")
    func tabWithoutAKeyWindowUsesTheEventWindow() throws {
        try withAccess(true) {
            // A quietly presented window in an app that is not active.
            let first = KeyboardReachableButton(title: "First", target: nil, action: nil)
            let second = KeyboardReachableButton(title: "Second", target: nil, action: nil)
            let window = hosted([first, second])
            defer { withExtendedLifetime(window) {} }
            #expect(window.makeFirstResponder(first))
            let event = try #require(tabEvent(in: window))
            #expect(KeyViewNavigation.moveKeyView(for: event, keyWindow: nil))
            #expect(window.firstResponder === second)
        }
    }

    @Test("toolbar buttons and pickers are keyboard reachable")
    func toolbarControlsAreReachable() {
        withAccess(true) {
            let (_, button) = WindowToolbarBuilder.iconButtonItem(
                identifier: .init("toolbar.test"), symbol: "sidebar.left", label: "Sidebar",
                target: nil, action: #selector(NSResponder.cancelOperation(_:)))
            let (_, control) = WindowToolbarBuilder.segmentedItem(
                identifier: .init("toolbar.picker"), label: "Mode",
                segments: [ToolbarSegment(symbol: "list.bullet", toolTip: "List"),
                           ToolbarSegment(symbol: "square.grid.2x2", toolTip: "Grid")],
                target: nil, action: #selector(NSResponder.cancelOperation(_:)))
            #expect(button is KeyboardReachableButton)
            #expect(control is KeyboardReachableSegmentedControl)
            let window = hosted([button, control])
            defer { withExtendedLifetime(window) {} }
            let order = KeyViewNavigation.focusOrder(in: window)
            #expect(order.contains { $0 === button })
            #expect(order.contains { $0 === control })
        }
    }

    @Test("Space presses a focused button")
    func spacePresses() throws {
        try withAccess(true) {
            let target = PressCounter()
            let button = KeyboardReachableButton(
                title: "Amend", target: target, action: #selector(PressCounter.press(_:)))
            let window = hosted([button])
            defer { withExtendedLifetime(window) {} }
            window.makeFirstResponder(button)
            let space = try #require(NSEvent.keyEvent(
                with: .keyDown, location: .zero, modifierFlags: [], timestamp: 0,
                windowNumber: window.windowNumber, context: nil, characters: " ",
                charactersIgnoringModifiers: " ", isARepeat: false, keyCode: 49))
            button.keyDown(with: space)
            #expect(target.count == 1)
        }
    }

    @Test("the arrows and Space pick a segment and send the action")
    func segmentKeys() throws {
        try withAccess(true) {
            let target = PressCounter()
            let control = KeyboardReachableSegmentedControl(
                labels: ["Inline", "Side by Side"], trackingMode: .selectOne,
                target: target, action: #selector(PressCounter.press(_:)))
            control.selectedSegment = 0
            let window = hosted([control])
            defer { withExtendedLifetime(window) {} }
            func key(_ chars: String, _ code: UInt16) throws -> NSEvent {
                try #require(NSEvent.keyEvent(
                    with: .keyDown, location: .zero, modifierFlags: [], timestamp: 0,
                    windowNumber: window.windowNumber, context: nil, characters: chars,
                    charactersIgnoringModifiers: chars, isARepeat: false, keyCode: code))
            }
            control.keyDown(with: try key(" ", 49))
            #expect(control.selectedSegment == 1)
            control.keyDown(with: try key(String(Character(UnicodeScalar(NSLeftArrowFunctionKey)!)), 123))
            #expect(control.selectedSegment == 0)
            #expect(target.count == 2)
        }
    }

    @Test("with full keyboard access a pop-up button joins the key loop")
    func popUpJoinsTheKeyLoop() {
        withAccess(true) {
            let popUp = KeyboardReachablePopUpButton(frame: .zero, pullsDown: false)
            popUp.addItems(withTitles: ["main", "develop"])
            let window = hosted([popUp])
            defer { withExtendedLifetime(window) {} }
            #expect(popUp.acceptsFirstResponder)
            #expect(popUp.canBecomeKeyView)
            #expect(KeyViewNavigation.focusOrder(in: window).contains { $0 === popUp })
            popUp.isEnabled = false
            #expect(!popUp.canBecomeKeyView)
        }
    }

    @Test("Space and the down arrow open a focused pop-up, other keys do not")
    func popUpOpensWithSpace() throws {
        try withAccess(true) {
            let popUp = OpenCountingPopUp(frame: .zero, pullsDown: false)
            popUp.addItems(withTitles: ["pick", "squash"])
            let window = hosted([popUp])
            defer { withExtendedLifetime(window) {} }
            func key(_ chars: String, _ code: UInt16) throws -> NSEvent {
                try #require(NSEvent.keyEvent(
                    with: .keyDown, location: .zero, modifierFlags: [], timestamp: 0,
                    windowNumber: window.windowNumber, context: nil, characters: chars,
                    charactersIgnoringModifiers: chars, isARepeat: false, keyCode: code))
            }
            popUp.keyDown(with: try key(" ", 49))
            #expect(popUp.opened == 1)
            popUp.keyDown(with: try key(String(Character(UnicodeScalar(NSDownArrowFunctionKey)!)), 125))
            #expect(popUp.opened == 2)
            popUp.isEnabled = false
            popUp.keyDown(with: try key(" ", 49))
            #expect(popUp.opened == 2)
        }
    }

    @Test("Tab reaches a control scrolled out of view, and scrolls it into view")
    func scrolledAwayControlIsReached() {
        withAccess(true) {
            let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 300, height: 200),
                                  styleMask: [.titled], backing: .buffered, defer: false)
            window.isReleasedWhenClosed = false
            defer { withExtendedLifetime(window) {} }
            let scroll = NSScrollView(frame: NSRect(x: 0, y: 0, width: 300, height: 200))
            let document = FlippedDocument(frame: NSRect(x: 0, y: 0, width: 300, height: 1000))
            let top = KeyboardReachableButton(title: "Top", target: nil, action: nil)
            top.frame = NSRect(x: 10, y: 10, width: 100, height: 24)
            let bottom = KeyboardReachableButton(title: "Bottom", target: nil, action: nil)
            bottom.frame = NSRect(x: 10, y: 900, width: 100, height: 24)
            document.addSubview(top)
            document.addSubview(bottom)
            scroll.documentView = document
            window.contentView = scroll
            window.contentView?.layoutSubtreeIfNeeded()
            #expect(bottom.visibleRect.intersection(bottom.bounds).isEmpty)
            let order = KeyViewNavigation.focusOrder(in: window)
            #expect(order.contains { $0 === top })
            #expect(order.contains { $0 === bottom })
            #expect(KeyViewNavigation.moveFocus(in: window, from: top, forward: true))
            #expect(window.firstResponder === bottom)
            #expect(!bottom.visibleRect.intersection(bottom.bounds).isEmpty)
        }
    }

    @Test("a control cut off outside any scroll view stays out of the order")
    func clippedOutsideScrollViewIsSkipped() {
        withAccess(true) {
            let collapsed = NSView(frame: NSRect(x: 0, y: 0, width: 0, height: 0))
            // A collapsed pane clips: one that does not still draws what it holds.
            collapsed.clipsToBounds = true
            let button = KeyboardReachableButton(title: "Hidden", target: nil, action: nil)
            button.frame = NSRect(x: 0, y: 0, width: 80, height: 24)
            collapsed.addSubview(button)
            let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 300, height: 200),
                                  styleMask: [.titled], backing: .buffered, defer: false)
            window.isReleasedWhenClosed = false
            defer { withExtendedLifetime(window) {} }
            window.contentView?.addSubview(collapsed)
            #expect(!KeyViewNavigation.focusOrder(in: window).contains { $0 === button })
        }
    }

    @Test("with the setting off and no override, a button answers as AppKit's does")
    func offLeavesAppKitsAnswer() {
        withAccess(false) {
            let mine = KeyboardReachableButton(title: "A", target: nil, action: nil)
            let plain = NSButton(title: "A", target: nil, action: nil)
            #expect(mine.acceptsFirstResponder == plain.acceptsFirstResponder)
        }
    }

    @Test("the app's own AppleKeyboardUIMode turns it on")
    func argumentDomainCounts() {
        let old = FullKeyboardAccess.override
        FullKeyboardAccess.override = nil
        defer { FullKeyboardAccess.override = old }
        let defaults = UserDefaults.standard
        let saved = defaults.object(forKey: "AppleKeyboardUIMode")
        defaults.set(2, forKey: "AppleKeyboardUIMode")
        defer { defaults.set(saved, forKey: "AppleKeyboardUIMode") }
        #expect(FullKeyboardAccess.isEnabled)
    }
}

/// Counts the opens instead of tracking the menu, which would block the test.
@MainActor
private final class OpenCountingPopUp: KeyboardReachablePopUpButton {
    var opened = 0
    override func openMenu() { opened += 1 }
}

@MainActor
private final class PressCounter: NSObject {
    var count = 0
    @objc func press(_ sender: Any?) { count += 1 }
}

private final class FlippedDocument: NSView {
    override var isFlipped: Bool { true }
}
