import AppKit

/// Tab and Shift-Tab (with or without Control) leave a focused view that does
/// not take typed text for the window's next or previous key view, as they
/// leave a text field.
///
/// `NSTableView` keeps the focus on Tab when it has no editable cell, and a
/// custom view that never passes the key on (a read-only diff, say) does the
/// same, so a keyboard user, and a model driving an app with key events, could
/// never leave it. One local monitor for the whole app covers every such view,
/// in every window, panel and settings pane.
///
/// A view that takes text (`NSTextInputClient`: a text view, the field editor
/// while a field or a cell is being edited, a terminal) keeps Tab, which is a
/// character there; Control-Tab leaves those by their own handling.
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

    /// Moves the key view when `event` is a (Control-)Tab or Shift-Tab in a
    /// focused view that does not take typed text.
    @discardableResult
    public static func moveKeyView(for event: NSEvent) -> Bool {
        let flags = event.modifierFlags.intersection(.deviceIndependentFlagsMask)
            .subtracting([.capsLock, .numericPad, .function])
        // Control-Tab is the system's "move focus" in every view, so it leaves
        // as plain Tab does; Shift reverses either.
        let direction = flags.subtracting(.control)
        guard event.keyCode == tabKeyCode, direction.isEmpty || direction == .shift,
              let window = event.window,
              let view = window.firstResponder as? NSView,
              !(view is NSTextInputClient) else { return false }
        if direction == .shift {
            window.selectPreviousKeyView(view)
        } else {
            window.selectNextKeyView(view)
        }
        return true
    }

    private static let tabKeyCode: UInt16 = 48
}
