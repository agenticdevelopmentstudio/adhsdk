import AppKit
import os

/// Tab and Shift-Tab (with or without Control) move the focus through every
/// view in the window that can take it, in reading order.
///
/// AppKit's own key-view loop asks each view `canBecomeKeyView`, and a button,
/// a segmented control or a pop-up button answers yes only while Full
/// Keyboard Access is on. This walk keeps that rule: with it off, Tab visits
/// text fields, text views, lists and tables, as it does in any Mac app; with
/// it on (`FullKeyboardAccess`, the system setting or this app's launch
/// argument), every enabled control that accepts first responder too. What it
/// adds is the order, computed here: top to bottom and then left to right
/// within each container, so a pane's controls stay together.
///
/// `NSTableView` keeps the focus on Tab when it has no editable cell, and a
/// custom view that never passes the key on (a read-only diff, say) does the
/// same; Tab leaves those too. One local monitor for the whole app covers
/// every view, in every window, panel and settings pane.
///
/// A view that takes typed text (a text view, a terminal) keeps a plain Tab,
/// which is a character there; Control-Tab leaves it. A single-line field's
/// editor gives Tab up, so Tab leaves a text field as it always has. A web
/// page and a table cell being edited keep every Tab (each runs its own
/// order), and Control-Tab is left alone where it already means something: a
/// focused tab view, or a menu item bound to it.
///
/// A monitor rather than a `keyDown` override because AppKit offers key events
/// to the monitor whether or not the app is active: a quietly presented window
/// in an app that is never active still gets its keys.
@MainActor
public enum KeyViewNavigation {
    private static var monitor: Any?

    /// Installs the monitor once; later calls do nothing.
    public static func install() {
        guard monitor == nil else { return }
        monitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { event in
            // Only the Bool crosses back out: NSEvent is not `Sendable`.
            let moved = MainActor.assumeIsolated { moveKeyView(for: event) }
            return moved ? nil : event
        }
    }

    /// Moves the focus when `event` is a Tab the focused view does not keep:
    /// any (Shift-)Tab outside a text view, Control-(Shift-)Tab anywhere.
    /// True when it took the Tab: it moved the focus, or the focus stays on
    /// the window's one stop (or the window has none), so AppKit's loop
    /// does not go where this walk does not.
    ///
    /// The window is the key window, where AppKit sends a key event, and the
    /// event's own window only when there is none (a quietly presented window
    /// in an app that is not active). They differ under a popover: its window
    /// is key, but a key event posted to the app names the window the
    /// popover opened from, and Tab went round that window instead of the
    /// popover's controls.
    @discardableResult
    public static func moveKeyView(for event: NSEvent, keyWindow: NSWindow? = NSApp?.keyWindow) -> Bool {
        let flags = event.modifierFlags.intersection(.deviceIndependentFlagsMask)
            .subtracting([.capsLock, .numericPad, .function])
        let direction = flags.subtracting(.control)
        guard event.keyCode == tabKeyCode, direction.isEmpty || direction == .shift,
              let outer = keyWindow ?? event.window else { return false }
        let window = focusedChild(of: outer) ?? outer
        if window !== outer, window.canBecomeKey, !window.isKeyWindow {
            // The focus is in a popover (or another attached window) the
            // window under it kept the keyboard from: it takes the keyboard
            // back, so the field it moves to is the one typing reaches.
            window.makeKey()
        }
        let responder = window.firstResponder
        let moved: Bool
        if ownsTab(responder) {
            moved = false
        } else if flags.contains(.control), bindsControlTab(responder, shift: direction == .shift) {
            moved = false
        } else if !flags.contains(.control), keepsTab(responder) {
            moved = false
        } else {
            let from = focusedView(responder)
            // Handled when the focus stays because there is nowhere else to
            // go (the window's one stop already has it, or it has none):
            // AppKit's own loop would otherwise take the Tab and, asking
            // during a key press, stop at a tab or a custom control that Full
            // Keyboard Access off keeps Tab away from.
            moved = moveFocus(in: window, from: from, forward: direction != .shift)
                || hasNoOtherStop(in: window, than: from)
        }
        // Where a Tab went, so a walk that leaves the window it should go
        // round can be read back (`log stream --level debug`).
        let into = describe(window), key = describe(keyWindow), from = describe(event.window)
        let responderName = responder.map { String(describing: type(of: $0)) } ?? "nil"
        logger.debug("Tab in \(into, privacy: .public) (key \(key, privacy: .public), event \(from, privacy: .public)) from \(responderName, privacy: .public): \(moved ? "moved" : "left to AppKit", privacy: .public)")
        return moved
    }

    private static let logger = Logger(subsystem: "com.mikefullerton.AgenticDeveloperHubSDKUI", category: "KeyViewNavigation")

    /// The visible window attached to `window` (a popover's, nested ones
    /// innermost first) whose focus is on one of its own views, or `nil`.
    /// A popover holds the focus a keyboard user gave it even when the window
    /// under it is key again (an accessibility client focusing one of its
    /// fields, the app being activated after it opened), and AppKit's own
    /// loop then left it for the window under it; Tab goes round the popover.
    static func focusedChild(of window: NSWindow) -> NSWindow? {
        for child in (window.childWindows ?? []).reversed() where child.isVisible {
            if let inner = focusedChild(of: child) { return inner }
            if let view = child.firstResponder as? NSView, view.window === child,
               view !== child.contentView?.superview {
                return child
            }
        }
        return nil
    }

    private static func describe(_ window: NSWindow?) -> String {
        guard let window else { return "none" }
        return "\(type(of: window)) \(window.windowNumber)\(window.isKeyWindow ? " key" : "")"
    }

    /// Moves `window`'s focus to the next (or previous) focusable view after
    /// `view`, wrapping at the ends; from no view, to the first (or last).
    /// True when the focus moved.
    @discardableResult
    public static func moveFocus(in window: NSWindow, from view: NSView?, forward: Bool) -> Bool {
        let order = focusOrder(in: window)
        guard !order.isEmpty else { return false }
        // The view itself, else the nearest stop that contains it (a cell's
        // field inside its table): a tab's close button is inside the tab,
        // and must not be taken for it.
        let start = view.flatMap { current in
            order.firstIndex { $0 === current }
                ?? order.lastIndex { current.isDescendant(of: $0) }
        }
        let index: Int
        if let start {
            index = (start + (forward ? 1 : -1) + order.count) % order.count
        } else {
            index = forward ? 0 : order.count - 1
        }
        let target = order[index]
        guard target !== view else { return false }
        guard window.makeFirstResponder(target) else { return false }
        // A stop scrolled out of sight is brought into view, as the reader
        // reaches it (every enclosing scroll view, innermost first).
        target.scrollToVisible(target.bounds)
        return true
    }

    /// Whether Tab has nowhere to go in `window` but `view`: no stop at all,
    /// or only the one `view` is (or is inside).
    static func hasNoOtherStop(in window: NSWindow, than view: NSView?) -> Bool {
        focusOrder(in: window).allSatisfy { stop in
            guard let view else { return false }
            return stop === view || view.isDescendant(of: stop)
        }
    }

    /// Every view in `window` that Tab stops at, in the order it visits them.
    public static func focusOrder(in window: NSWindow) -> [NSView] {
        guard let root = window.contentView?.superview ?? window.contentView else { return [] }
        isWalkingKeyLoop = true
        defer { isWalkingKeyLoop = false }
        var result: [NSView] = []
        collect(root, into: &result)
        return result
    }

    /// True while `focusOrder` asks each view whether Tab reaches it. A view
    /// that refuses the focus unless a key is being pressed (a tab, which a
    /// click must not focus) answers as it would to Tab, whatever event is
    /// current, so the order is the same from a key monitor, an AX request
    /// or a test.
    public private(set) static var isWalkingKeyLoop = false

    // MARK: - Order

    private static func collect(_ view: NSView, into result: inout [NSView]) {
        if view.isHidden { return }
        if takesFocus(view) {
            result.append(view)
            // A table's rows, a text view's attachments and a control's own
            // parts are reached by the arrow keys once it has the focus.
            if view is NSTableView || view is NSTextView || view is NSControl { return }
        }
        for subview in readingOrder(view.subviews) {
            collect(subview, into: &result)
        }
    }

    /// Top to bottom, then left to right, measured in the window so flipped
    /// and unflipped containers sort alike. Tops within a few points are one
    /// row, so a header's buttons are taken left to right.
    private static func readingOrder(_ views: [NSView]) -> [NSView] {
        let tolerance: CGFloat = 4
        let placed = views.map { view in (view, view.convert(view.bounds, to: nil)) }
        return placed.sorted { lhs, rhs in
            // One line when either's middle is inside the other's height: a
            // row of controls centred on one line, a tall gear beside short
            // pane buttons, reads left to right, though their tops differ.
            let sameLine = (rhs.1.minY...rhs.1.maxY).contains(lhs.1.midY)
                || (lhs.1.minY...lhs.1.maxY).contains(rhs.1.midY)
            let lhsTop = lhs.1.maxY, rhsTop = rhs.1.maxY
            if !sameLine, abs(lhsTop - rhsTop) > tolerance { return lhsTop > rhsTop }
            if abs(lhs.1.minX - rhs.1.minX) > tolerance { return lhs.1.minX < rhs.1.minX }
            // Same corner: a full-size content view starts where the titlebar
            // does, and the titlebar, which ends higher, is read first.
            return lhs.1.minY > rhs.1.minY
        }.map(\.0)
    }

    /// Whether Tab should stop at `view` now.
    private static func takesFocus(_ view: NSView) -> Bool {
        guard !view.isHiddenOrHasHiddenAncestor, isOnScreenOrScrolledAway(view) else { return false }
        // A stop nothing can describe is a dead end for a screen reader and
        // for a model reading the focus back: it reports only the window. A
        // control is described through its cell, so it answers for itself.
        guard view is NSControl || view.isAccessibilityElement() else { return false }
        if view.canBecomeKeyView { return true }
        // What Full Keyboard Access adds, and only while it is on: an enabled
        // control that takes the focus when asked. A label answers no to
        // `acceptsFirstResponder`.
        guard FullKeyboardAccess.isEnabled,
              let control = view as? NSControl, control.isEnabled else { return false }
        return control.acceptsFirstResponder
    }

    /// Whether `view` is on screen, or would be once the scroll views around
    /// it scrolled to it. A settings panel taller than its pane, or a form
    /// below the fold, has controls whose visible rect is empty only because
    /// they are scrolled away: Tab must reach them (and scroll them into
    /// view), or a keyboard user can never get to the end of the panel. A
    /// view cut off by anything other than a scroll view's clip view (a
    /// collapsed split pane, a zero-height container) stays out.
    static func isOnScreenOrScrolledAway(_ view: NSView) -> Bool {
        // `visibleRect` is clipped only by views that clip (since macOS 14 a
        // view need not clip to its bounds), not to the view's own bounds, so
        // a control scrolled far out of view still answered a non-empty rect.
        if !view.visibleRect.intersection(view.bounds).isEmpty { return true }
        var rect = view.bounds
        var current = view
        while let parent = current.superview {
            if parent is NSClipView, let scroll = parent.superview as? NSScrollView,
               scroll.contentView === parent {
                // The rest of the way is the scroll view's own.
                return !rect.isEmpty && isOnScreenOrScrolledAway(scroll)
            }
            rect = current.convert(rect, to: parent).intersection(parent.bounds)
            if rect.isEmpty { return false }
            current = parent
        }
        return false
    }

    // MARK: - The focused view

    /// The view the focus is in: a field, not its field editor.
    private static func focusedView(_ responder: NSResponder?) -> NSView? {
        if let editor = responder as? NSTextView, editor.isFieldEditor {
            return editor.delegate as? NSView ?? editor
        }
        return responder as? NSView
    }

    /// Whether the focused view takes a plain Tab as typing: a text view or a
    /// terminal, but not a single-line field's editor, which gives it up.
    private static func keepsTab(_ responder: NSResponder?) -> Bool {
        if let editor = responder as? NSTextView { return !editor.isFieldEditor }
        return responder is NSTextInputClient
    }

    /// Whether the focused view handles every Tab itself, plain or Control:
    /// a web page, which runs its own focus order through its elements, and a
    /// cell being edited in a table or outline view, where Tab moves to the
    /// next editable cell.
    private static func ownsTab(_ responder: NSResponder?) -> Bool {
        guard let view = focusedView(responder) else { return false }
        let ancestors = sequence(first: view, next: \.superview)
        // By name: this tier does not link WebKit.
        if let webView = NSClassFromString("WKWebView"), ancestors.contains(where: { $0.isKind(of: webView) }) {
            return true
        }
        if let editor = responder as? NSTextView, editor.isFieldEditor,
           ancestors.contains(where: { $0 is NSTableView }) {
            return true
        }
        return false
    }

    /// Whether Control-Tab (with Shift when `shift`) already means something
    /// here: a tab view with the focus switches tabs on it, and a menu item
    /// may be bound to it (the Window menu's Show Next Tab and Show Previous
    /// Tab are, in AppKit's window tabbing).
    private static func bindsControlTab(_ responder: NSResponder?, shift: Bool) -> Bool {
        if responder is NSTabView { return true }
        guard let menu = NSApp.mainMenu else { return false }
        return menuBinds(menu, wanted: shift ? [.control, .shift] : [.control])
    }

    private static func menuBinds(_ menu: NSMenu, wanted: NSEvent.ModifierFlags) -> Bool {
        menu.items.contains { item in
            if let submenu = item.submenu { return menuBinds(submenu, wanted: wanted) }
            guard !item.isHidden, item.isEnabled else { return false }
            // Shift-Tab is spelled Back Tab (U+0019) or Tab with Shift.
            let key = item.keyEquivalent
            guard key == "\t" || key == "\u{19}" else { return false }
            var mask = item.keyEquivalentModifierMask.intersection([.control, .shift, .option, .command])
            if key == "\u{19}" { mask.insert(.shift) }
            return mask == wanted
        }
    }

    private static let tabKeyCode: UInt16 = 48
}
