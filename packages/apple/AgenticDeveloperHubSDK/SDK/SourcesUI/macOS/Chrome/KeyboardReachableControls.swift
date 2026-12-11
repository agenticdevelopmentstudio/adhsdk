import AppKit

/// Whether the keyboard should reach every control, buttons included: the
/// system's Full Keyboard Access (Keyboard navigation, `AppleKeyboardUIMode`
/// with bit 2 set).
///
/// `NSApp.isFullKeyboardAccessEnabled` answers for the global setting. The
/// same key given as a launch argument (`-AppleKeyboardUIMode 2` or `0`,
/// which a driven check passes so it need not change the machine's setting)
/// decides for this app alone, on or off, whatever the global setting says:
/// AppKit's own buttons ignore the argument, which is why the chrome's
/// buttons and Tab's own walk (`KeyViewNavigation`) ask here.
@MainActor
public enum FullKeyboardAccess {
    /// A test's answer in place of the system's; `nil` asks the system.
    public static var override: Bool?

    public static var isEnabled: Bool {
        if let override { return override }
        if let mode = launchArgumentMode { return mode & 2 != 0 }
        if let app = NSApp, app.isFullKeyboardAccessEnabled { return true }
        return UserDefaults.standard.integer(forKey: modeKey) & 2 != 0
    }

    /// The mode given as a launch argument, or `nil` when there is none.
    public static var launchArgumentMode: Int? {
        mode(in: UserDefaults.standard.volatileDomain(forName: UserDefaults.argumentDomain))
    }

    /// The mode in a defaults domain (`-AppleKeyboardUIMode 0` arrives as the
    /// text "0"), or `nil` when the domain does not set it.
    static func mode(in domain: [String: Any]) -> Int? {
        switch domain[modeKey] {
        case let mode as Int: return mode
        case let mode as NSNumber: return mode.intValue
        case let mode as String: return Int(mode.trimmingCharacters(in: .whitespaces))
        default: return nil
        }
    }

    /// One line for the log saying what the app sees and where it came from,
    /// so a driven check can record the mode a launch actually ran under.
    public static var summary: String {
        let source = launchArgumentMode.map { "argument \($0)" } ?? "system"
        return "full keyboard access \(isEnabled ? "on" : "off") (\(source))"
    }

    /// Whether `event` is a click, which must not move the keyboard: a click
    /// on a pane's Close button leaves the typing where it was, as a click on
    /// a tab does.
    static func isClick(_ event: NSEvent?) -> Bool {
        switch event?.type {
        case .leftMouseDown?, .rightMouseDown?, .otherMouseDown?: return true
        default: return false
        }
    }

    /// Whether a control that is `enabled` and in the window should take the
    /// focus now: with full keyboard access, unless a click is asking.
    static func reaches(_ control: NSControl) -> Bool {
        isEnabled && control.isEnabled && !control.refusesFirstResponder && !isClick(NSApp?.currentEvent)
    }

    private static let modeKey = "AppleKeyboardUIMode"
}

/// A button that Tab reaches whenever full keyboard access is on (system wide
/// or for this app, `FullKeyboardAccess`), and that Space presses once it has
/// the focus. A click presses it without taking the keyboard. The pane chrome,
/// the toolbars, the tab strips' close buttons and the git window's commit and
/// diff controls are these, so a keyboard walk reaches every one of them.
@MainActor
open class KeyboardReachableButton: NSButton {
    /// Whether an accessibility press (AXPress) is answered before the button
    /// is clicked, the click following on the next turn of the run loop.
    ///
    /// `performClick` keeps the button lit by running the event loop for a
    /// moment in an active app, and that loop runs every block already on the
    /// main queue, so an action that defers its work (a popover built on the
    /// next turn) still did that work inside the accessibility request. A
    /// button whose action opens something slow to build sets this, and the
    /// client's press returns at once.
    public var answersAccessibilityPressFirst = false

    open override class var cellClass: AnyClass? {
        get { KeyboardReachableButtonCell.self }
        set { super.cellClass = newValue }
    }

    open override var acceptsFirstResponder: Bool {
        FullKeyboardAccess.reaches(self)
            || (super.acceptsFirstResponder && !FullKeyboardAccess.isClick(NSApp?.currentEvent))
    }

    open override var canBecomeKeyView: Bool {
        if FullKeyboardAccess.reaches(self), !isHiddenOrHasHiddenAncestor { return true }
        return super.canBecomeKeyView
    }

    /// Space presses, as it does a focused button with the system setting on.
    open override func keyDown(with event: NSEvent) {
        if event.charactersIgnoringModifiers == " ",
           event.modifierFlags.intersection([.command, .control, .option]).isEmpty, isEnabled {
            performClick(nil)
            return
        }
        super.keyDown(with: event)
    }

    open override func becomeFirstResponder() -> Bool {
        noteFocusRingMaskChanged()
        return super.becomeFirstResponder()
    }

    open override func resignFirstResponder() -> Bool {
        noteFocusRingMaskChanged()
        return super.resignFirstResponder()
    }
}

/// `KeyboardReachableButton`'s cell: an accessibility press reaches the cell,
/// not the button, so the cell answers it first when the button asks
/// (`answersAccessibilityPressFirst`).
@MainActor
final class KeyboardReachableButtonCell: NSButtonCell {
    override func accessibilityPerformPress() -> Bool {
        guard let button = controlView as? KeyboardReachableButton,
              button.answersAccessibilityPressFirst else { return super.accessibilityPerformPress() }
        guard button.isEnabled, !button.isHiddenOrHasHiddenAncestor, button.window != nil else { return false }
        // The run loop's own queue, not the main dispatch queue: a caller
        // already running on that queue would hold it back.
        RunLoop.main.perform { [weak button] in
            MainActor.assumeIsolated { button?.performClick(nil) }
        }
        return true
    }
}

/// A segmented control that Tab reaches whenever full keyboard access is on,
/// where the left and right arrows pick the previous or next segment and
/// Space picks the next one (a one-of-many control) or presses the selected
/// one (a momentary one). A click picks without taking the keyboard.
@MainActor
open class KeyboardReachableSegmentedControl: NSSegmentedControl {
    open override var acceptsFirstResponder: Bool {
        FullKeyboardAccess.reaches(self)
            || (super.acceptsFirstResponder && !FullKeyboardAccess.isClick(NSApp?.currentEvent))
    }

    open override var canBecomeKeyView: Bool {
        if FullKeyboardAccess.reaches(self), !isHiddenOrHasHiddenAncestor { return true }
        return super.canBecomeKeyView
    }

    open override func keyDown(with event: NSEvent) {
        guard isEnabled, segmentCount > 0,
              event.modifierFlags.intersection([.command, .control, .option]).isEmpty else {
            return super.keyDown(with: event)
        }
        switch event.specialKey {
        case .leftArrow?: return step(by: -1)
        case .rightArrow?: return step(by: 1)
        default: break
        }
        if event.charactersIgnoringModifiers == " " {
            if trackingMode == .momentary || trackingMode == .momentaryAccelerator {
                sendAction(action, to: target)
            } else {
                step(by: 1)
            }
            return
        }
        super.keyDown(with: event)
    }

    /// Selects the enabled segment `delta` places from the selected one,
    /// wrapping, and sends the action as a click would.
    public func step(by delta: Int) {
        guard segmentCount > 0 else { return }
        var index = selectedSegment < 0 ? (delta > 0 ? -1 : segmentCount) : selectedSegment
        for _ in 0..<segmentCount {
            index = (index + delta + segmentCount) % segmentCount
            if isEnabled(forSegment: index) { break }
        }
        guard isEnabled(forSegment: index) else { return }
        selectedSegment = index
        sendAction(action, to: target)
    }

    open override func becomeFirstResponder() -> Bool {
        noteFocusRingMaskChanged()
        return super.becomeFirstResponder()
    }

    open override func resignFirstResponder() -> Bool {
        noteFocusRingMaskChanged()
        return super.resignFirstResponder()
    }
}

/// A pop-up button that Tab reaches whenever full keyboard access is on, and
/// that Space (or the down arrow) opens once it has the focus, as AppKit's own
/// pop-up does with the system setting on. A click opens it without taking
/// the keyboard. The Git pull request form's base branch and the rebase
/// editor's action column are these.
@MainActor
open class KeyboardReachablePopUpButton: NSPopUpButton {
    open override var acceptsFirstResponder: Bool {
        FullKeyboardAccess.reaches(self)
            || (super.acceptsFirstResponder && !FullKeyboardAccess.isClick(NSApp?.currentEvent))
    }

    open override var canBecomeKeyView: Bool {
        if FullKeyboardAccess.reaches(self), !isHiddenOrHasHiddenAncestor { return true }
        return super.canBecomeKeyView
    }

    /// Space and the down arrow open the menu; everything else is AppKit's.
    open override func keyDown(with event: NSEvent) {
        if isEnabled, event.modifierFlags.intersection([.command, .control, .option]).isEmpty,
           event.charactersIgnoringModifiers == " " || event.specialKey == .downArrow {
            openMenu()
            return
        }
        super.keyDown(with: event)
    }

    /// Opens the menu as a click does. A seam for tests, which must never track a menu.
    open func openMenu() {
        performClick(nil)
    }

    open override func becomeFirstResponder() -> Bool {
        noteFocusRingMaskChanged()
        return super.becomeFirstResponder()
    }

    open override func resignFirstResponder() -> Bool {
        noteFocusRingMaskChanged()
        return super.resignFirstResponder()
    }
}
