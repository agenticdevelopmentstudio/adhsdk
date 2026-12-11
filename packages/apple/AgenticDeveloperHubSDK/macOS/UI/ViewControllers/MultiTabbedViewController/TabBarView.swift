import AppKit
import AgenticDeveloperHubSDKCore
import AgenticDeveloperHubSDKCoreMacOS

/// Edge-aligned tab bar header for `MultiTabbedViewController`. Renders one
/// pill-style button per tab inside an `NSStackView` whose orientation
/// follows the bar's `Edge`. Calls back to its owner via closures so it
/// stays decoupled from the controller's public API.
@MainActor
final class TabBarView: NSView {

    /// The bar's narrow dimension — height for top/bottom, width for
    /// left/right — when nothing hosted in it asks for more.
    static func preferredThickness(for edge: Edge) -> CGFloat {
        switch edge {
        case .top, .bottom: return 28
        case .left, .right: return 140
        }
    }

    /// The gap between an item and the *outer* side of the bar — the window
    /// side. The workspace side gets none: an item is flush against it, which
    /// is what lets a tab read as attached to the workspace rather than as a
    /// chip floating in a bar of its own.
    static let outerPadding: CGFloat = 6

    /// The gap at each end of the bar, along the direction it lays items out.
    static let endPadding: CGFloat = 8

    /// The gap between two items along the bar — on every edge, a vertical
    /// bar's column of cards included.
    static let itemSpacing: CGFloat = 4

    /// Where the first item begins, measured along the bar from its start —
    /// the top of a left or right bar, the leading edge of a top or bottom
    /// one.
    ///
    /// `endPadding` unless a host says otherwise. A host whose workspace has
    /// chrome of its own can line the first tab up with it, and the bar stays
    /// ignorant of what it is lining up with.
    var startInset: CGFloat = TabBarView.endPadding {
        didSet { applyEdgeInsets() }
    }

    /// Whether title tabs carry a close button. Off for a bar whose tabs are
    /// fixed views of one thing (a source and its preview) rather than
    /// documents that come and go.
    var showsCloseButtons = true {
        didSet {
            guard showsCloseButtons != oldValue else { return }
            rebuildButtons()
        }
    }

    /// A control in front of the first tab — a + for a new tab, say — at
    /// `startInset`, centred on the tabs across the bar, with the tabs
    /// starting `itemSpacing` after it. Top and bottom bars only.
    var leadingAccessory: NSView? {
        didSet {
            guard leadingAccessory !== oldValue else { return }
            precondition(leadingAccessory == nil || !edge.isVertical, "a leading accessory needs a horizontal bar")
            oldValue?.removeFromSuperview()
            installLeadingAccessory()
        }
    }

    /// A control right after the last tab — a browser's + — centred on the
    /// tabs across the bar and following the row as tabs come and go. Top and
    /// bottom bars only. The tabs stop short of the bar's end by its width, so
    /// a crowded row never runs underneath it.
    var trailingAccessory: NSView? {
        didSet {
            guard trailingAccessory !== oldValue else { return }
            precondition(trailingAccessory == nil || !edge.isVertical, "a trailing accessory needs a horizontal bar")
            oldValue?.removeFromSuperview()
            if let accessory = trailingAccessory {
                accessory.translatesAutoresizingMaskIntoConstraints = false
                addSubview(accessory)
            }
            pinTrailingAccessory()
            applyEdgeInsets()
        }
    }

    private var trailingAccessoryConstraints: [NSLayoutConstraint] = []

    private var stackLeading: NSLayoutConstraint?
    private var accessoryConstraints: [NSLayoutConstraint] = []
    private var accessoryLeading: NSLayoutConstraint?

    let edge: Edge

    // MARK: - Tab metadata

    struct ItemModel {
        let id: UUID
        var item: TabItem
        /// What the tab's button identifiers carry (`Tab.accessibilityScope`):
        /// a fixed key, or the id's string.
        var accessibilityScope: String

        init(id: UUID, item: TabItem, accessibilityScope: String? = nil) {
            self.id = id
            self.item = item
            self.accessibilityScope = accessibilityScope ?? id.uuidString
        }
    }

    // MARK: - Callbacks (set by MultiTabbedViewController)

    var onSelect: ((UUID) -> Void)?
    var onClose: ((UUID) -> Void)?
    /// Fires after the user finishes dragging a tab to a new index. The
    /// stack view's underlying order is the source of truth before this
    /// call.
    var onReorder: ((UUID, Int) -> Void)?

    // MARK: - State

    private(set) var items: [ItemModel] = []
    private(set) var selectedID: UUID?

    // MARK: - Subviews

    private let stack = NSStackView()
    private var buttons: [UUID: TabButton] = [:]

    /// The controller `rebuildButtons()` parents hosted view controllers to
    /// — set by `MultiTabbedViewController` right after it creates the bar.
    weak var hostController: NSViewController?
    private(set) var thicknessConstraint: NSLayoutConstraint?
    private var hostedControllers: [UUID: NSViewController] = [:]
    private var hostViews: [UUID: TabItemHostView] = [:]

    // MARK: - Init

    init(edge: Edge) {
        self.edge = edge
        super.init(frame: .zero)
        setUp()
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    private func setUp() {
        translatesAutoresizingMaskIntoConstraints = false

        // Padding on the outer side only, so items meet the workspace side of
        // the bar — see `outerPadding`. The cross-axis alignment is set to
        // that same workspace side rather than to the centre, so the
        // alignment constraints NSStackView installs agree with the explicit
        // cross-axis pins in `rebuildButtons()` instead of fighting them.
        switch edge {
        case .top:
            stack.orientation = .horizontal
            stack.alignment = .bottom
        case .bottom:
            stack.orientation = .horizontal
            stack.alignment = .top
        case .left:
            stack.orientation = .vertical
            stack.alignment = .trailing
        case .right:
            stack.orientation = .vertical
            stack.alignment = .leading
        }
        applyEdgeInsets()
        stack.spacing = Self.itemSpacing
        stack.translatesAutoresizingMaskIntoConstraints = false

        wantsLayer = true
        observeTheme { bar, palette in
            // The backdrop a tab sits on, a plane below the `.surface` an
            // inactive tab paints — otherwise a tab is the same colour as its
            // bar and only its border has any shape. There is no divider
            // along the workspace side: the workspace draws its own outline,
            // and the tabs break through it, which is what makes them read as
            // part of it.
            bar.layer?.backgroundColor = palette.nsColor(.windowBackground).cgColor
        }

        addSubview(stack)

        let thickness = Self.preferredThickness(for: edge)

        switch edge {
        case .top, .bottom:
            let leading = stack.leadingAnchor.constraint(equalTo: leadingAnchor)
            stackLeading = leading
            NSLayoutConstraint.activate([
                makeThicknessConstraint(thickness),
                stack.topAnchor.constraint(equalTo: topAnchor),
                leading,
                stack.trailingAnchor.constraint(equalTo: trailingAnchor),
                stack.bottomAnchor.constraint(equalTo: bottomAnchor)
            ])
        case .left, .right:
            NSLayoutConstraint.activate([
                makeThicknessConstraint(thickness),
                stack.topAnchor.constraint(equalTo: topAnchor),
                // Pack buttons from the top; the leftover column height
                // stays empty instead of stretching the buttons.
                stack.bottomAnchor.constraint(lessThanOrEqualTo: bottomAnchor),
                stack.leadingAnchor.constraint(equalTo: leadingAnchor),
                stack.trailingAnchor.constraint(equalTo: trailingAnchor)
            ])
        }
    }

    /// Builds this edge's height/width constraint and keeps it, so later
    /// hosted-item growth (`updateThickness()`) is a constant update rather
    /// than a teardown.
    private func makeThicknessConstraint(_ constant: CGFloat) -> NSLayoutConstraint {
        let constraint = edge == .top || edge == .bottom
            ? heightAnchor.constraint(equalToConstant: constant)
            : widthAnchor.constraint(equalToConstant: constant)
        thicknessConstraint = constraint
        return constraint
    }

    // MARK: - Public mutation

    func setItems(_ items: [ItemModel], selectedID: UUID?) {
        self.items = items
        self.selectedID = selectedID
        rebuildButtons()
    }

    func setSelected(_ id: UUID?) {
        selectedID = id
        for (buttonID, button) in buttons {
            button.isHighlighted = (buttonID == id)
        }
        for (itemID, controller) in hostedControllers {
            (controller as? TabBarHostedItem)?.isHighlighted = (itemID == id)
        }
        for (itemID, host) in hostViews {
            host.isSelected = (itemID == id)
        }
        applyStackOrder()
    }

    /// Tells every hosted item how far it stands from the selected one, and on
    /// a bar whose cards overlap, puts them in front-to-back order.
    private func applyStackOrder() {
        let selected = items.firstIndex { $0.id == selectedID }
        // Nothing selected: no card is in front, so all of them stand the same
        // single step back.
        let depths = items.indices.map { index in selected.map { abs(index - $0) } ?? 1 }

        // Z-order first, depths second, and the order is load-bearing: raising
        // a card re-inserts its view, which cancels whatever animation is
        // running inside it. Told its depth afterwards, each card animates from
        // a stack that has already finished rearranging itself.
        if edge.isVertical {
            // Raising them deepest-first leaves the card in front last in
            // `subviews`, which is both the last drawn and the first
            // hit-tested — so on the strip where two cards overlap, the click
            // lands on the one the user can see. Ties are ordered by position
            // for the sake of repeatability; two cards at the same depth sit
            // either side of the selected one and never overlap each other.
            let backToFront = items.indices.sorted {
                depths[$0] == depths[$1] ? $0 > $1 : depths[$0] > depths[$1]
            }
            for index in backToFront {
                guard let view = hostViews[items[index].id] else { continue }
                stack.addSubview(view, positioned: .above, relativeTo: nil)
            }
        }

        for (index, item) in items.enumerated() {
            (hostedControllers[item.id] as? TabBarStackedItem)?.stackDepth = depths[index]
        }
    }

    /// The caller (`MultiTabbedViewController.renameTab`) already refuses to
    /// call this for a `.viewController` item, so there is nothing left to
    /// guard against here.
    func renameItem(id: UUID, title: String) {
        if let idx = items.firstIndex(where: { $0.id == id }) {
            items[idx].item = .title(title)
            buttons[id]?.title = title
        }
    }

    /// A tab chosen from the keyboard: select it, then put the focus back
    /// on that tab. Selecting rebuilds the bar's tab views and swaps the
    /// content below, and the content taken away can take the focus with
    /// it, leaving it on a bare split view; a keyboard user who chose a tab
    /// is still on the tab bar.
    private func selectKeepingFocus(_ id: UUID) {
        onSelect?(id)
        guard let window, let tab: NSView = buttons[id] ?? hostViews[id],
              tab.window === window, window.firstResponder !== tab else { return }
        window.makeFirstResponder(tab)
    }

    // MARK: - Building

    private func rebuildButtons() {
        // Captured before the stack is torn down below, so the reconciliation
        // loop can tell whether a hosted controller's view is still sitting
        // in the wrapper *this bar* gave it, as opposed to one another bar
        // handed it in the meantime (see the loop's comment).
        let previousHostViews = hostViews

        for view in stack.arrangedSubviews { view.removeFromSuperview() }
        buttons.removeAll()
        hostViews.removeAll()

        // Reconcile hosted children against the new items on both id *and*
        // payload: an id that is gone, or whose `.viewController` payload
        // changed identity (or reverted to `.title`), gets its old
        // controller torn down here — otherwise it stays parented forever
        // and keeps inflating `updateThickness()`.
        var currentControllers: [UUID: NSViewController] = [:]
        for item in items {
            guard case let .viewController(controller) = item.item else { continue }
            currentControllers[item.id] = controller
        }
        for (id, oldController) in hostedControllers where currentControllers[id] !== oldController {
            // A cross-edge move (insert on the new edge before removing from
            // the old one, since there is no edge-to-edge `moveTab`) already
            // reparents this controller's view onto the *new* bar's wrapper
            // when that bar rebuilds first — so by the time this bar notices
            // the id is gone, `oldController.view`'s superview is the other
            // bar's wrapper, not the one this bar itself handed it a moment
            // ago. Tearing it down here as well would rip the view out of
            // the new bar's display and cut the controller's
            // `preferredContentSizeDidChange` routing, so only tear down a
            // controller this bar's own (now-detached) wrapper still held.
            if oldController.view.superview === previousHostViews[id] {
                oldController.view.removeFromSuperview()
                oldController.removeFromParent()
            }
            hostedControllers[id] = nil
        }
        // The bar takes its new thickness before any item is pinned across
        // it. In a window each constraint is solved as it is activated, so a
        // pin made while the bar still had its old (or default) thickness was
        // unsatisfiable against a taller card, and AppKit broke one of the
        // card's own constraints (its status icon's height) to recover, which
        // stayed broken after the bar grew.
        hostedControllers.merge(currentControllers) { _, new in new }
        updateThickness()

        for item in items {
            let view: NSView
            switch item.item {
            case let .title(title):
                let button = TabButton(id: item.id, title: title, showsCloseButton: showsCloseButtons,
                                       accessibilityScope: item.accessibilityScope)
                button.isHighlighted = (item.id == selectedID)
                button.onSelect = { [weak self] id in self?.onSelect?(id) }
                button.onKeyboardSelect = { [weak self] id in self?.selectKeepingFocus(id) }
                button.onClose = { [weak self] id in self?.onClose?(id) }
                buttons[item.id] = button
                view = button
                stack.addArrangedSubview(view)
                // Vertical bars: each button fills the bar's interior width
                // so labels and close buttons line up flush.
                if stack.orientation == .vertical {
                    pinCrossAxis(view)
                }
            case let .viewController(controller):
                if controller.parent !== hostController { hostController?.addChild(controller) }
                hostedControllers[item.id] = controller
                if let hosted = controller as? TabBarHostedItem {
                    hosted.isHighlighted = (item.id == selectedID)
                    hosted.onClose = { [weak self, id = item.id] in self?.onClose?(id) }
                }
                let host = TabItemHostView(id: item.id, content: controller.view,
                                           accessibilityScope: item.accessibilityScope)
                host.isSelected = (item.id == selectedID)
                host.onSelect = { [weak self] id in self?.onSelect?(id) }
                host.onKeyboardSelect = { [weak self] id in self?.selectKeepingFocus(id) }
                hostViews[item.id] = host
                view = host
                stack.addArrangedSubview(view)
                // A hosted item's content view reports no intrinsic size. Its
                // length along the stack's main axis is already handled —
                // AppKit constrains a view controller's view from
                // `preferredContentSize` (see `updateThickness()`) — but the
                // cross axis is not: the item has to be told to fill the
                // bar's interior, or it sits at whatever width that same
                // `preferredContentSize` asked for while the bar is as wide
                // as the widest item. These pins are required priority and
                // so win over that 501 constraint, which is the point.
                pinCrossAxis(host)
            }
        }
        applyStackOrder()
        updateThickness()
        pinTrailingAccessory()
    }

    /// Hangs the trailing accessory off the last tab, or off the start of
    /// the row when there are no tabs. Re-run after every rebuild, because the
    /// last tab is a different view each time.
    private func pinTrailingAccessory() {
        NSLayoutConstraint.deactivate(trailingAccessoryConstraints)
        trailingAccessoryConstraints = []
        guard let accessory = trailingAccessory else { return }
        let offset = edge == .top ? Self.outerPadding / 2 : -Self.outerPadding / 2
        let leading: NSLayoutConstraint
        if let last = stack.arrangedSubviews.last {
            leading = accessory.leadingAnchor.constraint(equalTo: last.trailingAnchor, constant: Self.itemSpacing)
        } else if let lead = leadingAccessory {
            leading = accessory.leadingAnchor.constraint(equalTo: lead.trailingAnchor, constant: Self.itemSpacing)
        } else {
            leading = accessory.leadingAnchor.constraint(equalTo: leadingAnchor, constant: startInset)
        }
        trailingAccessoryConstraints = [
            leading,
            accessory.centerYAnchor.constraint(equalTo: centerYAnchor, constant: offset),
            accessory.trailingAnchor.constraint(lessThanOrEqualTo: trailingAnchor, constant: -Self.endPadding)
        ]
        NSLayoutConstraint.activate(trailingAccessoryConstraints)
    }

    /// The stack's padding: `outerPadding` on the window side and none on the
    /// workspace side, `startInset` where the items begin and `endPadding`
    /// where they run out.
    /// Puts the accessory at `startInset` and starts the tabs after it, or
    /// gives the stack back the whole bar when there is none. The stack's
    /// own start inset drops to zero while an accessory leads, since the
    /// accessory has already taken that space.
    private func installLeadingAccessory() {
        NSLayoutConstraint.deactivate(accessoryConstraints)
        accessoryConstraints = []
        accessoryLeading = nil
        stackLeading?.isActive = false
        guard let accessory = leadingAccessory else {
            stackLeading = stack.leadingAnchor.constraint(equalTo: leadingAnchor)
            stackLeading?.isActive = true
            applyEdgeInsets()
            return
        }
        accessory.translatesAutoresizingMaskIntoConstraints = false
        addSubview(accessory)
        // A tab spans the bar from its outer padding to the workspace side,
        // so its centre sits half that padding off the bar's.
        let offset = edge == .top ? Self.outerPadding / 2 : -Self.outerPadding / 2
        let leading = stack.leadingAnchor.constraint(equalTo: accessory.trailingAnchor, constant: Self.itemSpacing)
        stackLeading = leading
        let pin = accessory.leadingAnchor.constraint(equalTo: leadingAnchor, constant: startInset)
        accessoryLeading = pin
        accessoryConstraints = [
            pin,
            accessory.centerYAnchor.constraint(equalTo: centerYAnchor, constant: offset),
            leading
        ]
        NSLayoutConstraint.activate(accessoryConstraints)
        applyEdgeInsets()
    }

    private func applyEdgeInsets() {
        accessoryLeading?.constant = startInset
        let outer = Self.outerPadding
        let start: CGFloat = leadingAccessory == nil ? startInset : 0
        let accessoryRoom = trailingAccessory.map { $0.fittingSize.width + Self.itemSpacing } ?? 0
        let end = Self.endPadding + accessoryRoom
        switch edge {
        case .top:
            stack.edgeInsets = NSEdgeInsets(top: outer, left: start, bottom: 0, right: end)
        case .bottom:
            stack.edgeInsets = NSEdgeInsets(top: 0, left: start, bottom: outer, right: end)
        case .left:
            stack.edgeInsets = NSEdgeInsets(top: start, left: outer, bottom: end, right: 0)
        case .right:
            stack.edgeInsets = NSEdgeInsets(top: start, left: 0, bottom: end, right: outer)
        }
    }

    /// Stretches one arranged item across the bar's thickness, from the outer
    /// side to the workspace side.
    ///
    /// The constants restate `stack.edgeInsets` on this axis rather than
    /// pinning to the stack's raw bounds: NSStackView's own alignment
    /// constraints are required priority and already honour the insets, so a
    /// pin that disagreed with them by even a point would make the layout
    /// unsatisfiable.
    private func pinCrossAxis(_ view: NSView) {
        let outer = Self.outerPadding
        switch edge {
        case .top:
            view.topAnchor.constraint(equalTo: stack.topAnchor, constant: outer).isActive = true
            view.bottomAnchor.constraint(equalTo: stack.bottomAnchor).isActive = true
        case .bottom:
            view.topAnchor.constraint(equalTo: stack.topAnchor).isActive = true
            view.bottomAnchor.constraint(equalTo: stack.bottomAnchor, constant: -outer).isActive = true
        case .left:
            view.leadingAnchor.constraint(equalTo: stack.leadingAnchor, constant: outer).isActive = true
            view.trailingAnchor.constraint(equalTo: stack.trailingAnchor).isActive = true
        case .right:
            view.leadingAnchor.constraint(equalTo: stack.leadingAnchor).isActive = true
            view.trailingAnchor.constraint(equalTo: stack.trailingAnchor, constant: -outer).isActive = true
        }
    }

    /// The bar is as thick as its thickest hosted item needs, never thinner
    /// than the button default.
    ///
    /// Only the thickness axis is this method's business. The length axis —
    /// the stack's main axis — needs nothing from here: a hosted item is
    /// always an `NSViewController`, and AppKit installs
    /// `NSViewController.preferredContentSize.width`/`.height` constraints
    /// on that controller's view at priority 501, updating them whenever
    /// `preferredContentSize` changes. Pinning the length here as well would
    /// restate those at required priority, which is strictly worse: 501 is
    /// deliberately overridable, and a required duplicate takes that escape
    /// hatch away while adding nothing.
    func updateThickness() {
        let sizes = hostedControllers.values.map(\.preferredContentSize)
        // `outerPadding` is the one thing standing between an item and the
        // bar's own edge on this axis — the workspace side is flush — so the
        // bar is exactly that much thicker than its thickest item.
        let thickest: CGFloat
        switch edge {
        case .top, .bottom: thickest = sizes.map(\.height).max() ?? 0
        case .left, .right: thickest = sizes.map(\.width).max() ?? 0
        }
        thicknessConstraint?.constant = max(
            Self.preferredThickness(for: edge),
            thickest + Self.outerPadding
        )
    }
}

// MARK: - TabSelectableView

/// What every tab is to the keyboard and to assistive technology, whatever
/// draws it: a button (`AXButton`, `tab-bar.select.<scope>`) whose press and
/// whose Space or Return select the tab, whose value says whether it is the
/// selected one, and which Tab reaches.
///
/// A tab takes the keyboard focus from Tab and Shift-Tab, with or without
/// Full Keyboard Access, because a tab bar nothing can reach is a set of
/// windows a keyboard user and a model driving the app with keys cannot
/// choose between. It never takes it from a click: the window offers the
/// focus to a clicked view before its `mouseDown`, and a click on a tab must
/// leave the focus in the pane the user is typing into.
@MainActor
private class TabSelectableView: NSView {
    let id: UUID
    var onSelect: ((UUID) -> Void)?
    /// Space or Return while focused. The bar sets it to select and keep the
    /// focus on the tab; without it the key selects as a click does.
    var onKeyboardSelect: ((UUID) -> Void)?

    init(id: UUID, accessibilityScope: String?) {
        self.id = id
        super.init(frame: .zero)
        setAccessibilityElement(true)
        setAccessibilityRole(.button)
        // `isSelected`'s didSet cannot fire for its own initial value, so an
        // unselected tab would report no value rather than `false`.
        setAccessibilityValue(false)
        accessibilityID("tab-bar.select.\(accessibilityScope ?? id.uuidString)")
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    /// The selected tab is the one fact about a tab bar that cannot be read
    /// off a title, and it is how a driven check knows its press landed
    /// rather than merely returned.
    var isSelected: Bool = false {
        didSet { setAccessibilityValue(isSelected) }
    }

    /// A click selects without taking the focus, as a tab does elsewhere in
    /// macOS. And the tab is never the window's own first pick: a window
    /// whose first responder is still itself, with no key being pressed, is
    /// choosing its initial key view, and that belongs to the pane's
    /// content, so typing into a new window never lands on a tab. Tab, a key
    /// command and an AX focus request (`setAccessibilityFocused`) still
    /// reach it.
    override var acceptsFirstResponder: Bool {
        // Asked by Tab's own walk: Tab reaches a tab while full keyboard
        // access is on, as it does a tab view's tabs; with it off a tab is a
        // control Tab passes over, and Control-Tab switches tabs.
        if KeyViewNavigation.isWalkingKeyLoop { return FullKeyboardAccess.isEnabled }
        switch NSApp.currentEvent?.type {
        case .leftMouseDown?, .rightMouseDown?, .otherMouseDown?: return false
        case .keyDown?: return true
        default:
            if focusRequested { return true }
            guard let window else { return true }
            return window.firstResponder !== window
        }
    }

    /// AppKit's own loop asks this, during the key press: from a web page
    /// that hands Tab on at its end, or a view that passes it to the next key
    /// view. With full keyboard access off it passes over a tab, as this
    /// walk's order does.
    override var canBecomeKeyView: Bool {
        FullKeyboardAccess.isEnabled && super.canBecomeKeyView
    }

    private var focusRequested = false

    override func setAccessibilityFocused(_ focused: Bool) {
        guard focused, let window else { return super.setAccessibilityFocused(focused) }
        focusRequested = true
        defer { focusRequested = false }
        window.makeFirstResponder(self)
    }

    override func becomeFirstResponder() -> Bool {
        noteFocusRingMaskChanged()
        return super.becomeFirstResponder()
    }

    override func resignFirstResponder() -> Bool {
        noteFocusRingMaskChanged()
        return super.resignFirstResponder()
    }

    override var focusRingMaskBounds: NSRect { bounds }

    override func drawFocusRingMask() {
        NSBezierPath(roundedRect: bounds.insetBy(dx: 1, dy: 2), xRadius: 4, yRadius: 4).fill()
    }

    /// Space and Return select, as they press a focused button.
    override func keyDown(with event: NSEvent) {
        switch event.charactersIgnoringModifiers {
        case " ", "\r", "\u{3}":
            // The bar rebuilds its tab views on a selection, so this view is
            // gone by the time the select returns; the bar puts the focus on
            // its replacement.
            (onKeyboardSelect ?? onSelect)?(id)
        default:
            super.keyDown(with: event)
        }
    }

    /// `AXPress` selects the tab, the same call `mouseDown` makes — so a driven
    /// press and a click are the same event as far as anything downstream knows.
    override func accessibilityPerformPress() -> Bool {
        onSelect?(id)
        return true
    }
}

// MARK: - TabItemHostView

/// Wraps a hosted item's view so a click anywhere on it selects the tab.
/// The close button inside a hosted item receives its own `mouseDown` first
/// (it is a subview), so a close click does not also select.
///
/// The item draws itself (a branch tab is a card of labels), so before this
/// view was a button the tab was only its labels to assistive technology:
/// static text with no press, which VoiceOver and a model could read and
/// never choose. The labels stay, as this button's children, and its title is
/// the first of them that says anything.
@MainActor
private final class TabItemHostView: TabSelectableView {
    private let content: NSView

    init(id: UUID, content: NSView, accessibilityScope: String?) {
        self.content = content
        super.init(id: id, accessibilityScope: accessibilityScope)
        translatesAutoresizingMaskIntoConstraints = false
        content.translatesAutoresizingMaskIntoConstraints = false
        addSubview(content)
        NSLayoutConstraint.activate([
            content.topAnchor.constraint(equalTo: topAnchor),
            content.leadingAnchor.constraint(equalTo: leadingAnchor),
            content.trailingAnchor.constraint(equalTo: trailingAnchor),
            content.bottomAnchor.constraint(equalTo: bottomAnchor)
        ])
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    override func mouseDown(with event: NSEvent) {
        onSelect?(id)
    }

    override func accessibilityTitle() -> String? {
        Self.firstText(in: content)
    }

    /// Becoming an element means AppKit stops hoisting the content's subviews
    /// into the tree in its place, so they are republished as this element's
    /// children: the labels a reader reads and the close button a model presses.
    override func accessibilityChildren() -> [Any]? {
        NSAccessibility.unignoredChildren(from: content.subviews)
    }

    private static func firstText(in view: NSView) -> String? {
        if let field = view as? NSTextField, !field.isHidden {
            let text = field.stringValue.trimmingCharacters(in: .whitespacesAndNewlines)
            if !text.isEmpty { return text }
        }
        for subview in view.subviews where !subview.isHidden {
            if let text = firstText(in: subview) { return text }
        }
        return nil
    }
}

// MARK: - TabButton

@MainActor
private final class TabButton: TabSelectableView {

    var title: String {
        didSet {
            titleLabel.stringValue = title
            setAccessibilityTitle(title)
        }
    }

    var isHighlighted: Bool = false {
        didSet {
            updateAppearance()
            isSelected = isHighlighted
        }
    }

    var onClose: ((UUID) -> Void)?

    private let titleLabel = ThemedLabel(role: .secondaryText, textRole: .caption)
    private let closeButton = KeyboardReachableButton()
    private let backgroundView = NSView()

    private let showsCloseButton: Bool
    private var cornerObserver: UserSettingObserver<Bool>?

    /// A title tab's own slight rounding, or the app's tab radius when
    /// Appearance > General prefers rounded corners.
    private static var cornerRadius: CGFloat {
        CornerStyle.prefersRounded ? CornerStyle.tabRadius : 4
    }

    /// `accessibilityScope` is what the identifiers carry
    /// (`tab-bar.select.<scope>`); the id's string when the caller has no
    /// fixed key.
    init(id: UUID, title: String, showsCloseButton: Bool = true, accessibilityScope: String? = nil) {
        self.showsCloseButton = showsCloseButton
        self.title = title
        super.init(id: id, accessibilityScope: accessibilityScope)

        translatesAutoresizingMaskIntoConstraints = false
        wantsLayer = true

        backgroundView.wantsLayer = true
        backgroundView.layer?.cornerRadius = Self.cornerRadius
        backgroundView.layer?.cornerCurve = .continuous
        cornerObserver = UserSettingObserver(UserSettings.preferRoundedCorners) { [weak self] _ in
            self?.backgroundView.layer?.cornerRadius = Self.cornerRadius
        }
        backgroundView.translatesAutoresizingMaskIntoConstraints = false

        titleLabel.stringValue = title
        titleLabel.translatesAutoresizingMaskIntoConstraints = false
        titleLabel.lineBreakMode = .byTruncatingTail
        titleLabel.maximumNumberOfLines = 1

        // A tab is a button (`TabSelectableView`), and not only for a screen
        // reader: selecting one is the gesture that has to be driven to see
        // whether anything moves that should not.
        //
        // Becoming an element means AppKit stops hoisting this view's subviews
        // into the tree in its place, so the close button is republished as this
        // element's one child — see `accessibilityChildren()` below.
        setAccessibilityTitle(title)

        closeButton.bezelStyle = .inline
        closeButton.isBordered = false
        closeButton.image = NSImage(systemSymbolName: "xmark.circle.fill", accessibilityDescription: "Close Tab")
        closeButton.toolTip = "Close Tab"
        // Per tab: several bars can be on screen at once, so "the close button"
        // is only an address if it names which tab it closes.
        closeButton.accessibilityID("tab-bar.close.\(accessibilityScope ?? id.uuidString)")
        // The tab publishes the button's cell as its child when the button
        // view is ignored (`accessibilityChildren()` below), and a cell does
        // not answer its control's identifier (macOS 27.2), so the cell
        // carries it too. Both are the one close element.
        closeButton.cell?.setAccessibilityIdentifier(closeButton.accessibilityIdentifier())
        closeButton.imagePosition = .imageOnly
        closeButton.symbolConfiguration = .init(pointSize: 10, weight: .regular)
        closeButton.target = self
        closeButton.action = #selector(closeAction(_:))
        closeButton.translatesAutoresizingMaskIntoConstraints = false

        addSubview(backgroundView)
        backgroundView.addSubview(titleLabel)
        if showsCloseButton { backgroundView.addSubview(closeButton) }

        NSLayoutConstraint.activate([
            backgroundView.topAnchor.constraint(equalTo: topAnchor, constant: 2),
            backgroundView.bottomAnchor.constraint(equalTo: bottomAnchor, constant: -2),
            backgroundView.leadingAnchor.constraint(equalTo: leadingAnchor),
            backgroundView.trailingAnchor.constraint(equalTo: trailingAnchor),

            // The label's top/bottom pins give the button an unambiguous
            // fitting height — without them, stack views stretch or
            // collapse buttons on the vertical bars.
            titleLabel.leadingAnchor.constraint(equalTo: backgroundView.leadingAnchor, constant: 10),
            titleLabel.topAnchor.constraint(equalTo: backgroundView.topAnchor, constant: 4),
            titleLabel.bottomAnchor.constraint(equalTo: backgroundView.bottomAnchor, constant: -4)
        ])
        if showsCloseButton {
            NSLayoutConstraint.activate([
                closeButton.leadingAnchor.constraint(equalTo: titleLabel.trailingAnchor, constant: 6),
                closeButton.trailingAnchor.constraint(equalTo: backgroundView.trailingAnchor, constant: -6),
                closeButton.centerYAnchor.constraint(equalTo: backgroundView.centerYAnchor),
                closeButton.widthAnchor.constraint(equalToConstant: 14),
                closeButton.heightAnchor.constraint(equalToConstant: 14)
            ])
        } else {
            titleLabel.trailingAnchor.constraint(equalTo: backgroundView.trailingAnchor, constant: -10).isActive = true
        }

        observeTheme { tab, _ in tab.updateAppearance() }
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    override func mouseDown(with event: NSEvent) {
        let point = convert(event.locationInWindow, from: nil)
        if showsCloseButton, closeButton.frame.contains(convert(point, to: backgroundView)) {
            super.mouseDown(with: event)
            return
        }
        onSelect?(id)
    }

    /// The close button, which would otherwise vanish from the tree the moment
    /// this view became an element of its own. `tab-bar.close.<id>` is an
    /// address other code already uses; becoming addressable must not cost it.
    ///
    /// Through `unignoredChildren`, not the button view itself: a button's
    /// element is its cell, so publishing the view put an `AXUnknown` with the
    /// button's identifier above the real `AXButton` carrying it again, two
    /// elements with one address.
    override func accessibilityChildren() -> [Any]? {
        showsCloseButton ? NSAccessibility.unignoredChildren(from: [closeButton]) : []
    }

    @objc private func closeAction(_ sender: NSButton) {
        onClose?(id)
    }

    private func updateAppearance() {
        let palette = resolvedThemeScope.palette
        backgroundView.layer?.backgroundColor = isHighlighted
            ? palette.nsColor(.selection).cgColor
            : NSColor.clear.cgColor
        // `ThemedLabel` recolors itself from whichever role it holds, so the
        // selected/unselected distinction is a role swap, not a color.
        titleLabel.role = isHighlighted ? .selectionText : .secondaryText
        closeButton.contentTintColor = palette.nsColor(
            isHighlighted ? .selectionText : .tertiaryText
        )
    }
}
