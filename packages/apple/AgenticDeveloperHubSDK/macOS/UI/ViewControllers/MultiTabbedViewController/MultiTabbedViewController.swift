import AppKit
import AgenticDeveloperHubSDKCore
import AgenticDeveloperHubSDKCoreMacOS

/// IDE-style tabbed container with up to four edge-docked tab bars (top,
/// right, bottom, left) around a single shared content area. Each enabled
/// edge owns its own tab list; edges can be toggled on/off independently.
///
/// Layout (when all four edges enabled):
/// ```
///           [ top tab bar ]
///           [ accessory   ]   (optional; `setTopAccessory(_:)`)
/// [left bar][   content   ][right bar]
///           [ bottom bar  ]
/// ```
/// Each horizontal bar is its own row spanning the content's width; each
/// vertical bar is its own column spanning the content's height. Exactly
/// one tab is active across the whole controller, and its view controller
/// fills the center. `mainContentViewController` (if set) fills the center
/// while no tab is active.
///
/// Hidden edges keep their tab lists so re-enabling restores them.
///
/// Which edges are enabled follows the app-wide `UserSettings.tabsPositions`
/// until a host sets an edge explicitly or supplies an override
/// (`followsGlobalTabPositions`). A host whose tabs all live on one edge sets
/// `keepsTabsOnPrimaryEdge` and adds its tabs on `primaryEdge`.
@MainActor
open class MultiTabbedViewController: NSViewController {

    // MARK: - Public types

    public struct Tab {
        public let id: UUID

        /// Ties this tab to its siblings on the other edges: one thing the
        /// user thinks of as "a tab" can have a member on each edge, and
        /// selecting any member selects all of them. Defaults to `id`, which
        /// makes a tab its own group of one — the behaviour every host had
        /// before groups existed.
        public let groupID: UUID
        public var item: TabItem
        public var viewController: NSViewController
        /// What the tab's button is addressed by: `tab-bar.select.<key>` and
        /// `tab-bar.close.<key>`. A tab whose `id` is made fresh each time it is
        /// built (the Markdown pane's Markdown and Preview tabs) gives a fixed
        /// key here (`notations-pane.markdown`), so its identifiers are the same
        /// on every launch; `nil` uses the id, which is stable for a tab whose id
        /// is persisted (a project window's tab record, a document tab's root
        /// node). Applescript-read-write 1.9.
        public var accessibilityKey: String?

        /// The key the tab's identifiers carry: `accessibilityKey`, or the id.
        public var accessibilityScope: String { accessibilityKey ?? id.uuidString }

        @MainActor
        public var title: String { item.title }

        public init(
            id: UUID = UUID(),
            groupID: UUID? = nil,
            item: TabItem,
            viewController: NSViewController,
            accessibilityKey: String? = nil
        ) {
            self.id = id
            self.groupID = groupID ?? id
            self.item = item
            self.viewController = viewController
            self.accessibilityKey = accessibilityKey
        }

        public init(
            id: UUID = UUID(),
            groupID: UUID? = nil,
            title: String,
            viewController: NSViewController,
            accessibilityKey: String? = nil
        ) {
            self.init(id: id, groupID: groupID, item: .title(title), viewController: viewController,
                      accessibilityKey: accessibilityKey)
        }
    }

    // MARK: - Public properties

    public weak var delegate: MultiTabbedViewControllerDelegate?

    /// Shown in the center while no tab is active.
    public var mainContentViewController: NSViewController? {
        didSet {
            guard oldValue !== mainContentViewController else { return }
            refreshCenterContent()
        }
    }

    /// Content that takes the center ahead of the active tab, for something a
    /// host wants to show without a tab of its own. Selecting a tab, or
    /// pressing the one already selected, clears it. `nil` by default, which
    /// leaves the center showing the active tab.
    public var overlayContentViewController: NSViewController? {
        didSet {
            guard oldValue !== overlayContentViewController else { return }
            refreshCenterContent()
        }
    }

    /// The single tab (across all edges) whose content occupies the center.
    public private(set) var activeTabID: UUID?

    // MARK: - Private state

    @MainActor
    private final class EdgeState {
        var enabled: Bool
        var tabs: [Tab] = []

        init(enabled: Bool) {
            self.enabled = enabled
        }
    }

    private var edgeStates: [Edge: EdgeState] = [
        .top: EdgeState(enabled: true),
        .right: EdgeState(enabled: false),
        .bottom: EdgeState(enabled: false),
        .left: EdgeState(enabled: false)
    ]

    private(set) var tabBars: [Edge: TabBarView] = [:]

    private let centerContainer = ThemedBackgroundView(role: .windowBackground)
    private var mountedCenterController: NSViewController?

    /// Space held between the centre content and the tab bars around it.
    ///
    /// Applied here rather than inside the content because the tab bars have to
    /// stay flush against the window: the gap belongs between the bars and what
    /// they frame, and this controller is the only thing that owns both.
    public var contentInsets = NSEdgeInsetsZero {
        didSet { applyContentInsets() }
    }

    /// Where a bar's first tab begins, measured along the bar from its start —
    /// the top of a left or right bar, the leading edge of a top or bottom one.
    ///
    /// A host sets it when the first tab has to line up with something inside
    /// the content it frames; this controller never asks what that something
    /// is, because the content is the only thing that could know.
    public func setTabStartInset(_ inset: CGFloat, for edge: Edge) {
        requestedStartInsets[edge] = inset
        applyStartInset(for: edge)
    }

    /// Whether title tabs carry a close button, on every bar. Turn it off when
    /// the tabs are fixed views the user switches between, never closes.
    public var showsCloseButtons = true {
        didSet {
            for bar in tabBars.values { bar.showsCloseButtons = showsCloseButtons }
        }
    }

    /// Puts `view` in front of the first tab on a top or bottom bar, centred
    /// on the tabs, with the tabs moved along to follow it; `nil` takes it
    /// away. A side bar has no room in front of its first tab, so it traps.
    public func setLeadingAccessory(_ view: NSView?, for edge: Edge) {
        tabBars[edge]?.leadingAccessory = view
    }

    /// Puts `view` right after the last tab on a top or bottom bar, centred
    /// on the tabs and following the row as it grows and shrinks; `nil` takes
    /// it away. A side bar has no room after its last tab, so it traps.
    public func setTrailingAccessory(_ view: NSView?, for edge: Edge) {
        tabBars[edge]?.trailingAccessory = view
    }

    /// Puts `view` in a full-width row at the top of the centre, above
    /// whatever the centre shows, with that content moved down to start under
    /// it; `nil` takes it away. Unlike the tab bars it does not move with the
    /// enabled edges: with the tabs on the left it is still the centre's top
    /// row, right of the bar, which is where a browser's address bar belongs
    /// wherever its tabs are. The same slot `setAccessoryBelowBar(_:for: .top)`
    /// fills — that name only reads true while the top edge is on.
    public func setTopAccessory(_ view: NSView?) {
        guard accessoryBelowTopBar !== view else { return }
        accessoryBelowTopBar?.removeFromSuperview()
        accessoryBelowTopBar = view
        guard isViewLoaded else { return }
        installAccessoryBelowTopBar()
        repinCenterContentTop()
    }

    /// The view `setTopAccessory(_:)` was last given.
    public var topAccessory: NSView? { accessoryBelowTopBar }

    /// Puts `view` between the bar on `edge` and the content — a full-width
    /// row at the top of the centre, above whatever the centre shows (the
    /// active tab, the overlay, or the main content), with that content moved
    /// down to start under it; `nil` takes it away. A browser's address bar
    /// sits here, under its tabs and over its page.
    ///
    /// Only the top edge has this slot, and any other edge traps: the one
    /// caller is a top tab strip, and a row below a side bar would be a column
    /// whose shape nobody has asked for yet. The slot is inside the centre, so
    /// it is framed by the centre's outline together with the content and the
    /// selected tab reads as joined to it; `contentInsets.top` is the gap
    /// between it and the content.
    ///
    /// The view's height is its own (its intrinsic or fitting height). A view
    /// that collapses to zero height — a stack whose controls are all hidden —
    /// gives the content the whole centre back.
    public func setAccessoryBelowBar(_ view: NSView?, for edge: Edge) {
        precondition(edge == .top, "only the top edge has a slot below its bar")
        setTopAccessory(view)
    }

    /// The view `setAccessoryBelowBar(_:for:)` was last given for `edge`.
    public func accessoryBelowBar(for edge: Edge) -> NSView? {
        edge == .top ? accessoryBelowTopBar : nil
    }

    /// The row between the top bar and the content, if a host gave one.
    private var accessoryBelowTopBar: NSView?

    /// Adds the accessory to the top of the centre, spanning its width.
    private func installAccessoryBelowTopBar() {
        guard let accessory = accessoryBelowTopBar else { return }
        accessory.translatesAutoresizingMaskIntoConstraints = false
        centerContainer.addSubview(accessory)
        NSLayoutConstraint.activate([
            accessory.topAnchor.constraint(equalTo: centerContainer.topAnchor),
            accessory.leadingAnchor.constraint(equalTo: centerContainer.leadingAnchor),
            accessory.trailingAnchor.constraint(equalTo: centerContainer.trailingAnchor)
        ])
    }

    /// Where the centre's content starts: under the accessory when there is
    /// one, at the top of the centre when not.
    private var centerContentTopAnchor: NSLayoutYAxisAnchor {
        accessoryBelowTopBar?.bottomAnchor ?? centerContainer.topAnchor
    }

    /// Re-pins the mounted content's top after the accessory changed, keeping
    /// the other three pins and the inset it already had.
    private func repinCenterContentTop() {
        guard centerContentConstraints.count == 4, let mounted = mountedCenterController else { return }
        centerContentConstraints[0].isActive = false
        let top = mounted.view.topAnchor.constraint(equalTo: centerContentTopAnchor)
        centerContentConstraints[0] = top
        top.isActive = true
        applyContentInsets()
    }

    public func tabStartInset(for edge: Edge) -> CGFloat {
        requestedStartInsets[edge] ?? TabBarView.endPadding
    }

    /// The start insets hosts asked for, measured from the top of the centre;
    /// what a bar is given adds the title bar when it runs up behind it.
    private var requestedStartInsets: [Edge: CGFloat] = [:]

    /// Whether the left and right bars run the full height of the window, up
    /// behind a clear title bar, while the centre and a top bar start below
    /// it — a project window's integrated title bar, for a window whose
    /// navigator is its side tab bar. The window needs `.fullSizeContentView`
    /// and must give this controller its whole height. A side bar's first tab
    /// still lines up with the centre's top: its start inset is measured from
    /// there, and the title bar's height is added to it here.
    /// Whether any tab bar is shown. A window with a single fixed
    /// arrangement (the File Browser window) turns them all off: its tabs
    /// still exist and still mount, but nothing offers to switch, add or move
    /// them, and the centre takes the whole view.
    public var showsTabBars = true {
        didSet {
            guard showsTabBars != oldValue, isViewLoaded else { return }
            for edge in Edge.allCases { tabBars[edge]?.isHidden = !showsBar(edge) }
            rebuildEdgeConstraints()
        }
    }

    private func showsBar(_ edge: Edge) -> Bool {
        showsTabBars && isEdgeEnabled(edge)
    }

    public var sideBarsRunUnderTitlebar = false {
        didSet {
            guard sideBarsRunUnderTitlebar != oldValue, isViewLoaded else { return }
            rebuildEdgeConstraints()
            applyStartInsets()
        }
    }

    /// The title bar's height over this controller, as it was last applied.
    private var appliedTitlebarHeight: CGFloat = 0

    private var titlebarHeight: CGFloat {
        sideBarsRunUnderTitlebar && isViewLoaded ? view.safeAreaInsets.top : 0
    }

    private func applyStartInset(for edge: Edge) {
        let extra = (edge == .left || edge == .right) ? titlebarHeight : 0
        tabBars[edge]?.startInset = (requestedStartInsets[edge] ?? TabBarView.endPadding) + extra
    }

    private func applyStartInsets() {
        appliedTitlebarHeight = titlebarHeight
        for edge in Edge.allCases { applyStartInset(for: edge) }
    }

    /// The centre's leading edge, for a host that lines something up with the
    /// content rather than with the window — a title over it, say.
    public var centerLeadingAnchor: NSLayoutXAxisAnchor { centerContainer.leadingAnchor }

    /// The plane the centre content sits on — what shows through
    /// `contentInsets`, and through any gap the content leaves inside itself.
    ///
    /// `nil` is the window background, so the centre disappears into the window
    /// and the tab bars are the only chrome. A host whose content should read
    /// as separate objects rather than as one field gives it a color of its own.
    public var centerBackgroundColor: NSColor? {
        didSet { centerContainer.colorOverride = centerBackgroundColor }
    }

    /// The line drawn around the centre content, so the plane it sits on has a
    /// visible boundary and the tabs standing against that boundary read as
    /// part of the same object rather than as chrome beside it.
    ///
    /// `nil` falls back to the palette's `.outline`.
    public var centerOutlineColor: NSColor? {
        didSet { applyCenterOutline(centerContainer.resolvedThemeScope.palette) }
    }

    /// Whether the centre is outlined and rounded at all. Off for a window
    /// whose centre runs to the window's own edges, where a second line
    /// inside the window's would be a frame around nothing.
    public var showsCenterOutline = true {
        didSet {
            guard showsCenterOutline != oldValue, isViewLoaded else { return }
            applyCenterOutline(centerContainer.resolvedThemeScope.palette)
        }
    }

    /// The four constraints pinning the mounted content, kept so an inset
    /// change is a constant update rather than a teardown.
    private var centerContentConstraints: [NSLayoutConstraint] = []
    private var edgeConstraints: [NSLayoutConstraint] = []

    // MARK: - Lifecycle

    public init() {
        super.init(nibName: nil, bundle: nil)
        for edge in Edge.allCases {
            let bar = TabBarView(edge: edge)
            bar.hostController = self
            tabBars[edge] = bar
            wireCallbacks(for: bar)
        }
        // From the start, not only at load: hosts add their tabs before the
        // view exists, on `primaryEdge`, which has to be the right one then.
        applyEffectiveTabPositions()
        tabPositionsObserver = UserSettingObserver(UserSettings.tabsPositions) { [weak self] _ in
            guard let self, self.followsGlobalTabPositions else { return }
            self.applyEffectiveTabPositions()
        }
    }

    @available(*, unavailable)
    public required init?(coder: NSCoder) { fatalError() }

    private var cornerObserver: UserSettingObserver<Bool>?

    open override func loadView() {
        let root = ThemedBackgroundView(role: .windowBackground)

        centerContainer.translatesAutoresizingMaskIntoConstraints = false
        centerContainer.observeTheme { [weak self] _, palette in
            self?.applyCenterOutline(palette)
        }
        cornerObserver = UserSettingObserver(UserSettings.preferRoundedCorners) { [weak self] _ in
            guard let self else { return }
            self.applyCenterOutline(self.centerContainer.resolvedThemeScope.palette)
        }
        root.addSubview(centerContainer)
        installAccessoryBelowTopBar()
        for edge in Edge.allCases {
            guard let bar = tabBars[edge] else { continue }
            bar.isHidden = !showsBar(edge)
            root.addSubview(bar)
        }

        self.view = root
        rebuildEdgeConstraints()
    }

    open override func viewDidLoad() {
        super.viewDidLoad()
        applyEffectiveTabPositions()
        for edge in Edge.allCases {
            syncTabBar(for: edge)
        }
        refreshCenterContent()
    }

    /// The title bar's height is known only once the view is in a window, and
    /// changes with it (full screen hides it), so the side bars' start insets
    /// follow it here.
    open override func viewDidLayout() {
        super.viewDidLayout()
        if titlebarHeight != appliedTitlebarHeight { applyStartInsets() }
    }

    /// A hosted item's `preferredContentSize` changing is how it tells the
    /// bar it needs more room — grow the bar that hosts it to match.
    open override func preferredContentSizeDidChange(for viewController: NSViewController) {
        super.preferredContentSizeDidChange(for: viewController)
        for bar in tabBars.values { bar.updateThickness() }
    }

    // MARK: - Tab positions

    private var tabPositionsObserver: UserSettingObserver<TabPositions>?

    /// Whether the enabled edges follow `UserSettings.tabsPositions`, applied
    /// now and again whenever it changes. `true` until a host calls
    /// `setEdgeEnabled(_:_:)` or `overrideTabPositions(_:)` with a value;
    /// setting it back to `true` (or `overrideTabPositions(nil)`) drops any
    /// override and applies the app-wide value at once.
    public var followsGlobalTabPositions: Bool {
        get { tabPositionsOverride == nil && !hasExplicitEdges }
        set {
            guard newValue != followsGlobalTabPositions else { return }
            if newValue {
                tabPositionsOverride = nil
                hasExplicitEdges = false
                applyEffectiveTabPositions()
            } else {
                hasExplicitEdges = true
            }
        }
    }

    /// The edges this view shows instead of the app-wide ones, if a host or
    /// the user gave it some.
    public private(set) var tabPositionsOverride: TabPositions?

    /// Edges set one at a time through `setEdgeEnabled(_:_:)`, which also
    /// stop the view following the app-wide setting.
    private var hasExplicitEdges = false

    /// Shows `positions` instead of the app-wide tab positions, and keeps
    /// them through changes to the setting; `nil` returns to the app-wide
    /// value and applies it now.
    public func overrideTabPositions(_ positions: TabPositions?) {
        tabPositionsOverride = positions
        hasExplicitEdges = false
        applyEffectiveTabPositions()
    }

    /// For a host whose tabs all live on one edge (a browser's strip, a
    /// document's tabs): only the primary edge of the positions it follows
    /// is enabled, and when that edge changes every tab moves to the new
    /// one, in order, the selection kept, before the delegate is told
    /// (`primaryEdgeDidChange`).
    public var keepsTabsOnPrimaryEdge = false {
        didSet {
            guard keepsTabsOnPrimaryEdge != oldValue else { return }
            applyEffectiveTabPositions()
        }
    }

    /// The first enabled edge in the order top, left, right, bottom: where a
    /// single-edge host adds, inserts and selects its tabs.
    public var primaryEdge: Edge {
        TabPositions.primaryOrder.first(where: isEdgeEnabled) ?? .top
    }

    /// Whichever positions this view is meant to show now: the override,
    /// the app-wide value while following it, or nothing (edges set
    /// explicitly stay as they were set).
    private var effectiveTabPositions: TabPositions? {
        if let tabPositionsOverride { return tabPositionsOverride }
        return hasExplicitEdges ? nil : UserSettings.tabsPositions.value
    }

    private func applyEffectiveTabPositions() {
        guard let positions = effectiveTabPositions else { return }
        let oldPrimary = primaryEdge
        let target = positions.primaryEdge
        let wanted: Set<Edge> = keepsTabsOnPrimaryEdge ? [target] : positions.edges
        // Tabs first, so the edge being turned off holds nothing — the active
        // tab included — and no fallback activation runs on the way.
        if keepsTabsOnPrimaryEdge { gatherTabs(onto: target) }
        // Every enable before any disable: there is never a moment with no
        // edge on, and so never one with the active tab unplaceable.
        for edge in Edge.allCases where wanted.contains(edge) { applyEdgeEnabled(edge, true) }
        for edge in Edge.allCases where !wanted.contains(edge) { applyEdgeEnabled(edge, false) }
        let newPrimary = primaryEdge
        if newPrimary != oldPrimary {
            delegate?.multiTabbedViewController(self, primaryEdgeDidChange: newPrimary, from: oldPrimary)
        }
    }

    /// Moves every tab on another edge to the end of `edge`, edges taken in
    /// primary order and each edge's tabs in their own order. The active tab
    /// keeps its id, so it stays selected.
    private func gatherTabs(onto edge: Edge) {
        guard let target = edgeStates[edge] else { return }
        var moved = false
        for other in TabPositions.primaryOrder where other != edge {
            guard let state = edgeStates[other], !state.tabs.isEmpty else { continue }
            target.tabs += state.tabs
            state.tabs = []
            syncTabBar(for: other)
            moved = true
        }
        if moved { syncTabBar(for: edge) }
    }

    // MARK: - Edge enable/disable

    /// Turns one edge on or off, and stops the view following the app-wide
    /// tab positions (`explicit-edges-stop-following-global`).
    public func setEdgeEnabled(_ edge: Edge, _ enabled: Bool) {
        tabPositionsOverride = nil
        hasExplicitEdges = true
        applyEdgeEnabled(edge, enabled)
    }

    private func applyEdgeEnabled(_ edge: Edge, _ enabled: Bool) {
        guard let state = edgeStates[edge], state.enabled != enabled else { return }
        state.enabled = enabled
        if !enabled, let activeTabID, state.tabs.contains(where: { $0.id == activeTabID }) {
            activateFallbackTab()
        }
        if enabled, activeTabID == nil {
            activateFallbackTab()
        }
        guard isViewLoaded else { return }
        tabBars[edge]?.isHidden = !showsBar(edge)
        rebuildEdgeConstraints()
    }

    public func isEdgeEnabled(_ edge: Edge) -> Bool {
        edgeStates[edge]?.enabled ?? false
    }

    // MARK: - Tab manipulation (per edge)

    public func addTab(_ tab: Tab, on edge: Edge) {
        insertTab(tab, at: tabs(on: edge).count, on: edge)
    }

    public func insertTab(_ tab: Tab, at index: Int, on edge: Edge) {
        guard let state = edgeStates[edge] else { return }
        let clamped = max(0, min(index, state.tabs.count))
        state.tabs.insert(tab, at: clamped)
        syncTabBar(for: edge)
        if activeTabID == nil, isEdgeEnabled(edge) {
            setActiveTab(tab.id)
        }
    }

    public func removeTab(id: UUID) {
        guard let edge = edge(forTabID: id), let state = edgeStates[edge] else { return }
        guard let index = state.tabs.firstIndex(where: { $0.id == id }) else { return }
        let wasActive = (activeTabID == id)
        state.tabs.remove(at: index)
        syncTabBar(for: edge)
        guard wasActive else { return }
        let nextIndex = min(index, state.tabs.count - 1)
        if nextIndex >= 0 {
            setActiveTab(state.tabs[nextIndex].id)
        } else {
            activateFallbackTab()
        }
        if let activeTabID, let activeEdge = self.edge(forTabID: activeTabID) {
            delegate?.multiTabbedViewController(self, didSelectTab: activeTabID, on: activeEdge)
        }
    }

    /// Retitles a `.title` tab, and **deliberately does nothing to a hosted
    /// one**.
    ///
    /// A hosted item's bar content is a view controller the caller supplied;
    /// there is no text in it to edit, and the only way to honour a title here
    /// would be to replace that controller with a label — tearing down
    /// whatever it was showing in order to obey a request that never asked for
    /// that. A caller that really does want the item replaced says so through
    /// `setTabItem(id:item:)`, which is about replacing the item and says it
    /// in its name.
    public func renameTab(id: UUID, title: String) {
        guard let edge = edge(forTabID: id), let state = edgeStates[edge] else { return }
        guard let idx = state.tabs.firstIndex(where: { $0.id == id }) else { return }
        guard case .title = state.tabs[idx].item else { return }
        state.tabs[idx].item = .title(title)
        tabBars[edge]?.renameItem(id: id, title: title)
    }

    /// Swaps out what a tab shows *in the bar*, leaving its content view
    /// controller — and everything running inside it — exactly where it is.
    ///
    /// `renameTab` cannot do this: it only edits the text of a `.title` item,
    /// and refuses a hosted one outright. A caller whose tab items come from a
    /// data source that was not ready yet needs the other direction — a
    /// `.title` placeholder becoming the real hosted item — and the whole
    /// point of doing it here rather than by rebuilding the tab is that the
    /// pane below the bar must not be disturbed.
    ///
    /// Re-syncing the bar is enough to hand the old hosted controller back:
    /// `TabBarView.rebuildButtons()` reconciles its children on id *and*
    /// payload identity, so the replaced one is torn down there.
    public func setTabItem(id: UUID, item: TabItem) {
        guard let edge = edge(forTabID: id), let state = edgeStates[edge] else { return }
        guard let idx = state.tabs.firstIndex(where: { $0.id == id }) else { return }
        state.tabs[idx].item = item
        syncTabBar(for: edge)
    }

    public func moveTab(id: UUID, to index: Int, on edge: Edge) {
        guard let state = edgeStates[edge] else { return }
        guard let from = state.tabs.firstIndex(where: { $0.id == id }) else { return }
        let clamped = max(0, min(index, state.tabs.count - 1))
        guard from != clamped else { return }
        let item = state.tabs.remove(at: from)
        state.tabs.insert(item, at: clamped)
        syncTabBar(for: edge)
        delegate?.multiTabbedViewController(self, didReorderTab: id, to: clamped, on: edge)
    }

    // MARK: - Inspection

    public func tabs(on edge: Edge) -> [Tab] {
        edgeStates[edge]?.tabs ?? []
    }

    /// The active tab, if it lives on `edge`.
    public func selectedTab(on edge: Edge) -> Tab? {
        guard let id = selectedTabID(on: edge) else { return nil }
        return edgeStates[edge]?.tabs.first(where: { $0.id == id })
    }

    /// The active tab's ID, if the active tab lives on `edge`.
    public func selectedTabID(on edge: Edge) -> UUID? {
        guard let activeTabID,
              edgeStates[edge]?.tabs.contains(where: { $0.id == activeTabID }) == true else { return nil }
        return activeTabID
    }

    public func selectTab(id: UUID, on edge: Edge) {
        guard edgeStates[edge]?.tabs.contains(where: { $0.id == id }) == true else { return }
        setActiveTab(id)
    }

    // MARK: - File menu hook

    /// File > New Tab — auto-disabled by AppKit when no responder
    /// implements this selector. The tab count is global across edges, so
    /// the delegate is expected to add one tab to every enabled edge.
    @objc public func newTab(_ sender: Any?) {
        delegate?.multiTabbedViewControllerNeedsNewTab(self)
    }

    // MARK: - Wiring

    private func wireCallbacks(for bar: TabBarView) {
        let edge = bar.edge
        bar.onSelect = { [weak self] id in
            guard let self else { return }
            self.overlayContentViewController = nil
            self.selectTab(id: id, on: edge)
            self.delegate?.multiTabbedViewController(self, didSelectTab: id, on: edge)
        }
        bar.onClose = { [weak self] id in
            guard let self else { return }
            self.delegate?.multiTabbedViewController(self, didRequestCloseTab: id, on: edge)
        }
        bar.onReorder = { [weak self] id, index in
            guard let self else { return }
            self.delegate?.multiTabbedViewController(self, didReorderTab: id, to: index, on: edge)
        }
    }

    // MARK: - Layout

    /// Pins the center to the enabled bars (or the container edges), each
    /// horizontal bar to its own row hugging the center's width, and each
    /// vertical bar to its own column hugging the center's height. Bar
    /// thickness comes from `TabBarView`'s own constraints. Disabled bars
    /// are hidden and left unconstrained.
    private func rebuildEdgeConstraints() {
        NSLayoutConstraint.deactivate(edgeConstraints)

        let topBar = showsBar(.top) ? tabBars[.top] : nil
        let bottomBar = showsBar(.bottom) ? tabBars[.bottom] : nil
        let leftBar = showsBar(.left) ? tabBars[.left] : nil
        let rightBar = showsBar(.right) ? tabBars[.right] : nil

        // Below the title bar when the side bars run up behind it.
        let top = sideBarsRunUnderTitlebar ? view.safeAreaLayoutGuide.topAnchor : view.topAnchor
        var constraints: [NSLayoutConstraint] = [
            centerContainer.topAnchor.constraint(equalTo: topBar?.bottomAnchor ?? top),
            centerContainer.bottomAnchor.constraint(equalTo: bottomBar?.topAnchor ?? view.bottomAnchor),
            centerContainer.leadingAnchor.constraint(equalTo: leftBar?.trailingAnchor ?? view.leadingAnchor),
            centerContainer.trailingAnchor.constraint(equalTo: rightBar?.leadingAnchor ?? view.trailingAnchor)
        ]

        if let topBar {
            constraints += [
                topBar.topAnchor.constraint(equalTo: top),
                topBar.leadingAnchor.constraint(equalTo: centerContainer.leadingAnchor),
                topBar.trailingAnchor.constraint(equalTo: centerContainer.trailingAnchor)
            ]
        }
        if let bottomBar {
            constraints += [
                bottomBar.bottomAnchor.constraint(equalTo: view.bottomAnchor),
                bottomBar.leadingAnchor.constraint(equalTo: centerContainer.leadingAnchor),
                bottomBar.trailingAnchor.constraint(equalTo: centerContainer.trailingAnchor)
            ]
        }
        if let leftBar {
            constraints += [
                leftBar.leadingAnchor.constraint(equalTo: view.leadingAnchor),
                leftBar.topAnchor.constraint(
                    equalTo: sideBarsRunUnderTitlebar ? view.topAnchor : centerContainer.topAnchor),
                leftBar.bottomAnchor.constraint(equalTo: centerContainer.bottomAnchor)
            ]
        }
        if let rightBar {
            constraints += [
                rightBar.trailingAnchor.constraint(equalTo: view.trailingAnchor),
                rightBar.topAnchor.constraint(
                    equalTo: sideBarsRunUnderTitlebar ? view.topAnchor : centerContainer.topAnchor),
                rightBar.bottomAnchor.constraint(equalTo: centerContainer.bottomAnchor)
            ]
        }

        edgeConstraints = constraints
        NSLayoutConstraint.activate(constraints)
    }

    // MARK: - Active tab & mounting

    private var activeTab: Tab? {
        guard let activeTabID else { return nil }
        for state in edgeStates.values {
            if let tab = state.tabs.first(where: { $0.id == activeTabID }) { return tab }
        }
        return nil
    }

    private func setActiveTab(_ id: UUID?) {
        overlayContentViewController = nil
        guard activeTabID != id else { return }
        activeTabID = id
        for (edge, bar) in tabBars { bar.setSelected(selectedID(on: edge)) }
        refreshCenterContent()
        // The single funnel every activation goes through — a click,
        // `selectTab`, `activateFallbackTab`, `insertTab`, `removeTab`'s
        // neighbour — so a host is told once, here, instead of at each of them.
        // Fired after the state is applied so the host sees the settled tab.
        //
        // Including the deactivations: `setEdgeEnabled` runs
        // `activateFallbackTab()` with no fallback to find, and that clearing
        // is as much a change of what is in front as any click. Reported as
        // `nil` rather than not reported, so a host cannot be left rendering a
        // tab that is no longer showing.
        delegate?.multiTabbedViewController(
            self, activeTabDidChange: id, on: id.flatMap { edge(forTabID: $0) })
    }

    /// Keeps the active *group* wherever an enabled edge still shows it,
    /// falls back to the first tab on the first enabled edge, and clears the
    /// active tab when no enabled edge has any.
    ///
    /// The group step is the one that matters. Every sibling of a tab stands
    /// for the same thing — that is what `selectedID(on:)` encodes — so
    /// turning off the edge the active tab happened to live on changes *where*
    /// the user's tab is drawn, not which tab they are on. Taking the first
    /// tab of the first enabled edge instead dropped them onto an unrelated
    /// checkout, and the pane tree in front of them changed with it.
    private func activateFallbackTab() {
        let group = activeTab?.groupID
        let sibling = group.flatMap { group in firstTabOnAnEnabledEdge { $0.groupID == group } }
        setActiveTab(sibling ?? firstTabOnAnEnabledEdge { _ in true })
    }

    private func firstTabOnAnEnabledEdge(where matches: (Tab) -> Bool) -> UUID? {
        for edge in Edge.allCases where isEdgeEnabled(edge) {
            if let tab = edgeStates[edge]?.tabs.first(where: matches) { return tab.id }
        }
        return nil
    }

    private func refreshCenterContent() {
        guard isViewLoaded else { return }
        let target = overlayContentViewController ?? activeTab?.viewController ?? mainContentViewController
        guard mountedCenterController !== target else { return }
        if let mounted = mountedCenterController {
            mounted.view.removeFromSuperview()
            mounted.removeFromParent()
            centerContentConstraints = []
        }
        mountedCenterController = target
        guard let target else { return }
        if target.parent !== self {
            addChild(target)
        }
        target.view.translatesAutoresizingMaskIntoConstraints = false
        centerContainer.addSubview(target.view)
        centerContentConstraints = [
            target.view.topAnchor.constraint(equalTo: centerContentTopAnchor),
            target.view.leadingAnchor.constraint(equalTo: centerContainer.leadingAnchor),
            target.view.trailingAnchor.constraint(equalTo: centerContainer.trailingAnchor),
            target.view.bottomAnchor.constraint(equalTo: centerContainer.bottomAnchor)
        ]
        NSLayoutConstraint.activate(centerContentConstraints)
        applyContentInsets()
    }

    /// Order matches how the constraints were built: top, leading, trailing,
    /// bottom — and the trailing and bottom edges count inward, so their
    /// constants are negative.
    private func applyContentInsets() {
        guard centerContentConstraints.count == 4 else { return }
        centerContentConstraints[0].constant = contentInsets.top
        centerContentConstraints[1].constant = contentInsets.left
        centerContentConstraints[2].constant = -contentInsets.right
        centerContentConstraints[3].constant = -contentInsets.bottom
    }

    /// Draws the centre's boundary straight onto its layer. `ThemedBackgroundView`
    /// paints only a fill, and this is the one view in the toolkit that needs a
    /// line as well — a border property on the shared view would be carried by
    /// every other user of it for this one caller's sake.
    private func applyCenterOutline(_ palette: SemanticPalette) {
        guard showsCenterOutline else {
            centerContainer.layer?.cornerRadius = 0
            centerContainer.layer?.masksToBounds = false
            centerContainer.layer?.borderWidth = 0
            return
        }
        // Rounded with the pane around it, so the two lines nest instead of
        // a square box sitting inside a rounded one.
        centerContainer.layer?.cornerRadius = CornerStyle.radius(CornerStyle.tabRadius)
        centerContainer.layer?.cornerCurve = .continuous
        centerContainer.layer?.masksToBounds = CornerStyle.prefersRounded
        centerContainer.layer?.borderWidth = 1
        centerContainer.layer?.borderColor = (centerOutlineColor ?? palette.nsColor(.outline)).cgColor
    }

    // MARK: - Sync

    private func syncTabBar(for edge: Edge) {
        guard let state = edgeStates[edge], let bar = tabBars[edge] else { return }
        let items = state.tabs.map {
            TabBarView.ItemModel(id: $0.id, item: $0.item, accessibilityScope: $0.accessibilityScope)
        }
        bar.setItems(items, selectedID: selectedID(on: edge))
    }

    /// Which tab one edge's bar should show as selected: its own member of the
    /// active tab's group. Exactly one tab is active across the controller —
    /// it is the one whose content the centre shows — but every sibling of it
    /// stands for the same thing, so every sibling looks selected.
    private func selectedID(on edge: Edge) -> UUID? {
        guard let group = activeTab?.groupID else { return nil }
        return edgeStates[edge]?.tabs.first(where: { $0.groupID == group })?.id
    }

    private func edge(forTabID id: UUID) -> Edge? {
        for edge in Edge.allCases where edgeStates[edge]?.tabs.contains(where: { $0.id == id }) == true {
            return edge
        }
        return nil
    }
}
