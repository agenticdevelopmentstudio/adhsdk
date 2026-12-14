import AppKit
import AgenticDeveloperHubSDKCore
import AgenticDeveloperHubSDKCoreMacOS

public protocol TopicListItemProtocol: Sendable {
    var id: String { get }
    var title: String { get }
    var icon: NSImage? { get }
    var isDisabled: Bool { get }
    /// Short trailing text after the title (a count, an ahead/behind pair); nil shows none.
    var badge: String? { get }
    /// Draw the title in the bold variant of the body font (the current branch, the open document).
    var isEmphasized: Bool { get }
    /// A second line under the title, in the caption font and the secondary text
    /// color; nil or empty draws the row as a single title line.
    var subtitle: String? { get }
}

extension TopicListItemProtocol {
    public var badge: String? { nil }
    public var isEmphasized: Bool { false }
    public var subtitle: String? { nil }

    /// The subtitle when there is one to draw: nil for none or empty.
    var visibleSubtitle: String? {
        guard let subtitle, !subtitle.isEmpty else { return nil }
        return subtitle
    }
}

/// One row in a `TopicListViewController`.
public struct TopicListItem: TopicListItemProtocol {
    public let id: String
    public let title: String
    public let icon: NSImage?
    /// Render the row in a muted style (e.g. for "coming soon" placeholders).
    public let isDisabled: Bool
    public let badge: String?
    public let isEmphasized: Bool
    public let subtitle: String?

    public init(
        id: String, title: String, subtitle: String? = nil, icon: NSImage? = nil, isDisabled: Bool = false,
        badge: String? = nil, isEmphasized: Bool = false
    ) {
        self.id = id
        self.title = title
        self.subtitle = subtitle
        self.icon = icon
        self.isDisabled = isDisabled
        self.badge = badge
        self.isEmphasized = isEmphasized
    }
}

/// A group of items shown under an optional header row.
public struct TopicListSection: Sendable {
    public let title: String?
    public let items: [any TopicListItemProtocol]
    /// The header row's accessibility identifier; nil leaves the header without one.
    public let accessibilityIdentifier: String?

    public init(title: String?, items: [TopicListItem], accessibilityIdentifier: String? = nil) {
        self.title = title
        self.items = items
        self.accessibilityIdentifier = accessibilityIdentifier
    }
}

/// Sectioned source-list sidebar control.
///
/// A reusable AppKit list with optional section headers, SF-Symbol-friendly
/// icons, and closure-based selection. Knows nothing about settings, the
/// host app, or any specific data domain — supply items via `setItems` (flat)
/// or `setSections` (grouped) and observe selection via `onSelect`.
@MainActor
open class TopicListViewController: NSViewController {

    /// The outline's accessibility identifier on an unscoped topic list; its
    /// rows are `topic-list.item.<slug>` on their labels. A scoped list (see
    /// `itemAccessibilityPrefix`) is `topic-list.<scope>`, so Settings' sidebar
    /// and a topic's own list are two addresses, not one id twice.
    public static let outlineAccessibilityIdentifier = "topic-list"

    /// This list's outline identifier: `topic-list`, or `topic-list.<scope>`
    /// when `itemAccessibilityPrefix` is a scoped `topic-list.<scope>.item.`.
    public var outlineAccessibilityIdentifierForList: String {
        Self.outlineIdentifier(forItemPrefix: itemAccessibilityPrefix)
    }

    /// The outline identifier that goes with an item prefix: a prefix ending
    /// in `.item.` drops it (`topic-list.themes.item.` -> `topic-list.themes`);
    /// any other prefix leaves the plain `topic-list`.
    public static func outlineIdentifier(forItemPrefix prefix: String) -> String {
        let suffix = ".item."
        guard prefix != defaultItemAccessibilityPrefix, prefix.hasSuffix(suffix) else {
            return outlineAccessibilityIdentifier
        }
        let stem = String(prefix.dropLast(suffix.count))
        return stem.isEmpty ? outlineAccessibilityIdentifier : stem
    }

    /// Fired when the user changes the selection. Nil when nothing is selected.
    public var onSelect: (((any TopicListItemProtocol)?) -> Void)?

    /// The default start of every row label's identifier, `topic-list.item.`.
    public static let defaultItemAccessibilityPrefix = "topic-list.item."

    /// What every row label's identifier starts with; the row's slug follows
    /// (`topic-list.item.general`). Identifiers are unique within one list,
    /// so a window that shows two lists (Settings' sidebar and a topic's own
    /// list of themes or Coding Partner pages) gives the inner one a prefix
    /// of its own, `topic-list.<scope>.item.` (`itemAccessibilityPrefix(scope:)`),
    /// or a row both lists call Terminal has one address for two rows.
    public var itemAccessibilityPrefix: String = TopicListViewController.defaultItemAccessibilityPrefix {
        didSet {
            guard oldValue != itemAccessibilityPrefix else { return }
            outlineView.accessibilityID(outlineAccessibilityIdentifierForList)
            if isViewLoaded { applyGroupAccessibility() }
            setSections(sections)
        }
    }

    /// The prefix for a list scoped under `scope`: `topic-list.<scope>.item.`.
    /// A scope with nothing to slug leaves the default prefix.
    public static func itemAccessibilityPrefix(scope: String) -> String {
        let slug = AccessibilityID.slug(scope)
        return slug.isEmpty ? defaultItemAccessibilityPrefix : "topic-list.\(slug).item."
    }

    /// The context menu for a right-clicked item row; nil, or a nil menu, shows none.
    public var itemMenuProvider: (((any TopicListItemProtocol)) -> NSMenu?)?

    /// The context menu for a right-clicked section header row, given the section's
    /// title; nil, or a nil menu, shows none.
    public var headerMenuProvider: ((String) -> NSMenu?)?

    /// Called with a double-clicked item row's item. A header row calls nothing.
    public var onDoubleClick: (((any TopicListItemProtocol)) -> Void)?

    /// The pasteboard type an item row is dragged as; its string is what
    /// `dragPayloadProvider` returned for the item.
    public static let itemPasteboardType = NSPasteboard.PasteboardType("com.agenticdeveloperhub.topic-list.item")

    /// The string an item row is dragged with; nil (or an unset provider) makes the row
    /// not draggable. Header rows are never draggable.
    public var dragPayloadProvider: (((any TopicListItemProtocol)) -> String?)?

    /// Whether a dragged payload may be dropped on the item row `target`; unset, nothing
    /// can be dropped. Only a drop onto an item row is ever offered, never between rows.
    public var dropValidator: ((_ payload: String, _ target: any TopicListItemProtocol) -> Bool)?

    /// Called with a payload dropped on an item row `dropValidator` accepted.
    public var onDrop: ((_ payload: String, _ target: any TopicListItemProtocol) -> Void)?

    /// The outline's menu, refilled from the providers each time it opens.
    private let rowMenu = NSMenu()

    /// Nesting depth of "suppress the selection callback" scopes. While > 0, the
    /// outline's selection-changed delegate is a no-op, so programmatic selection
    /// never echoes back through `onSelect`. A counter (not a one-shot flag) so a
    /// single scope absorbs *both* the notification `reloadData()` posts when it
    /// drops the selection and the one the following re-selection posts — AppKit
    /// delivers these synchronously within the scope.
    private var selectionSuppressionDepth = 0

    /// Runs `body` with `onSelect` suppressed for any selection changes it makes.
    private func suppressingSelectionCallbacks(_ body: () -> Void) {
        selectionSuppressionDepth += 1
        defer { selectionSuppressionDepth -= 1 }
        body()
    }

    private var sections: [TopicListSection] = []
    /// Stable per-section node instances. NSOutlineView identifies items by
    /// reference, so the outline must always be handed the same `TopicListNode`
    /// instance for a given logical row. Rebuilding `rootNodes` on every access
    /// (the previous behaviour) made `row(forItem:)` always return -1, which
    /// in turn made `selectItem(withId:)` silently no-op.
    private var rootNodesCache: [TopicListNode] = []
    // Self-fitting: its single column always fills the (content-sized) sidebar
    // width on every layout pass, so rows never clip their labels regardless of
    // when the enclosing split view settles the sidebar's width.
    private let outlineView = ColumnFillingOutlineView()
    private let scrollView = NSScrollView()

    // Optional title header shown above the list, and an optional client footer
    // (e.g. add/remove/actions) below it. Both collapse to zero height when
    // unset, since they're arranged subviews of `contentStack`.
    private var listTitle: String?
    private let titleLabel = NSTextField(labelWithString: "")
    private let headerView = NSView()
    // Header contents stack vertically — title, then an optional client
    // accessory (the settings window puts its search field here, the way
    // System Settings leads its sidebar with one).
    private let headerStack = NSStackView()
    private let accessoryContainer = NSView()
    private var headerAccessoryView: NSView?
    private let footerContainer = NSView()
    private var footerView: NSView?
    private let contentStack = NSStackView()

    // Keeps the sidebar painted in the active theme's window-background color.
    private var themeObserver: ThemePaletteObserver?

    /// The id `selectItem(withId:)` was given before the view loaded.
    private var pendingSelectionID: String?

    open override func loadView() {
        let column = NSTableColumn(identifier: NSUserInterfaceItemIdentifier("TopicListColumn"))
        column.title = ""
        // The single column fills the outline's width (see ColumnFillingOutlineView),
        // so rows never clip their labels.
        column.resizingMask = .autoresizingMask
        outlineView.addTableColumn(column)
        outlineView.outlineTableColumn = column
        outlineView.headerView = nil
        // The outline itself, as well as each row's label below: a list nothing
        // names is a gap in every accessibility coverage walk, and every topic
        // list is the same kind of control wherever it is placed.
        outlineView.accessibilityID(outlineAccessibilityIdentifierForList)
        outlineView.setAccessibilityLabel(outlineAccessibilityLabel)
        // `.inset`, never `.sourceList` or `.automatic`: inside a split view's
        // sidebar item `.automatic` resolves to `.sourceList`, which draws the
        // system's vibrant selection over `ThemedTableRowView` and blends the
        // labels with the material behind them, so a dark theme's row text fell
        // to 2.6:1 and its selected row to 1.2:1. `.inset` keeps the source
        // list's row geometry and leaves every colour to the palette.
        outlineView.style = .inset
        // The selection draws its own outline; AppKit's focus ring vanishes in a non-key window.
        outlineView.focusRingType = .none
        outlineView.rowSizeStyle = .default
        // Flat list (no disclosure triangles) — reclaim the per-level indent so
        // the row's own leading inset is the only left margin, keeping the
        // content-sized width honest.
        outlineView.indentationPerLevel = 0
        outlineView.columnAutoresizingStyle = .uniformColumnAutoresizingStyle
        outlineView.dataSource = self
        outlineView.delegate = self
        outlineView.target = self
        outlineView.doubleAction = #selector(outlineDoubleClicked(_:))
        outlineView.registerForDraggedTypes([Self.itemPasteboardType])
        outlineView.setDraggingSourceOperationMask([.generic, .copy], forLocal: true)
        rowMenu.delegate = self
        outlineView.menu = rowMenu
        // `setItems`/`setSections` can run before the view ever loads — a
        // caller populating the list from its own `init()`, before the owning
        // window is ever shown, is the common case for a window whose sidebar
        // tracks a model (`RecordDetailWindowController`). `reloadData()` at
        // that point is a no-op: `dataSource` above is what makes it query
        // anything, and it wasn't assigned yet. `rootNodesCache` still holds
        // whatever was set, so reload against it now that the outline can
        // actually ask for it — without this, the list stays empty until
        // something reloads it a second time after the window has shown.
        outlineView.reloadData()
        outlineView.expandItem(nil, expandChildren: true)
        // A selection asked for before this point had no rows to land on; it
        // was held until now for the same reason the items were.
        if let pending = pendingSelectionID {
            pendingSelectionID = nil
            selectRow(forId: pending)
        }

        scrollView.documentView = outlineView
        scrollView.hasVerticalScroller = true
        // Overlay + autohide: the scroller floats over the content and only
        // appears while scrolling *and* only when the list actually overflows, so
        // a short topic list shows no scroller gutter.
        scrollView.scrollerStyle = .overlay
        scrollView.autohidesScrollers = true
        scrollView.drawsBackground = true
        scrollView.translatesAutoresizingMaskIntoConstraints = false

        configureHeader()
        applyFooterView()

        contentStack.orientation = .vertical
        contentStack.alignment = .leading
        contentStack.spacing = 0
        contentStack.translatesAutoresizingMaskIntoConstraints = false
        contentStack.addArrangedSubview(headerView)
        contentStack.addArrangedSubview(scrollView)
        contentStack.addArrangedSubview(footerContainer)
        for sub in [headerView, scrollView, footerContainer] {
            sub.widthAnchor.constraint(equalTo: contentStack.widthAnchor).isActive = true
        }
        // The list soaks up the free vertical space; the header/footer keep their
        // natural height (a hidden arranged subview collapses to zero in the stack).
        scrollView.setContentHuggingPriority(.defaultLow, for: .vertical)
        headerView.setContentHuggingPriority(.required, for: .vertical)
        footerContainer.setContentHuggingPriority(.required, for: .vertical)

        // The stack sits inside a plain root rather than *being* the view, and
        // its top is pinned to the safe area: in a window whose content runs the
        // full height (the settings window, so the sidebar's fill reaches up
        // behind the window buttons) the titlebar overlaps this view, and the
        // list has to begin below it. Everywhere else that inset is zero and
        // nothing moves.
        let root = NSView()
        root.translatesAutoresizingMaskIntoConstraints = false
        root.addSubview(contentStack)
        NSLayoutConstraint.activate([
            contentStack.topAnchor.constraint(equalTo: root.safeAreaLayoutGuide.topAnchor),
            contentStack.leadingAnchor.constraint(equalTo: root.leadingAnchor),
            contentStack.trailingAnchor.constraint(equalTo: root.trailingAnchor),
            contentStack.bottomAnchor.constraint(equalTo: root.bottomAnchor)
        ])
        self.view = root
        applyGroupAccessibility()

        themeObserver = ThemePaletteObserver(host: view) { [weak self] palette in
            self?.applyTheme(palette)
        }
    }

    private func applyTheme(_ palette: SemanticPalette) {
        let background = palette.windowBackgroundColor
        // The root too, not just the stack: the strip it holds behind the
        // titlebar is the sidebar's, and an unpainted root shows the window
        // through it as a differently coloured band above the list.
        view.wantsLayer = true
        view.layer?.backgroundColor = background.cgColor
        contentStack.wantsLayer = true
        contentStack.layer?.backgroundColor = background.cgColor
        headerView.wantsLayer = true
        headerView.layer?.backgroundColor = background.cgColor
        footerContainer.wantsLayer = true
        footerContainer.layer?.backgroundColor = background.cgColor
        titleLabel.font = palette.font(.button)
        titleLabel.textColor = palette.secondaryTextColor
        scrollView.backgroundColor = background
        outlineView.backgroundColor = background

        // reloadData() repaints the rows' themed text, but it can also drop the
        // outline's selection — and a theme change is exactly what triggers this,
        // so without restoring it the highlighted row loses its highlight on every
        // theme switch. Suppress across the whole reload+restore: reloadData()'s
        // own selection-drop would otherwise fire a spurious onSelect(nil) (which
        // clears the detail pane), and the restore fires another callback — a
        // scope absorbs both.
        let selection = outlineView.selectedRowIndexes
        suppressingSelectionCallbacks {
            outlineView.reloadData()
            if !selection.isEmpty, outlineView.selectedRowIndexes != selection {
                outlineView.selectRowIndexes(selection, byExtendingSelection: false)
            }
        }
    }

    // MARK: - Title header + footer

    /// Sets the sidebar's title, shown as a header above the list. A nil or empty
    /// title hides the header entirely.
    open func setTitle(_ title: String?) {
        listTitle = title
        outlineView.setAccessibilityLabel(outlineAccessibilityLabel)
        if isViewLoaded {
            applyGroupAccessibility()
            updateHeaderVisibility()
        }
    }

    /// The whole sidebar (title, list and footer) is one AX group,
    /// `<list id>.sidebar`, so VoiceOver reads its footer's buttons with the
    /// list rather than after whatever sits beside the sidebar: a plain view
    /// is flattened, and its children become siblings of the detail pane.
    private func applyGroupAccessibility() {
        view.setAccessibilityElement(true)
        view.setAccessibilityRole(.group)
        view.setAccessibilityLabel(outlineAccessibilityLabel)
        // An identifier the owner gave the view (Accounts' `accounts.list`) stays.
        let current = view.accessibilityIdentifier()
        if current.isEmpty || current.hasSuffix(".sidebar") {
            view.setAccessibilityIdentifier(outlineAccessibilityIdentifierForList + ".sidebar")
        }
    }

    /// What VoiceOver calls the list: its title, or "Topics" for an untitled one.
    var outlineAccessibilityLabel: String {
        guard let listTitle, !listTitle.isEmpty else { return "Topics" }
        return listTitle
    }

    /// Installs (or, with nil, clears) a client footer pinned below the list —
    /// e.g. an add / remove / actions bar. The footer spans the sidebar width.
    open func setFooterView(_ view: NSView?) {
        footerView = view
        if isViewLoaded { applyFooterView() }
    }

    /// Installs (or, with nil, clears) a view directly under the sidebar's title
    /// and above the list — a search field, a filter bar, a segmented scope. It
    /// spans the header's width; an unset accessory collapses to nothing.
    open func setHeaderAccessoryView(_ view: NSView?) {
        headerAccessoryView = view
        if isViewLoaded {
            applyHeaderAccessoryView()
            updateHeaderVisibility()
        }
    }

    private func configureHeader() {
        titleLabel.lineBreakMode = .byTruncatingTail
        titleLabel.translatesAutoresizingMaskIntoConstraints = false
        headerView.translatesAutoresizingMaskIntoConstraints = false

        headerStack.orientation = .vertical
        headerStack.alignment = .leading
        headerStack.spacing = CellMetrics.headerAccessorySpacing
        headerStack.translatesAutoresizingMaskIntoConstraints = false
        headerView.addSubview(headerStack)

        headerStack.addArrangedSubview(titleLabel)
        accessoryContainer.translatesAutoresizingMaskIntoConstraints = false
        headerStack.addArrangedSubview(accessoryContainer)

        NSLayoutConstraint.activate([
            headerStack.leadingAnchor.constraint(
                equalTo: headerView.leadingAnchor, constant: CellMetrics.titleLeadingInset),
            headerStack.trailingAnchor.constraint(
                equalTo: headerView.trailingAnchor, constant: -CellMetrics.headerTrailingInset),
            headerStack.topAnchor.constraint(equalTo: headerView.topAnchor, constant: 10),
            headerStack.bottomAnchor.constraint(equalTo: headerView.bottomAnchor, constant: -6),
            // The stack aligns leading, so neither child is stretched — but
            // neither may overflow the sidebar either.
            titleLabel.widthAnchor.constraint(lessThanOrEqualTo: headerStack.widthAnchor),
            accessoryContainer.widthAnchor.constraint(equalTo: headerStack.widthAnchor)
        ])

        applyHeaderAccessoryView()
        updateHeaderVisibility()
    }

    private func applyHeaderAccessoryView() {
        accessoryContainer.subviews.forEach { $0.removeFromSuperview() }
        guard let headerAccessoryView else {
            accessoryContainer.isHidden = true
            return
        }
        accessoryContainer.isHidden = false
        headerAccessoryView.translatesAutoresizingMaskIntoConstraints = false
        accessoryContainer.addSubview(headerAccessoryView)
        NSLayoutConstraint.activate([
            headerAccessoryView.leadingAnchor.constraint(equalTo: accessoryContainer.leadingAnchor),
            headerAccessoryView.trailingAnchor.constraint(equalTo: accessoryContainer.trailingAnchor),
            headerAccessoryView.topAnchor.constraint(equalTo: accessoryContainer.topAnchor),
            headerAccessoryView.bottomAnchor.constraint(equalTo: accessoryContainer.bottomAnchor)
        ])
    }

    private func updateHeaderVisibility() {
        let text = listTitle?.trimmingCharacters(in: .whitespaces) ?? ""
        titleLabel.stringValue = text
        titleLabel.isHidden = text.isEmpty
        headerView.isHidden = text.isEmpty && headerAccessoryView == nil
    }

    private func applyFooterView() {
        footerContainer.translatesAutoresizingMaskIntoConstraints = false
        footerContainer.subviews.forEach { $0.removeFromSuperview() }
        guard let footerView else {
            footerContainer.isHidden = true
            return
        }
        footerContainer.isHidden = false
        footerView.translatesAutoresizingMaskIntoConstraints = false
        footerContainer.addSubview(footerView)
        NSLayoutConstraint.activate([
            footerView.leadingAnchor.constraint(equalTo: footerContainer.leadingAnchor),
            footerView.trailingAnchor.constraint(equalTo: footerContainer.trailingAnchor),
            footerView.topAnchor.constraint(equalTo: footerContainer.topAnchor),
            footerView.bottomAnchor.constraint(equalTo: footerContainer.bottomAnchor)
        ])
    }

    /// Populate the list as a flat sequence with no section headers.
    open func setItems(_ items: [TopicListItem]) {
        setSections([TopicListSection(title: nil, items: items)])
    }

    /// Populate the list with grouped sections. Sections whose `title` is nil
    /// render their items without a header row.
    open func setSections(_ sections: [TopicListSection]) {
        // The selection is the user's place in the list, and it survives a
        // rebuild by *id*, not by row: re-sectioning or filtering (a sidebar
        // search) renumbers every row, so restoring an index would land on a
        // different item. Suppress across the whole reload+restore — otherwise
        // `reloadData()`'s own selection drop fires `onSelect(nil)` and the
        // detail pane goes blank behind a list that still looks selected.
        let selectedId = isViewLoaded ? selectedItem?.id : pendingSelectionID
        self.sections = sections
        self.rootNodesCache = Self.buildRootNodes(from: sections, prefix: itemAccessibilityPrefix)
        suppressingSelectionCallbacks {
            outlineView.reloadData()
            outlineView.expandItem(nil, expandChildren: true)
            if let selectedId { selectItem(withId: selectedId) }
        }
    }

    /// The width needed to fully show the widest row (icon + label) without
    /// truncation, so the sidebar can be sized to its content instead of an
    /// arbitrary draggable width. Mirrors the cell layout in `makeItemCell` /
    /// `makeHeaderCell` (leading inset + icon + gap + text + trailing inset) plus
    /// an allowance for the outline's internal margins and the vertical scroller.
    open func preferredWidth() -> CGFloat {
        var widest: CGFloat = 0
        // The title header participates so a long panel name never truncates.
        if let listTitle, !listTitle.isEmpty {
            widest = max(widest, CellMetrics.titleLeadingInset
                + ceil(listTitle.renderedWidth(usingFont: CellMetrics.titleFont)))
        }
        for section in sections {
            if let title = section.title, !title.isEmpty {
                widest = max(widest, CellMetrics.headerLeadingInset
                    + ceil(title.renderedWidth(usingFont: CellMetrics.headerFont)))
            }
            for item in section.items {
                widest = max(widest, Self.itemWidth(item))
            }
        }
        var width = widest + Self.outlineChromePadding
        // A footer bar (add/remove/actions) shouldn't be clipped either.
        if let footerView {
            width = max(width, footerView.fittingSize.width)
        }
        // Nor should a header accessory (a search field), which sits inside the
        // header's own leading/trailing insets rather than the outline's chrome.
        if let headerAccessoryView {
            width = max(width, headerAccessoryView.fittingSize.width
                + CellMetrics.titleLeadingInset + CellMetrics.headerTrailingInset)
        }
        return width
    }

    /// An item row's content width: chrome, its title in the font it is drawn
    /// in, and its badge with the gap before it.
    private static func itemWidth(_ item: any TopicListItemProtocol) -> CGFloat {
        let font = item.isEmphasized ? CellMetrics.emphasizedItemFont : CellMetrics.itemFont
        var width = CellMetrics.itemChromeWidth + ceil(item.title.renderedWidth(usingFont: font))
        if let badge = item.badge, !badge.isEmpty {
            width += CellMetrics.badgeGap + ceil(badge.renderedWidth(usingFont: CellMetrics.badgeFont))
        }
        if let subtitle = item.visibleSubtitle {
            width = max(width, CellMetrics.itemChromeWidth
                + ceil(subtitle.renderedWidth(usingFont: CellMetrics.subtitleFont)))
        }
        return width
    }

    /// The height of a row whose item has a subtitle: the title line and the
    /// subtitle line, with the standard row's vertical padding, never shorter
    /// than a standard row.
    static func subtitledRowHeight(standard: CGFloat) -> CGFloat {
        let lines = CellMetrics.lineHeight(CellMetrics.itemFont) + CellMetrics.lineHeight(CellMetrics.subtitleFont)
        return max(standard, ceil(lines + 2 * CellMetrics.subtitleRowPadding))
    }

    /// The one source of truth for the row layout, shared by `preferredWidth`
    /// (which measures it) and `makeItemCell`/`makeHeaderCell` (which build it),
    /// so the two can never drift and silently re-clip labels.
    @MainActor
    fileprivate enum CellMetrics {
        // The theme owns the fonts, so these read the live palette rather than
        // baking in a size — `preferredWidth()` measures with the same font the
        // cells are about to be drawn in, whichever theme is active.
        static var itemFont: NSFont { ThemePaletteObserver.currentPalette.font(.body) }
        static var headerFont: NSFont { ThemePaletteObserver.currentPalette.font(.caption) }
        static var titleFont: NSFont { ThemePaletteObserver.currentPalette.font(.button) }
        static var emphasizedItemFont: NSFont { NSFontManager.shared.convert(itemFont, toHaveTrait: .boldFontMask) }
        static var badgeFont: NSFont { ThemePaletteObserver.currentPalette.font(.caption) }
        static var subtitleFont: NSFont { ThemePaletteObserver.currentPalette.font(.caption) }
        /// Above the title and below the subtitle in a two-line row.
        static let subtitleRowPadding: CGFloat = 4
        static func lineHeight(_ font: NSFont) -> CGFloat {
            ceil(font.ascender - font.descender + font.leading)
        }
        static let badgeGap: CGFloat = 6
        static let titleLeadingInset: CGFloat = 14
        static let headerTrailingInset: CGFloat = 14
        static let headerAccessorySpacing: CGFloat = 8
        static let iconLeadingInset: CGFloat = 4
        static let iconSize: CGFloat = 16
        static let iconToTextGap: CGFloat = 6
        static let textTrailingInset: CGFloat = 4
        static let headerLeadingInset: CGFloat = 2
        /// Everything around an item row's text: leading inset + icon + gap + trailing.
        static var itemChromeWidth: CGFloat {
            iconLeadingInset + iconSize + iconToTextGap + textTrailingInset
        }
    }

    // Allowance beyond a row's own cell content: the source-list sidebar's
    // built-in leading inset, the vertical-scroller gutter, and a trailing margin.
    // These are AppKit implementation details with no public metric, so they're
    // empirical — named separately to document what the total (64) is paying for.
    private static let sourceListLeadingInset: CGFloat = 30
    private static let scrollerGutter: CGFloat = 16
    private static let trailingMargin: CGFloat = 18
    private static var outlineChromePadding: CGFloat {
        sourceListLeadingInset + scrollerGutter + trailingMargin
    }

    /// The item on the selected row, or nil when nothing — or a section header —
    /// is selected.
    open var selectedItem: (any TopicListItemProtocol)? {
        let row = outlineView.selectedRow
        guard row >= 0,
              let node = outlineView.item(atRow: row) as? TopicListNode,
              case .item(let item) = node.kind
        else { return nil }
        return item
    }

    /// Selects the row matching `id` without firing `onSelect`.
    /// No-op if the id isn't present.
    ///
    /// Before the view has loaded the outline has no rows, so the id is held
    /// and applied when it loads — a window that selects a record from its
    /// `init()` would otherwise open with nothing selected.
    open func selectItem(withId id: String) {
        guard isViewLoaded else {
            pendingSelectionID = id
            return
        }
        selectRow(forId: id)
    }

    /// Leaves no row selected, without firing `onSelect`; a selection held for
    /// the view's load is dropped too.
    open func deselectAll() {
        pendingSelectionID = nil
        guard isViewLoaded else { return }
        suppressingSelectionCallbacks { outlineView.deselectAll(nil) }
    }

    /// `selectItem(withId:)` without the loaded-view check — `loadView` needs
    /// it before `isViewLoaded` turns true.
    private func selectRow(forId id: String) {
        guard let node = rootNodesCache.first(where: { node in
            if case .item(let item) = node.kind, item.id == id { return true }
            return false
        }) else { return }
        let row = outlineView.row(forItem: node)
        // Bail if the row is already selected: selectRowIndexes would be a no-op
        // that fires no callback, so there'd be nothing to suppress anyway.
        guard row >= 0, outlineView.selectedRow != row else { return }
        suppressingSelectionCallbacks {
            outlineView.selectRowIndexes(IndexSet(integer: row), byExtendingSelection: false)
        }
    }

    // MARK: - Context menu + double-click

    /// The menu for `row`: `itemMenuProvider`'s for an item row, `headerMenuProvider`'s
    /// for a section header row, nil for a row outside the list.
    func contextMenu(forRow row: Int) -> NSMenu? {
        guard rootNodes.indices.contains(row) else { return nil }
        switch rootNodes[row].kind {
        case .header(let title): return headerMenuProvider?(title)
        case .item(let item): return itemMenuProvider?(item)
        }
    }

    /// Calls `onDoubleClick` with `row`'s item; nothing for a header row or a row
    /// outside the list.
    func doubleClick(row: Int) {
        guard rootNodes.indices.contains(row), case .item(let item) = rootNodes[row].kind else { return }
        onDoubleClick?(item)
    }

    // MARK: - Drag and drop

    /// The pasteboard writer for `row`'s item: its drag payload under
    /// `itemPasteboardType`; nil for a header row, a row outside the list, or an item
    /// the provider gives no payload.
    func pasteboardWriter(forRow row: Int) -> NSPasteboardItem? {
        guard rootNodes.indices.contains(row), case .item(let item) = rootNodes[row].kind,
              let payload = dragPayloadProvider?(item) else { return nil }
        let pasteboardItem = NSPasteboardItem()
        pasteboardItem.setString(payload, forType: Self.itemPasteboardType)
        return pasteboardItem
    }

    /// Whether `pasteboard`'s payload may be dropped on `row`: an item row
    /// `dropValidator` accepts it for.
    func canDrop(pasteboard: NSPasteboard, onRow row: Int) -> Bool {
        dropTarget(pasteboard: pasteboard, row: row) != nil
    }

    /// Delivers `pasteboard`'s payload to `onDrop` for `row`; false, delivering
    /// nothing, when the drop is not one `canDrop` allows.
    @discardableResult
    func drop(pasteboard: NSPasteboard, onRow row: Int) -> Bool {
        guard let (payload, item) = dropTarget(pasteboard: pasteboard, row: row) else { return false }
        onDrop?(payload, item)
        return true
    }

    private func dropTarget(pasteboard: NSPasteboard, row: Int) -> (String, any TopicListItemProtocol)? {
        guard rootNodes.indices.contains(row), case .item(let item) = rootNodes[row].kind,
              let payload = pasteboard.string(forType: Self.itemPasteboardType),
              let dropValidator, dropValidator(payload, item) else { return nil }
        return (payload, item)
    }

    @objc private func outlineDoubleClicked(_ sender: Any?) {
        doubleClick(row: outlineView.clickedRow)
    }

    private static func buildRootNodes(from sections: [TopicListSection], prefix: String) -> [TopicListNode] {
        var nodes: [TopicListNode] = []
        let ids = itemAccessibilityIDs(for: sections, prefix: prefix)
        var index = 0
        for section in sections {
            if let title = section.title, !title.isEmpty {
                nodes.append(.header(title, accessibilityIdentifier: section.accessibilityIdentifier))
            }
            for item in section.items {
                let node = TopicListNode.item(item)
                node.itemAccessibilityID = ids[index]
                index += 1
                nodes.append(node)
            }
        }
        return nodes
    }

    /// Each row's label identifier, in row order: `topic-list.item.<title>`,
    /// slugged from what the row is called on screen. A title the list shows
    /// more than once (Settings has a General topic and a Coding Partner >
    /// General) is qualified by its section's title,
    /// `topic-list.item.<section>.<title>`, and whatever still collides takes
    /// `-2`, `-3`, … in row order, so no two rows of one list share an id.
    /// `prefix` replaces `topic-list.item.` for a scoped list
    /// (`itemAccessibilityPrefix`).
    static func itemAccessibilityIDs(
        for sections: [TopicListSection],
        prefix: String = TopicListViewController.defaultItemAccessibilityPrefix
    ) -> [String] {
        var titleCounts: [String: Int] = [:]
        for section in sections {
            for item in section.items {
                titleCounts[AccessibilityID.slug(item.title), default: 0] += 1
            }
        }
        var taken: Set<String> = []
        var ids: [String] = []
        for section in sections {
            let sectionSlug = section.title.map(AccessibilityID.slug) ?? ""
            for item in section.items {
                let slug = AccessibilityID.slug(item.title)
                var base = prefix + slug
                if titleCounts[slug, default: 0] > 1, !sectionSlug.isEmpty {
                    base = prefix + sectionSlug + "." + slug
                }
                var id = base
                var suffix = 2
                while taken.contains(id) {
                    id = "\(base)-\(suffix)"
                    suffix += 1
                }
                taken.insert(id)
                ids.append(id)
            }
        }
        return ids
    }

    private func findItem(withId id: String) -> TopicListItemProtocol? {
        for section in sections {
            if let match = section.items.first(where: { $0.id == id }) {
                return match
            }
        }
        return nil
    }
}

// MARK: - Internal node model
//
// NSOutlineView identifies items by reference. Wrapping the Sendable value
// types in a class lets us return the same instance for the same logical
// row across reloads, which keeps NSOutlineView's selection bookkeeping
// stable.

extension TopicListViewController {
    /// An outline view whose single column fills the available width on every
    /// layout pass, so rows never clip their labels. `sizeLastColumnToFit()`
    /// after `super.layout()` is the safe primitive here — setting `column.width`
    /// directly from `layout()` re-enters `NSTableView.tile`/`setFrameSize` and
    /// throws.
    fileprivate final class ColumnFillingOutlineView: NSOutlineView {
        override func layout() {
            super.layout()
            sizeLastColumnToFit()
        }
    }
}

/// A topic row's label, which is also the row's handle in the accessibility
/// tree — so it is what answers `AXPress` by selecting the row it labels.
///
/// Nothing in an outline publishes a press otherwise: the selection is reachable
/// by mouse and keyboard only, and an assistive client can read every row in
/// this list and choose none of them. That is the same gap a Switch Control user
/// hits and the one `dev.py ax press` hits — and that second one is how this app
/// is checked on screen without taking the foreground, so a list nothing can
/// drive is a list nothing can verify.
///
/// The label rather than the cell or the row view, because AppKit synthesizes a
/// table's `AXRow` and `AXCell` elements itself: an identifier or an action put
/// on `NSTableRowView`/`NSTableCellView` never reaches the tree, and the label is
/// the row's one real element in it.
///
/// The press ends in `selectRowIndexes`, which is where a click ends too, so
/// `outlineViewSelectionDidChange` — and with it `onSelect` — fires once, on the
/// one path (`dry`). It asks `shouldSelectItem:` first because `selectRowIndexes`
/// does not: without that, a disabled "coming soon" row would be selectable
/// through accessibility and not by mouse, a difference no caller asked for.
private final class TopicListItemLabel: NSTextField {

    override func accessibilityPerformPress() -> Bool {
        var ancestor: NSView? = superview
        while let view = ancestor, !(view is NSOutlineView) { ancestor = view.superview }
        guard let outlineView = ancestor as? NSOutlineView else { return false }

        let row = outlineView.row(for: self)
        guard row >= 0 else { return false }
        if let item = outlineView.item(atRow: row),
           outlineView.delegate?.outlineView?(outlineView, shouldSelectItem: item) == false {
            return false
        }
        outlineView.selectRowIndexes(IndexSet(integer: row), byExtendingSelection: false)
        return true
    }

    /// AppKit decides which actions to publish from what the class implements,
    /// and the selector above is the only one this type adds. Spelling it out
    /// keeps the answer from depending on that inference.
    override func isAccessibilitySelectorAllowed(_ selector: Selector) -> Bool {
        if selector == #selector(accessibilityPerformPress) { return true }
        return super.isAccessibilitySelectorAllowed(selector)
    }
}

/// An item row's cell: the standard image and label, plus a trailing badge.
private final class TopicListItemCell: NSTableCellView {
    let badgeLabel = NSTextField(labelWithString: "")
    let subtitleLabel = NSTextField(labelWithString: "")
    /// Title centred in the row: active while there is no subtitle.
    var titleCentered: NSLayoutConstraint?
    /// Title bottom on the row's centre line, the subtitle under it: active
    /// while a subtitle shows.
    var titleAboveCenter: NSLayoutConstraint?

    func setSubtitle(_ subtitle: String?) {
        let text = subtitle ?? ""
        subtitleLabel.stringValue = text
        subtitleLabel.isHidden = text.isEmpty
        // Deactivate before activating, so the two never conflict for a pass.
        if text.isEmpty {
            titleAboveCenter?.isActive = false
            titleCentered?.isActive = true
        } else {
            titleCentered?.isActive = false
            titleAboveCenter?.isActive = true
        }
    }
    /// The cell's elements without its icon. `setAccessibilityElement(false)`
    /// on the image view alone did not keep `NSTableCellView` from listing it,
    /// so VoiceOver still read "CPU chip" after the title it sits left of.
    override func accessibilityChildren() -> [Any]? {
        Self.childrenWithoutIcon(super.accessibilityChildren(), icon: imageView)
    }

    /// VoiceOver reads `AXChildrenInNavigationOrder`, which AppKit answers
    /// apart from `AXChildren`, title first and icon after; the icon goes here too.
    override func accessibilityChildrenInNavigationOrder() -> [any NSAccessibilityElementProtocol]? {
        super.accessibilityChildrenInNavigationOrder()?.filter { child in
            Self.childrenWithoutIcon([child], icon: imageView)?.isEmpty == false
        }
    }

    /// `children` minus `icon`, and minus any element whose parent view is it
    /// (AppKit can publish an image view through its cell).
    static func childrenWithoutIcon(_ children: [Any]?, icon: NSView?) -> [Any]? {
        guard let children, let icon else { return children }
        return children.filter { child in
            if let view = child as? NSView { return view !== icon }
            if let cell = child as? NSCell { return cell.controlView !== icon }
            return true
        }
    }

    /// Title trailing ≤ badge leading − gap. Active only while the badge shows,
    /// so a row without one lays out exactly as `preferredWidth` measures it.
    var titleToBadge: NSLayoutConstraint?

    func setBadge(_ badge: String?) {
        let text = badge ?? ""
        badgeLabel.stringValue = text
        badgeLabel.isHidden = text.isEmpty
        titleToBadge?.isActive = !text.isEmpty
    }
}

private final class TopicListNode: NSObject {
    enum Kind {
        case header(String)
        case item(TopicListItemProtocol)
    }
    let kind: Kind
    /// A header's accessibility identifier, from its section.
    var headerAccessibilityID: String?
    /// An item's label identifier, unique within its list
    /// (`TopicListViewController.itemAccessibilityIDs(for:)`).
    var itemAccessibilityID: String?
    init(kind: Kind) { self.kind = kind }

    static func header(_ title: String, accessibilityIdentifier: String? = nil) -> TopicListNode {
        let node = TopicListNode(kind: .header(title))
        node.headerAccessibilityID = accessibilityIdentifier
        return node
    }
    static func item(_ item: TopicListItemProtocol) -> TopicListNode { .init(kind: .item(item)) }
}

extension TopicListViewController {
    fileprivate var rootNodes: [TopicListNode] { rootNodesCache }
}

// MARK: - NSMenuDelegate

extension TopicListViewController: NSMenuDelegate {
    /// Moves the clicked row's menu items into the outline's menu as it opens; with no
    /// menu for the click it opens empty, which AppKit does not show.
    public func menuNeedsUpdate(_ menu: NSMenu) {
        guard menu === rowMenu else { return }
        menu.replaceItems(withItemsOf: contextMenu(forRow: outlineView.clickedRow))
    }
}

// MARK: - NSOutlineViewDataSource

extension TopicListViewController: NSOutlineViewDataSource {

    public func outlineView(_ outlineView: NSOutlineView, numberOfChildrenOfItem item: Any?) -> Int {
        item == nil ? rootNodes.count : 0
    }

    public func outlineView(_ outlineView: NSOutlineView, child index: Int, ofItem item: Any?) -> Any {
        rootNodes[index]
    }

    public func outlineView(_ outlineView: NSOutlineView, isItemExpandable item: Any) -> Bool {
        false
    }

    public func outlineView(_ outlineView: NSOutlineView, pasteboardWriterForItem item: Any) -> NSPasteboardWriting? {
        pasteboardWriter(forRow: outlineView.row(forItem: item))
    }

    public func outlineView(
        _ outlineView: NSOutlineView, validateDrop info: NSDraggingInfo, proposedItem item: Any?,
        proposedChildIndex index: Int
    ) -> NSDragOperation {
        guard let item, index == NSOutlineViewDropOnItemIndex,
              canDrop(pasteboard: info.draggingPasteboard, onRow: outlineView.row(forItem: item)) else { return [] }
        return .generic
    }

    public func outlineView(
        _ outlineView: NSOutlineView, acceptDrop info: NSDraggingInfo, item: Any?, childIndex index: Int
    ) -> Bool {
        guard let item, index == NSOutlineViewDropOnItemIndex else { return false }
        return drop(pasteboard: info.draggingPasteboard, onRow: outlineView.row(forItem: item))
    }
}

// MARK: - NSOutlineViewDelegate

extension TopicListViewController: NSOutlineViewDelegate {

    public func outlineView(_ outlineView: NSOutlineView, isGroupItem item: Any) -> Bool {
        guard let node = item as? TopicListNode, case .header = node.kind else { return false }
        return true
    }

    public func outlineView(_ outlineView: NSOutlineView, shouldSelectItem item: Any) -> Bool {
        guard let node = item as? TopicListNode, case .item = node.kind else { return false }
        return true
    }

    public func outlineView(_ outlineView: NSOutlineView, viewFor tableColumn: NSTableColumn?, item: Any) -> NSView? {
        guard let node = item as? TopicListNode else { return nil }
        // The outline's scope, not `view`'s: `loadView` reloads the outline
        // before it assigns `view`, so reading `view` here re-entered
        // `loadView` for a list populated before it loaded (a section's topic
        // list) — a second column, every row drawn twice side by side. Inside
        // the hierarchy the outline resolves to the same scope.
        let palette = outlineView.resolvedThemeScope.palette

        switch node.kind {
        case .header(let title):
            let id = NSUserInterfaceItemIdentifier("TopicListHeader")
            let cell = outlineView.makeView(withIdentifier: id, owner: nil) as? NSTableCellView
                ?? Self.makeHeaderCell(identifier: id)
            cell.textField?.stringValue = title
            // Set on every use, cleared when absent: header cells are pooled.
            cell.textField?.setAccessibilityIdentifier(node.headerAccessibilityID)
            (cell.textField as? TopicListHeaderLabel)?.menuProvider = { [weak self] in
                self?.headerMenuProvider?(title)
            }
            cell.textField?.font = CellMetrics.headerFont
            cell.textField?.textColor = palette.secondaryTextColor
            return cell

        case .item(let item):
            let id = NSUserInterfaceItemIdentifier("TopicListItem")
            let cell = outlineView.makeView(withIdentifier: id, owner: nil) as? NSTableCellView
                ?? Self.makeItemCell(identifier: id)
            // On the label and not on the cell or the row view, because those
            // two are not what an assistive client sees: AppKit synthesizes the
            // `AXRow` and `AXCell` elements of a table itself, and an identifier
            // set on `NSTableRowView`/`NSTableCellView` does not reach them. The
            // label is the row's only real element in the tree, so it carries
            // the row's name — and, in `TopicListItemLabel`, the row's press.
            //
            // Slugged from the title rather than `item.id`, because the id is
            // the caller's private key — the settings window's is the panel's
            // index in an array, so `topic-list.item.2` names the third row and
            // says nothing about which row that is, and renames itself whenever
            // a panel is inserted above it. The title is what the row is called
            // on screen, which is what someone driving the list knows about it.
            //
            // Set here and not in `makeItemCell`, alongside the title it is
            // derived from: cells are pooled, so an identifier baked in at
            // creation names whichever row the cell was first used for, forever.
            let labelID = node.itemAccessibilityID ?? itemAccessibilityPrefix + AccessibilityID.slug(item.title)
            cell.textField?.accessibilityID(labelID)
            cell.textField?.stringValue = item.title
            // Cells are pooled, so the font is reapplied here alongside the color
            // rather than at creation — a font baked in stays stale after a swap.
            cell.textField?.font = item.isEmphasized ? CellMetrics.emphasizedItemFont : CellMetrics.itemFont
            if let itemCell = cell as? TopicListItemCell {
                let badgeLabel = itemCell.badgeLabel
                itemCell.setBadge(item.badge)
                badgeLabel.font = CellMetrics.badgeFont
                badgeLabel.textColor = palette.secondaryTextColor
                badgeLabel.accessibilityID(labelID + ".badge")
                itemCell.setSubtitle(item.visibleSubtitle)
                itemCell.subtitleLabel.font = CellMetrics.subtitleFont
                itemCell.subtitleLabel.textColor = item.isDisabled
                    ? palette.tertiaryTextColor : palette.secondaryTextColor
                itemCell.subtitleLabel.accessibilityID(labelID + ".subtitle")
            }
            cell.textField?.textColor = item.isDisabled ? palette.tertiaryTextColor : palette.primaryTextColor
            cell.textField?.alphaValue = 1.0
            cell.imageView?.image = item.icon
            cell.imageView?.contentTintColor = item.isDisabled
                ? palette.tertiaryTextColor
                : palette.accentColor
            return cell
        }
    }

    public func outlineView(
        _ outlineView: NSOutlineView,
        rowViewForItem item: Any
    ) -> NSTableRowView? {
        // Self-themed: it observes the palette and repaints on theme change.
        let row = ThemedTableRowView(frame: .zero)
        row.drawsSelectionOutline = true
        return row
    }

    public func outlineViewSelectionDidChange(_ notification: Notification) {
        if selectionSuppressionDepth > 0 { return }
        onSelect?(selectedItem)
    }

    /// A row whose item has a subtitle is two lines tall; every other row keeps
    /// the outline's standard height.
    public func outlineView(_ outlineView: NSOutlineView, heightOfRowByItem item: Any) -> CGFloat {
        guard let node = item as? TopicListNode, case .item(let topic) = node.kind,
              topic.visibleSubtitle != nil
        else { return outlineView.rowHeight }
        return Self.subtitledRowHeight(standard: outlineView.rowHeight)
    }

    public func outlineView(_ outlineView: NSOutlineView, shouldShowOutlineCellForItem item: Any) -> Bool {
        false
    }

    // MARK: - Cell factories

    private static func makeHeaderCell(identifier: NSUserInterfaceItemIdentifier) -> NSTableCellView {
        let cell = NSTableCellView()
        cell.identifier = identifier
        let textField = TopicListHeaderLabel(labelWithString: "")
        textField.translatesAutoresizingMaskIntoConstraints = false
        cell.addSubview(textField)
        cell.textField = textField
        NSLayoutConstraint.activate([
            textField.leadingAnchor.constraint(
                equalTo: cell.leadingAnchor, constant: CellMetrics.headerLeadingInset),
            textField.centerYAnchor.constraint(equalTo: cell.centerYAnchor)
        ])
        return cell
    }

    private static func makeItemCell(identifier: NSUserInterfaceItemIdentifier) -> NSTableCellView {
        let cell = TopicListItemCell()
        cell.identifier = identifier

        let imageView = NSImageView()
        imageView.translatesAutoresizingMaskIntoConstraints = false
        // The icon decorates the label beside it, which names the topic. As an
        // element of its own, VoiceOver read a symbol's built-in description
        // ("CPU chip") after the title it sits left of.
        imageView.setAccessibilityElement(false)
        imageView.cell?.setAccessibilityElement(false)

        // `TopicListItemLabel` and not a bare `NSTextField`: the subclass exists
        // only to answer `AXPress`, which is what makes a row choosable by
        // anything other than a mouse or the keyboard.
        let textField = TopicListItemLabel(labelWithString: "")
        textField.lineBreakMode = .byTruncatingTail
        textField.translatesAutoresizingMaskIntoConstraints = false

        // The badge keeps its full width and the title truncates first.
        let badgeLabel = cell.badgeLabel
        badgeLabel.translatesAutoresizingMaskIntoConstraints = false
        badgeLabel.isHidden = true
        badgeLabel.setContentCompressionResistancePriority(.required, for: .horizontal)
        badgeLabel.setContentHuggingPriority(.required, for: .horizontal)

        let subtitleLabel = cell.subtitleLabel
        subtitleLabel.lineBreakMode = .byTruncatingTail
        subtitleLabel.translatesAutoresizingMaskIntoConstraints = false
        subtitleLabel.isHidden = true

        cell.addSubview(imageView)
        cell.addSubview(textField)
        cell.addSubview(badgeLabel)
        cell.addSubview(subtitleLabel)
        cell.imageView = imageView
        cell.textField = textField

        NSLayoutConstraint.activate([
            imageView.leadingAnchor.constraint(
                equalTo: cell.leadingAnchor, constant: CellMetrics.iconLeadingInset),
            imageView.centerYAnchor.constraint(equalTo: cell.centerYAnchor),
            imageView.widthAnchor.constraint(equalToConstant: CellMetrics.iconSize),
            imageView.heightAnchor.constraint(equalToConstant: CellMetrics.iconSize),

            textField.leadingAnchor.constraint(
                equalTo: imageView.trailingAnchor, constant: CellMetrics.iconToTextGap),
            textField.trailingAnchor.constraint(
                lessThanOrEqualTo: cell.trailingAnchor, constant: -CellMetrics.textTrailingInset),

            subtitleLabel.topAnchor.constraint(equalTo: textField.bottomAnchor),
            subtitleLabel.leadingAnchor.constraint(equalTo: textField.leadingAnchor),
            subtitleLabel.trailingAnchor.constraint(
                lessThanOrEqualTo: cell.trailingAnchor, constant: -CellMetrics.textTrailingInset),

            badgeLabel.trailingAnchor.constraint(
                equalTo: cell.trailingAnchor, constant: -CellMetrics.textTrailingInset),
            badgeLabel.firstBaselineAnchor.constraint(equalTo: textField.firstBaselineAnchor)
        ])
        // One of these two is active, chosen by `setSubtitle`.
        let centered = textField.centerYAnchor.constraint(equalTo: cell.centerYAnchor)
        centered.isActive = true
        cell.titleCentered = centered
        cell.titleAboveCenter = textField.bottomAnchor.constraint(equalTo: cell.centerYAnchor)
        // Activated by `setBadge` only while a badge shows.
        cell.titleToBadge = textField.trailingAnchor.constraint(
            lessThanOrEqualTo: badgeLabel.leadingAnchor, constant: -CellMetrics.badgeGap)

        return cell
    }
}

/// A section header's label. AppKit offers no AXShowMenu on a group row, so the
/// header's own menu (`headerMenuProvider`'s), which a right-click opens, is
/// offered here instead, for VoiceOver and scripts; no menu declines the action.
final class TopicListHeaderLabel: NSTextField {
    var menuProvider: (() -> NSMenu?)?

    override func accessibilityPerformShowMenu() -> Bool {
        guard let menu = menuProvider?() else { return false }
        menu.popUp(positioning: nil, at: NSPoint(x: 0, y: bounds.maxY), in: self)
        return true
    }
}
