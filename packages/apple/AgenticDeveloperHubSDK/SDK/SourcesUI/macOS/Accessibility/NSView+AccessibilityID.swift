import AppKit

// Moved down from AgenticDeveloperHubSDKMacOS. Chrome views in this framework have to
// be addressable by UI tests, and this framework cannot import the one that
// used to own the helper. Every previous call site still resolves it: the two
// AgenticDeveloperHubSDK macOS frameworks `@_exported import AgenticDeveloperHubSDKUI`.

extension NSView {
    @discardableResult
    public func accessibilityID(_ identifier: String) -> Self {
        setAccessibilityIdentifier(identifier)
        return self
    }
}

extension NSMenuItem {
    @discardableResult
    public func accessibilityID(_ identifier: String) -> Self {
        setAccessibilityIdentifier(identifier)
        return self
    }
}

extension NSWindow {
    @discardableResult
    public func accessibilityID(_ identifier: String) -> Self {
        setAccessibilityIdentifier(identifier)
        return self
    }
}

extension NSStepper {
    /// Tags a stepper and both of its arrows: the stepper and its cell (the
    /// `AXIncrementor`) `<identifier>`, the arrows `<identifier>.increment`
    /// and `<identifier>.decrement`, labelled "Increase <subject>" and
    /// "Decrease <subject>". The stepper and its cell share one label: a
    /// caller's, set on either before the call, or else the subject,
    /// capitalized ("Top padding").
    ///
    /// The arrows are not views. AppKit's own (`NSAccessibilityStepperArrowButton`)
    /// are older faux elements whose attribute list has no `AXIdentifier`: an
    /// identifier set on one is kept in process and never reaches the
    /// accessibility tree (read live through `AXUIElement` on 2026-12-06,
    /// where the label set beside it did arrive). So the stepper's cell is
    /// replaced by an `AccessibilityIdentifiedStepperCell`, whose arrows are
    /// its own elements, each answering its identifier, label, frame and
    /// press. Call it once the stepper is configured: the new cell takes the
    /// old one's range, increment, wrapping, value, target and action.
    @discardableResult
    public func accessibilityID(_ identifier: String, arrowsFor subject: String) -> Self {
        let identified: AccessibilityIdentifiedStepperCell
        if let existing = cell as? AccessibilityIdentifiedStepperCell {
            identified = existing
        } else {
            let old = cell as? NSStepperCell
            let (savedTarget, savedAction, savedTag, savedEnabled) = (target, action, tag, isEnabled)
            identified = AccessibilityIdentifiedStepperCell()
            if let old {
                identified.minValue = old.minValue
                identified.maxValue = old.maxValue
                identified.increment = old.increment
                identified.valueWraps = old.valueWraps
                identified.autorepeat = old.autorepeat
                identified.controlSize = old.controlSize
                identified.doubleValue = old.doubleValue
                // A label or help a caller put on the old cell is the
                // caller's, and must outlive the swap.
                identified.setAccessibilityLabel(old.accessibilityLabel())
                identified.setAccessibilityHelp(old.accessibilityHelp())
            }
            cell = identified
            target = savedTarget
            action = savedAction
            tag = savedTag
            isEnabled = savedEnabled
        }
        identified.identifyArrows(of: self, identifier: identifier, subject: subject)
        setAccessibilityIdentifier(identifier)
        identified.setAccessibilityIdentifier(identifier)
        // The stepper itself is icon-only too. It and the AXIncrementor (its
        // cell) take one label: a caller's, on either of them, wins; otherwise
        // the subject. A label this helper set earlier is not a caller's, so a
        // second call with a new subject relabels both.
        let current = accessibilityLabel() ?? ""
        let callerLabel = current.isEmpty || current == identified.subjectLabel ? nil : current
        let label = callerLabel ?? Self.displayLabel(subject)
        identified.subjectLabel = callerLabel == nil ? label : nil
        setAccessibilityLabel(label)
        identified.setAccessibilityLabel(label)
        return self
    }

    /// The subject as a label: its first letter upper-cased ("top padding" →
    /// "Top padding"), unless its first word is already mixed case ("iCloud",
    /// "iOS"), which is left as written.
    static func displayLabel(_ subject: String) -> String {
        let firstWord = subject.prefix { !$0.isWhitespace }
        if firstWord.dropFirst().contains(where: \.isUppercase) { return subject }
        return subject.prefix(1).uppercased() + subject.dropFirst()
    }
}

/// A stepper cell whose two arrows carry accessibility identifiers. See
/// `NSStepper.accessibilityID(_:arrowsFor:)`.
open class AccessibilityIdentifiedStepperCell: NSStepperCell {

    /// The increment arrow, then the decrement arrow; empty until
    /// `identifyArrows` runs, when the cell answers as AppKit's does.
    public private(set) var arrows: [AccessibilityStepperArrow] = []

    /// The label `accessibilityID(_:arrowsFor:)` made from its subject, or
    /// nil when the label in place is a caller's.
    var subjectLabel: String?

    func identifyArrows(of stepper: NSStepper, identifier: String, subject: String) {
        arrows = [
            AccessibilityStepperArrow(stepper: stepper, cell: self, increments: true,
                                      identifier: "\(identifier).increment", label: "Increase \(subject)"),
            AccessibilityStepperArrow(stepper: stepper, cell: self, increments: false,
                                      identifier: "\(identifier).decrement", label: "Decrease \(subject)"),
        ]
    }

    open override func accessibilityChildren() -> [Any]? {
        arrows.isEmpty ? super.accessibilityChildren() : arrows
    }

    open override func accessibilityIncrementButton() -> Any? {
        arrows.first ?? super.accessibilityIncrementButton()
    }

    open override func accessibilityDecrementButton() -> Any? {
        arrows.last ?? super.accessibilityDecrementButton()
    }

    // AppKit may ask the cell through the older attribute protocol, which
    // NSStepperCell answers itself, so the arrows are given there too.
    @available(macOS, deprecated: 10.10, message: "AppKit's attribute-based accessibility protocol")
    open override func accessibilityAttributeValue(_ attribute: NSAccessibility.Attribute) -> Any? {
        let arrows = accessibilityAnswer(else: [AccessibilityStepperArrow]()) { self.arrows }
        guard !arrows.isEmpty else { return super.accessibilityAttributeValue(attribute) }
        switch attribute {
        case .children, NSAccessibility.Attribute(rawValue: "AXChildrenInNavigationOrder"): return arrows
        case .incrementButton: return arrows[0]
        case .decrementButton: return arrows[1]
        default: return super.accessibilityAttributeValue(attribute)
        }
    }
}

/// One arrow of an `AccessibilityIdentifiedStepperCell`: an `AXButton` with
/// subrole `AXIncrementArrow` or `AXDecrementArrow`, over its half of the
/// stepper, whose press steps the value and sends the stepper's action, as a
/// click on the arrow does.
public final class AccessibilityStepperArrow: NSAccessibilityElement {

    private weak var stepper: NSStepper?
    private weak var cell: NSCell?
    private let increments: Bool
    private let identifier: String
    private let label: String

    init(stepper: NSStepper, cell: NSCell, increments: Bool, identifier: String, label: String) {
        self.stepper = stepper
        self.cell = cell
        self.increments = increments
        self.identifier = identifier
        self.label = label
        super.init()
    }

    public override func accessibilityRole() -> NSAccessibility.Role? { .button }

    public override func accessibilitySubrole() -> NSAccessibility.Subrole? {
        increments ? .incrementArrow : .decrementArrow
    }

    public override func accessibilityIdentifier() -> String { identifier }

    public override func accessibilityLabel() -> String? { label }

    public override func accessibilityParent() -> Any? { cell ?? stepper }

    public override func isAccessibilityElement() -> Bool { true }

    public override func isAccessibilityEnabled() -> Bool {
        let stepper = stepper
        return accessibilityAnswer(else: false) { stepper?.isEnabled ?? false }
    }

    public override func accessibilityWindow() -> Any? {
        let stepper = stepper
        return accessibilityAnswer(else: nil) { stepper?.window }
    }

    public override func accessibilityTopLevelUIElement() -> Any? { accessibilityWindow() }

    /// The arrow's half of the stepper in screen coordinates (y up): the
    /// increment arrow is the top half.
    public override func accessibilityFrame() -> NSRect {
        guard let stepper else { return .zero }
        let increments = increments
        return accessibilityAnswer(else: .zero) {
            guard let window = stepper.window else { return .zero }
            let screen = window.convertToScreen(stepper.convert(stepper.bounds, to: nil))
            let half = screen.height / 2
            return NSRect(x: screen.minX, y: increments ? screen.minY + half : screen.minY,
                          width: screen.width, height: half)
        }
    }

    public override func accessibilityPerformPress() -> Bool {
        guard let stepper else { return false }
        let increments = increments
        let stepped = accessibilityAnswer(else: false) {
            guard stepper.isEnabled else { return false }
            var value = stepper.doubleValue + (increments ? stepper.increment : -stepper.increment)
            if value > stepper.maxValue { value = stepper.valueWraps ? stepper.minValue : stepper.maxValue }
            if value < stepper.minValue { value = stepper.valueWraps ? stepper.maxValue : stepper.minValue }
            stepper.doubleValue = value
            stepper.sendAction(stepper.action, to: stepper.target)
            return true
        }
        if stepped, let cell { NSAccessibility.post(element: cell, notification: .valueChanged) }
        return stepped
    }
}

/// A tab whose button carries an accessibility identifier.
///
/// An `NSTabView`'s tab buttons reach accessibility as the `NSTabViewItem`s
/// themselves (`AXRadioButton`, subrole `AXTabButton`), through AppKit's older
/// attribute-based protocol: an item has no `setAccessibilityIdentifier`, so
/// the only way to give its button one is to answer `AXIdentifier` from the
/// item. A UI test can then press a tab by identifier rather than by its
/// title, which is the user's wording and free to change.
open class AccessibilityIdentifiedTabViewItem: NSTabViewItem {

    /// What the tab's button answers for `AXIdentifier`.
    public var accessibilityIdentifierValue: String?

    public convenience init(identifier: String, accessibilityID: String) {
        self.init(identifier: identifier)
        accessibilityIdentifierValue = accessibilityID
    }

    // AppKit's attribute protocol is deprecated, and it is the only way to give
    // a tab item's button an identifier (above): the overrides are marked
    // deprecated too, so their `super` calls raise no warning.
    @available(macOS, deprecated: 10.10, message: "AppKit's attribute-based accessibility protocol")
    open override func accessibilityAttributeNames() -> [NSAccessibility.Attribute] {
        let names = super.accessibilityAttributeNames()
        return names.contains(.identifier) ? names : names + [.identifier]
    }

    @available(macOS, deprecated: 10.10, message: "AppKit's attribute-based accessibility protocol")
    open override func accessibilityAttributeValue(_ attribute: NSAccessibility.Attribute) -> Any? {
        if attribute == .identifier, let accessibilityIdentifierValue { return accessibilityIdentifierValue }
        return super.accessibilityAttributeValue(attribute)
    }
}

/// Answers an accessibility request from AppKit state, which is the main
/// actor's: `body` runs on the main actor when the request arrives on the main
/// thread, as AppKit's do, and `fallback` answers one from any other thread,
/// where that state cannot be read safely.
///
/// Under the macOS 27 SDK the accessibility overrides of
/// `NSAccessibilityElement`, and of `NSCell`'s and `NSControl`'s older
/// attribute protocol, are not main-actor isolated, while the controls they
/// describe are. The Box carries `body` and its answer across
/// `MainActor.assumeIsolated`, whose closure may capture only Sendable values.
func accessibilityAnswer<T>(else fallback: @autoclosure () -> T, _ body: @escaping @MainActor () -> T) -> T {
    guard Thread.isMainThread else { return fallback() }
    let box = AccessibilityAnswerBox(body)
    MainActor.assumeIsolated { box.answer = box.body() }
    return box.answer ?? fallback()
}

private final class AccessibilityAnswerBox<T>: @unchecked Sendable {
    let body: @MainActor () -> T
    var answer: T?

    init(_ body: @escaping @MainActor () -> T) { self.body = body }
}

public enum AccessibilityID {
    /// Lowercase-kebab id derived from a human or camelCase title.
    /// Splits on whitespace, punctuation, *and* camelCase boundaries
    /// (`aiChat` → `ai-chat`, `Session Window` → `session-window`).
    public static func slug(_ title: String) -> String {
        var spaced = ""
        var previous: Character?
        for character in title {
            if character.isUppercase, let prev = previous, prev.isLowercase {
                spaced.append(" ")
            }
            spaced.append(character)
            previous = character
        }
        return spaced.lowercased()
            .components(separatedBy: CharacterSet.alphanumerics.inverted)
            .filter { !$0.isEmpty }
            .joined(separator: "-")
    }
}
