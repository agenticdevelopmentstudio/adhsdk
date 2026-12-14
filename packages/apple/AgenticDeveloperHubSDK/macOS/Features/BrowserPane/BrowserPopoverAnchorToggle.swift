import AppKit

/// Makes the button a transient popover opened from close it again.
///
/// A transient popover closes on the mouse-down of any click outside it,
/// before the button's action runs on the mouse-up, so a naive toggle would
/// close the popover and at once open it again. The popover's owner calls
/// ``noteClosing(by:anchor:)`` from `popoverWillClose`, and asks
/// ``closesOnAnchorClick(_:popover:)`` from the button's action.
///
/// A class, not a struct: closing the popover from
/// ``closesOnAnchorClick(_:popover:)`` calls `popoverWillClose` and so
/// ``noteClosing(by:anchor:)`` while the first call is still running, which
/// a mutating struct method would make an exclusivity violation (a crash).
@MainActor
final class BrowserPopoverAnchorToggle {

    /// The event number of the press on the anchor that closed the popover:
    /// the click it begins (its mouse-up carries the same number) closes it
    /// rather than opening it again, and no later click does.
    private(set) var closingPressNumber: Int?

    /// A fresh opening: nothing closed it yet.
    func reset() { closingPressNumber = nil }

    /// A click on the anchor: whether it is the toggle that closes the
    /// popover, so the caller does not open it again. True while the popover
    /// shows (it is closed now), and when the click's own press is what just
    /// closed it. The press is matched by event number, so a press released
    /// off the button (no action) leaves nothing that swallows a later click.
    func closesOnAnchorClick(_ event: NSEvent?, popover: NSPopover) -> Bool {
        if popover.isShown {
            popover.performClose(nil)
            return true
        }
        guard let pressNumber = closingPressNumber else { return false }
        closingPressNumber = nil
        guard let event, Self.isMouseEvent(event) else { return false }
        return event.eventNumber == pressNumber
    }

    /// Records whether `event`, the event closing the popover, is a press on
    /// `anchor`.
    func noteClosing(by event: NSEvent?, anchor: NSView?) {
        closingPressNumber = nil
        guard let event, event.type == .leftMouseDown,
              let anchor, let window = anchor.window, event.window === window,
              anchor.bounds.contains(anchor.convert(event.locationInWindow, from: nil)) else { return }
        closingPressNumber = event.eventNumber
    }

    private static func isMouseEvent(_ event: NSEvent) -> Bool {
        event.type == .leftMouseUp || event.type == .leftMouseDown
    }
}
