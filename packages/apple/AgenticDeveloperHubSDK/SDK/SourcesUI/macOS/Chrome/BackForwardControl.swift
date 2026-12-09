import AppKit

/// The `‹ ›` control: a momentary two-segment control rather than two buttons.
/// It is one control with one meaning — where in the trail you are — and the
/// shared, separated bezel is how System Settings and Xcode's editor say so
/// (`native-controls`).
///
/// It renders a trail; it does not keep one. The owner sets `canGoBack` and
/// `canGoForward` from its history (a `NavigationHistory`, typically) and
/// answers `onBack` / `onForward`. Used by the Settings window's toolbar and by
/// a document editor's navigation row.
///
/// With `showsHistoryMenu` it is `‹ [document] ›`: a middle segment that pops
/// down the trail itself, as a menu the owner builds in `historyMenu`.
@MainActor
public final class BackForwardControl: NSSegmentedControl {

    /// The segment that steps back.
    public static let backSegment = 0

    /// The segment that steps forward: the last one, after the history segment
    /// when there is one.
    public let forwardSegment: Int

    /// The segment that pops down the trail, or nil for a plain `‹ ›`.
    public let historySegment: Int?

    /// Builds the menu the history segment pops down, each time it is
    /// clicked. Items carry their own target and action.
    public var historyMenu: (() -> NSMenu?)?

    /// The enabled state of the history segment: whether there is a trail to
    /// list. Always false for a control without one.
    public var canShowHistory: Bool {
        get { historySegment.map { isEnabled(forSegment: $0) } ?? false }
        set { if let historySegment { setEnabled(newValue, forSegment: historySegment) } }
    }

    /// Called when the `‹` segment is clicked.
    public var onBack: (() -> Void)?

    /// Called when the `›` segment is clicked.
    public var onForward: (() -> Void)?

    /// The enabled state of the `‹` segment.
    public var canGoBack: Bool {
        get { isEnabled(forSegment: Self.backSegment) }
        set { setEnabled(newValue, forSegment: Self.backSegment) }
    }

    /// The enabled state of the `›` segment.
    public var canGoForward: Bool {
        get { isEnabled(forSegment: forwardSegment) }
        set { setEnabled(newValue, forSegment: forwardSegment) }
    }

    /// A control with every segment disabled until the owner says otherwise —
    /// a fresh trail has nowhere to go.
    public init(showsHistoryMenu: Bool = false) {
        historySegment = showsHistoryMenu ? 1 : nil
        forwardSegment = showsHistoryMenu ? 2 : 1
        super.init(frame: .zero)
        var symbols = [("chevron.backward", "Back"), ("chevron.forward", "Forward")]
        if showsHistoryMenu { symbols.insert(("doc", "Recent Documents"), at: 1) }
        segmentCount = symbols.count
        trackingMode = .momentary
        segmentStyle = .separated
        for (segment, (symbol, name)) in symbols.enumerated() {
            setImage(NSImage(systemSymbolName: symbol, accessibilityDescription: name), forSegment: segment)
            setToolTip(name, forSegment: segment)
            setEnabled(false, forSegment: segment)
        }
        setAccessibilityLabel("Back and forward")
        var slugs = ["back", "forward"]
        if showsHistoryMenu { slugs.insert("history", at: 1) }
        segmentElements = zip(symbols, slugs).enumerated().map { segment, entry in
            AccessibilitySegment(control: self, segment: segment, slug: entry.1, label: entry.0.1)
        }
        target = self
        action = #selector(segmentClicked(_:))
    }

    /// The segments as accessibility sees them. AppKit's own are faux
    /// `AXButton`s with no `AXIdentifier` and no title, so the control
    /// answers with these instead: each labelled with its segment's name and
    /// identified `<the control's identifier>.back`, `.history` or `.forward`,
    /// as the stepper's arrows are (`AccessibilityStepperArrow`).
    public private(set) var segmentElements: [AccessibilitySegment] = []

    public override func accessibilityChildren() -> [Any]? { segmentElements }

    /// The segment the keyboard is on, while the control is first responder.
    /// AppKit answers with its own segment element, which is no longer among
    /// the children, so an assistive app asking where focus is got nothing
    /// once Tab reached the control (full keyboard access): this answers with
    /// the matching `AccessibilitySegment` instead.
    public override var accessibilityFocusedUIElement: Any? {
        accessibilityAnswer(else: self) {
            guard let index = self.keyboardSegment else { return self }
            return self.segmentElements[index]
        }
    }

    /// Which segment the keyboard is on: AppKit's focused segment element's
    /// index, or the first enabled segment when AppKit does not say. Nil
    /// while the control is not first responder.
    var keyboardSegment: Int? {
        guard window?.firstResponder === self, !segmentElements.isEmpty else { return nil }
        let native = super.accessibilityChildren() ?? []
        if let index = native.firstIndex(where: { ($0 as? NSAccessibilityElement)?.isAccessibilityFocused() == true }),
           index < segmentElements.count {
            return index
        }
        return (0..<segmentCount).first { isEnabled(forSegment: $0) } ?? 0
    }

    /// Focus for an assistive app: the control becomes first responder, as
    /// Tab makes it, and the keyboard then moves between segments with the
    /// arrow keys.
    func focusForAccessibility() -> Bool {
        guard let window, canBecomeKeyView else { return false }
        return window.makeFirstResponder(self)
    }

    /// A point over a segment is that segment, so a hit test agrees with the
    /// children rather than reaching AppKit's own untagged ones.
    public override func accessibilityHitTest(_ point: NSPoint) -> Any? {
        accessibilityAnswer(else: self) {
            self.segmentElements.first { $0.accessibilityFrame().contains(point) } ?? self
        }
    }

    /// Where AppKit draws `segment`, in screen coordinates: the frame of its
    /// own accessibility element for that segment, which follows the
    /// `.separated` style's gaps and each segment's fitted width. AppKit's
    /// first segment can report the whole control's frame, so each frame is
    /// cut off where the next segment's begins (`clippedSegmentFrames`). An
    /// equal share of the bounds stands in only when AppKit has none.
    func screenFrame(ofSegment segment: Int) -> NSRect {
        let native = (super.accessibilityChildren() ?? []).map {
            ($0 as? NSAccessibilityElementProtocol)?.accessibilityFrame() ?? .zero
        }
        if native.count == segmentCount, !native.contains(where: \.isEmpty) {
            return Self.clippedSegmentFrames(native)[segment]
        }
        guard let window, segmentCount > 0 else { return .zero }
        let screen = window.convertToScreen(convert(bounds, to: nil))
        let width = screen.width / CGFloat(segmentCount)
        return NSRect(x: screen.minX + width * CGFloat(segment), y: screen.minY,
                      width: width, height: screen.height)
    }

    /// `frames`, left to right, each ending no later than the next begins, so
    /// no two segments claim the same point.
    nonisolated static func clippedSegmentFrames(_ frames: [NSRect]) -> [NSRect] {
        frames.enumerated().map { index, frame in
            guard index + 1 < frames.count, frame.maxX > frames[index + 1].minX,
                  frames[index + 1].minX > frame.minX else { return frame }
            var clipped = frame
            clipped.size.width = frames[index + 1].minX - frame.minX
            return clipped
        }
    }

    /// Each segment's identifier is this control's with the segment's slug
    /// after it, so it follows the control's whenever that is set.
    public override func setAccessibilityIdentifier(_ accessibilityIdentifier: String?) {
        super.setAccessibilityIdentifier(accessibilityIdentifier)
        for element in segmentElements { element.baseIdentifier = accessibilityIdentifier ?? "" }
    }

    @available(*, unavailable)
    public required init?(coder: NSCoder) {
        fatalError("init(coder:) is not supported")
    }

    /// Steps as a click on `segment` would, for an accessibility press: called
    /// directly, never through `sendAction`, which needs `NSApp` to route it.
    /// Back and forward step at once when the press arrives on the main
    /// thread, as AppKit's do; the history segment's menu, whose tracking loop
    /// would hold the press until the menu closed, and a press from any other
    /// thread are left to the main queue's next turn.
    nonisolated func pressSegment(_ segment: Int) {
        let control = self
        if Thread.isMainThread, MainActor.assumeIsolated({ segment != control.historySegment }) {
            MainActor.assumeIsolated { control.step(segment) }
        } else {
            DispatchQueue.main.async { MainActor.assumeIsolated { control.step(segment) } }
        }
    }

    @objc private func segmentClicked(_ sender: NSSegmentedControl) {
        // Named segments, not "0 or anything else": `selectedSegment` is -1
        // when the control has no selection, and a bare `else` turned that into
        // a forward step nobody asked for.
        step(sender.selectedSegment)
    }

    private func step(_ segment: Int) {
        if segment == Self.backSegment {
            onBack?()
        } else if segment == forwardSegment {
            onForward?()
        } else if segment == historySegment {
            showHistoryMenu()
        }
    }

    /// Pops the trail down under the history segment, from its left edge.
    private func showHistoryMenu() {
        guard let historySegment, let menu = historyMenu?(), !menu.items.isEmpty else { return }
        var x = bounds.width / CGFloat(segmentCount) * CGFloat(historySegment)
        if let window {
            let screen = screenFrame(ofSegment: historySegment)
            x = convert(window.convertFromScreen(screen), from: nil).minX
        }
        let y = isFlipped ? bounds.maxY + 4 : bounds.minY - 4
        menu.popUp(positioning: nil, at: NSPoint(x: x, y: y), in: self)
    }
}

/// One segment of a `BackForwardControl`: an `AXButton` over its share of the
/// control, labelled with the segment's name and identified
/// `<control identifier>.<slug>`, whose press is a click on the segment.
public final class AccessibilitySegment: NSAccessibilityElement {

    private weak var control: BackForwardControl?
    private let segment: Int
    private let slug: String
    /// The control's identifier, which the control keeps current.
    var baseIdentifier = ""
    private let label: String

    init(control: BackForwardControl, segment: Int, slug: String, label: String) {
        self.control = control
        self.segment = segment
        self.slug = slug
        self.label = label
        super.init()
    }

    public override func accessibilityRole() -> NSAccessibility.Role? { .button }

    /// Empty while the control has none, so an untagged control's segments
    /// stay visibly untagged rather than all answering `back` and `forward`.
    public override func accessibilityIdentifier() -> String {
        baseIdentifier.isEmpty ? "" : "\(baseIdentifier).\(slug)"
    }

    public override func accessibilityLabel() -> String? { label }

    public override func accessibilityTitle() -> String? { label }

    public override func accessibilityParent() -> Any? { control }

    public override func isAccessibilityElement() -> Bool { true }

    public override func isAccessibilityEnabled() -> Bool {
        guard let control else { return false }
        let segment = segment
        return accessibilityAnswer(else: false) { control.isEnabled && control.isEnabled(forSegment: segment) }
    }

    public override func accessibilityWindow() -> Any? {
        let control = control
        return accessibilityAnswer(else: nil) { control?.window }
    }

    public override func accessibilityTopLevelUIElement() -> Any? { accessibilityWindow() }

    /// Where AppKit draws the segment (`BackForwardControl.screenFrame`).
    /// Accessibility asks on the main thread; off it there is no frame to
    /// read safely, so the answer is empty.
    public override func accessibilityFrame() -> NSRect {
        guard let control, Thread.isMainThread else { return .zero }
        let owner = control
        let segment = segment
        return MainActor.assumeIsolated { owner.screenFrame(ofSegment: segment) }
    }

    /// Focused while the keyboard is on this segment (`keyboardSegment`).
    public override func isAccessibilityFocused() -> Bool {
        guard let control else { return false }
        let segment = segment
        return accessibilityAnswer(else: false) { control.keyboardSegment == segment }
    }

    /// Settable focus: the control takes the keyboard, as Tab gives it.
    public override func setAccessibilityFocused(_ focused: Bool) {
        guard focused, let control else { return }
        _ = accessibilityAnswer(else: false) { control.focusForAccessibility() }
    }

    public override func isAccessibilitySelectorAllowed(_ selector: Selector) -> Bool {
        if selector == #selector(setAccessibilityFocused(_:)) { return true }
        return super.isAccessibilitySelectorAllowed(selector)
    }

    public override func accessibilityPerformPress() -> Bool {
        guard isAccessibilityEnabled(), let control else { return false }
        control.pressSegment(segment)
        return true
    }
}
