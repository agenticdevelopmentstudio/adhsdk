// macOS/Features/AgentActivity/AgentActivityViewController.swift
import AppKit
import AgenticDeveloperHubSDKAgents
import AgenticDeveloperHubSDKCore
import AgenticDeveloperHubSDKCoreUI
import AgenticDeveloperHubSDKCoreMacOS

/// Every change the agent, an external model or the user made to notices and
/// display rules, with Undo.
///
/// ```
/// Show [All|Agent|External|You]                       [⌕ Search      ]
/// Time   By        Change
/// 10:43  Agent     update_overrides ci / error → Full Screen      [Undo]
///                  approved by you · “you asked for CI failures…”
/// 10:31  You       snooze “Standup” 10 min                        Undone
///                  rooster CLI
/// ```
///
/// It loads the whole log through the client when it appears and whenever its
/// window becomes key, stays live from `client.activityFeed()`, and runs Undo
/// through the client; the host supplies only the client and the labels. The
/// logic (filter, search, texts, load and feed ordering) is in
/// `AgentActivityRowModel` and `AgentActivityEntries`.
///
/// Recipe: `cookbook/ai/agents/agent-activity-view`.
@MainActor
public final class AgentActivityViewController: NSViewController {

    private let client: AgentClient
    private let labels: AgentActivityLabels

    private(set) var store = AgentActivityEntries()
    /// The rows the table lists, after the filter and the search.
    private(set) var rows: [AgentActivityRowModel] = []
    private(set) var filter: AgentActivityFilter = .all
    private(set) var searchText = ""
    /// Entries whose Undo call is running.
    private(set) var undoing: Set<UUID> = []
    /// Refusal texts showing in a row's trailing cell.
    private(set) var refusals: [UUID: String] = [:]
    /// How long a refusal shows; tests shorten it.
    var refusalDuration: Duration = .seconds(4)

    private var loadGeneration = 0
    private var feedTask: Task<Void, Never>?
    private var keyObserver: (any NSObjectProtocol)?
    private var themeObserver: ThemePaletteObserver?
    private var palette = ThemePaletteObserver.currentPalette

    private let showLabel = NSTextField(labelWithString: AgentActivityText.show)
    let filterControl = NSSegmentedControl(
        labels: AgentActivityFilter.allCases.map(\.title), trackingMode: .selectOne, target: nil, action: nil)
    let searchField = NSSearchField()
    private let scrollView = NSScrollView()
    let tableView = NSTableView()
    let placeholderLabel = NSTextField(wrappingLabelWithString: "")

    enum Column: String, CaseIterable {
        case time, actor, change, action

        var title: String {
            switch self {
            case .time: return AgentActivityText.columnTime
            case .actor: return AgentActivityText.columnBy
            case .change: return AgentActivityText.columnChange
            case .action: return ""
            }
        }
    }

    public init(client: AgentClient, labels: AgentActivityLabels) {
        self.client = client
        self.labels = labels
        super.init(nibName: nil, bundle: nil)
        title = AgentActivityText.title
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError() }

    isolated deinit {
        feedTask?.cancel()
        if let keyObserver { NotificationCenter.default.removeObserver(keyObserver) }
    }

    // MARK: - Lifecycle

    public override func loadView() {
        let root = NSView(frame: NSRect(x: 0, y: 0, width: 760, height: 460))
        root.wantsLayer = true
        let toolbar = makeToolbar()
        configureTable()
        scrollView.documentView = tableView
        scrollView.hasVerticalScroller = true
        scrollView.translatesAutoresizingMaskIntoConstraints = false
        placeholderLabel.alignment = .center
        placeholderLabel.isHidden = true
        placeholderLabel.translatesAutoresizingMaskIntoConstraints = false
        [toolbar, scrollView, placeholderLabel].forEach(root.addSubview)
        NSLayoutConstraint.activate([
            toolbar.topAnchor.constraint(equalTo: root.topAnchor, constant: 10),
            toolbar.leadingAnchor.constraint(equalTo: root.leadingAnchor, constant: 12),
            toolbar.trailingAnchor.constraint(equalTo: root.trailingAnchor, constant: -12),
            scrollView.topAnchor.constraint(equalTo: toolbar.bottomAnchor, constant: 8),
            scrollView.leadingAnchor.constraint(equalTo: root.leadingAnchor),
            scrollView.trailingAnchor.constraint(equalTo: root.trailingAnchor),
            scrollView.bottomAnchor.constraint(equalTo: root.bottomAnchor),
            placeholderLabel.centerXAnchor.constraint(equalTo: scrollView.centerXAnchor),
            placeholderLabel.centerYAnchor.constraint(equalTo: scrollView.centerYAnchor),
            placeholderLabel.widthAnchor.constraint(lessThanOrEqualToConstant: 420),
            placeholderLabel.leadingAnchor.constraint(greaterThanOrEqualTo: root.leadingAnchor, constant: 30)
        ])
        view = root
    }

    public override func viewDidLoad() {
        super.viewDidLoad()
        themeObserver = ThemePaletteObserver { [weak self] palette in
            self?.applyTheme(palette)
        }
        startFeed()
        refresh()
    }

    public override func viewDidAppear() {
        super.viewDidAppear()
        observeKeyWindow()
        Task { [weak self] in await self?.load() }
    }

    public override func viewWillDisappear() {
        super.viewWillDisappear()
        if let keyObserver { NotificationCenter.default.removeObserver(keyObserver) }
        keyObserver = nil
    }

    private func observeKeyWindow() {
        guard keyObserver == nil, let window = view.window else { return }
        keyObserver = NotificationCenter.default.addObserver(
            forName: NSWindow.didBecomeKeyNotification, object: window, queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated {
                guard let self else { return }
                Task { await self.load() }
            }
        }
    }

    private func startFeed() {
        guard feedTask == nil else { return }
        let feed = client.activityFeed()
        feedTask = Task { [weak self] in
            for await item in feed {
                guard let self else { return }
                self.apply(item)
            }
        }
    }

    // MARK: - Data

    /// Loads every entry, replacing those held; feed items that arrive while
    /// it runs are applied after it. Only the newest of overlapping loads
    /// lands.
    func load() async {
        loadGeneration += 1
        let generation = loadGeneration
        store.beginLoad()
        do {
            let entries = try await client.activity(limit: -1, agent: nil, session: nil)
            guard generation == loadGeneration else { return }
            store.finishLoad(entries)
        } catch {
            guard generation == loadGeneration else { return }
            store.failLoad()
        }
        refresh()
    }

    /// Loads every entry again: what a host calls when its transport
    /// reconnected, since feed items sent while it was down were lost.
    public func reload() {
        Task { [weak self] in await self?.load() }
    }

    func apply(_ item: ActivityFeedItem) {
        store.apply(item)
        refresh()
    }

    /// Runs Undo for one entry: one call at a time per entry, a refusal shown
    /// for `refusalDuration`, and a reload after `already_undone` or
    /// `conflict`.
    func undo(entry id: UUID) async {
        guard !undoing.contains(id) else { return }
        undoing.insert(id)
        refresh()
        do {
            let result = try await client.undo(entry: id, caller: labels.undoCaller)
            undoing.remove(id)
            store.apply(result)
            refresh()
        } catch {
            undoing.remove(id)
            showRefusal(AgentActivityRowModel.refusalText(for: error), for: id)
            if AgentActivityRowModel.refusalNeedsReload(error) { await load() }
        }
    }

    private func showRefusal(_ text: String, for id: UUID) {
        refusals[id] = text
        refresh()
        NSAccessibility.post(element: tableView, notification: .announcementRequested, userInfo: [
            .announcement: text, .priority: NSAccessibilityPriorityLevel.medium.rawValue
        ])
        let duration = refusalDuration
        Task { [weak self] in
            try? await Task.sleep(for: duration)
            guard let self, self.refusals[id] == text else { return }
            self.refusals[id] = nil
            self.refresh()
        }
    }

    /// Re-filters what is held (never a load) and redraws.
    private func refresh() {
        rows = store.rows(labels: labels, filter: filter, search: searchText)
        guard isViewLoaded else { return }
        switch store.content(of: rows) {
        case .rows: showPlaceholder(nil)
        case .empty: showPlaceholder(AgentActivityText.empty)
        case .noMatch: showPlaceholder(AgentActivityText.noMatch)
        case .unavailable: showPlaceholder(labels.unavailableText)
        }
        tableView.reloadData()
    }

    private func showPlaceholder(_ text: String?) {
        placeholderLabel.stringValue = text ?? ""
        placeholderLabel.isHidden = text == nil
        scrollView.isHidden = text != nil
    }

    /// The text the area shows instead of the table, or nil when the table shows.
    var placeholderText: String? { placeholderLabel.isHidden ? nil : placeholderLabel.stringValue }

    /// What a row's trailing cell says: a refusal, `Undo`, `Undone` or `—`.
    func trailingText(at index: Int) -> String {
        let row = rows[index]
        if let refusal = refusals[row.id] { return refusal }
        switch row.trailing(calendar: .current) {
        case .undo: return AgentActivityText.undo
        case .undone: return AgentActivityText.undone
        case .none: return AgentActivityText.dash
        }
    }

    // MARK: - Actions

    @objc private func filterChanged(_ sender: NSSegmentedControl) {
        filter = AgentActivityFilter(rawValue: sender.selectedSegment) ?? .all
        refresh()
    }

    @objc private func searchChanged(_ sender: NSSearchField) {
        searchText = sender.stringValue
        refresh()
    }

    /// Sets the segment as a click would.
    func select(_ filter: AgentActivityFilter) {
        filterControl.selectedSegment = filter.rawValue
        filterChanged(filterControl)
    }

    /// Sets the search as typing would.
    func search(_ text: String) {
        searchField.stringValue = text
        searchChanged(searchField)
    }

    @objc private func undoClicked(_ sender: NSButton) {
        guard let id = (sender.cell?.representedObject as? UUID) else { return }
        sender.isEnabled = false
        Task { [weak self] in await self?.undo(entry: id) }
    }

    // MARK: - Build

    private func makeToolbar() -> NSStackView {
        filterControl.selectedSegment = AgentActivityFilter.all.rawValue
        filterControl.target = self
        filterControl.action = #selector(filterChanged(_:))
        filterControl.setAccessibilityLabel(AgentActivityText.show)
        filterControl.accessibilityID("agent-activity.filter")

        searchField.placeholderString = AgentActivityText.search
        searchField.sendsSearchStringImmediately = true
        searchField.target = self
        searchField.action = #selector(searchChanged(_:))
        searchField.setAccessibilityLabel(AgentActivityText.search)
        searchField.accessibilityID("agent-activity.search")

        let spacer = NSView()
        spacer.setContentHuggingPriority(.init(1), for: .horizontal)
        let toolbar = NSStackView(views: [showLabel, filterControl, spacer, searchField])
        toolbar.orientation = .horizontal
        toolbar.spacing = 8
        toolbar.translatesAutoresizingMaskIntoConstraints = false
        searchField.widthAnchor.constraint(equalToConstant: 220).isActive = true
        return toolbar
    }

    private func configureTable() {
        tableView.usesAlternatingRowBackgroundColors = false
        tableView.gridStyleMask = []
        tableView.selectionHighlightStyle = .none
        tableView.allowsColumnReordering = false
        tableView.usesAutomaticRowHeights = true
        tableView.columnAutoresizingStyle = .uniformColumnAutoresizingStyle
        tableView.accessibilityID("agent-activity.table")
        // VoiceOver reads the table as a stop of its own, so it needs a name.
        tableView.setAccessibilityLabel("Agent Activity")
        tableView.dataSource = self
        tableView.delegate = self
        let widths: [Column: CGFloat] = [.time: 64, .actor: 80, .change: 460, .action: 170]
        for column in Column.allCases {
            let tableColumn = NSTableColumn(identifier: NSUserInterfaceItemIdentifier(column.rawValue))
            tableColumn.title = column.title
            tableColumn.width = widths[column] ?? 80
            tableColumn.minWidth = column == .change ? 160 : 48
            tableColumn.resizingMask = column == .change ? [.autoresizingMask, .userResizingMask] : .userResizingMask
            tableView.addTableColumn(tableColumn)
        }
    }

    private func applyTheme(_ palette: SemanticPalette) {
        self.palette = palette
        view.layer?.backgroundColor = palette.windowBackgroundColor.cgColor
        scrollView.backgroundColor = palette.windowBackgroundColor
        tableView.backgroundColor = palette.windowBackgroundColor
        showLabel.textColor = palette.nsColor(.primaryText)
        placeholderLabel.textColor = palette.nsColor(.secondaryText)
        tableView.reloadData()
    }
}

// MARK: - Table

extension AgentActivityViewController: NSTableViewDataSource, NSTableViewDelegate {

    public func numberOfRows(in tableView: NSTableView) -> Int { rows.count }

    public func tableView(_ tableView: NSTableView, shouldSelectRow row: Int) -> Bool { false }

    public func tableView(_ tableView: NSTableView, viewFor tableColumn: NSTableColumn?, row index: Int) -> NSView? {
        guard let identifier = tableColumn?.identifier.rawValue, let column = Column(rawValue: identifier),
              rows.indices.contains(index) else { return nil }
        let row = rows[index]
        switch column {
        case .time: return timeCell(row)
        case .actor: return wrap(label(row.byText, color: palette.nsColor(.primaryText)))
        case .change: return changeCell(row)
        case .action: return actionCell(row, index: index)
        }
    }

    private func timeCell(_ row: AgentActivityRowModel) -> NSView {
        let field = label(row.timeText(now: Date(), calendar: .current), color: palette.nsColor(.secondaryText))
        field.toolTip = row.fullTimeText(calendar: .current)
        return wrap(field)
    }

    private func changeCell(_ row: AgentActivityRowModel) -> NSView {
        let base = NSFont.systemFont(ofSize: NSFont.systemFontSize)
        let small = NSFont.systemFont(ofSize: NSFont.smallSystemFontSize)
        let primary = palette.nsColor(.primaryText)
        let secondary = palette.nsColor(.secondaryText)
        let text = NSMutableAttributedString(string: row.toolText, attributes: [
            .font: NSFont.systemFont(ofSize: base.pointSize, weight: .semibold), .foregroundColor: primary
        ])
        text.append(NSAttributedString(string: " " + row.summaryText, attributes: [
            .font: base, .foregroundColor: primary
        ]))
        let parts = row.secondaryParts
        if !parts.isEmpty {
            text.append(NSAttributedString(string: "\n", attributes: [.font: small]))
            for (offset, part) in parts.enumerated() {
                if offset > 0 {
                    text.append(NSAttributedString(string: AgentActivityText.separator, attributes: [
                        .font: small, .foregroundColor: secondary
                    ]))
                }
                let isRefusal = offset == 0 && row.isApprovalRefused
                text.append(NSAttributedString(string: part, attributes: [
                    .font: small, .foregroundColor: isRefusal ? palette.nsColor(.danger) : secondary
                ]))
            }
        }
        let field = NSTextField(wrappingLabelWithString: "")
        field.attributedStringValue = text
        field.isSelectable = true
        field.maximumNumberOfLines = 3
        field.lineBreakMode = .byTruncatingTail
        field.toolTip = [row.toolText + " " + row.summaryText, row.secondaryLine].compactMap { $0 }
            .joined(separator: "\n")
        return wrap(field, fill: true)
    }

    private func actionCell(_ row: AgentActivityRowModel, index: Int) -> NSView {
        if let refusal = refusals[row.id] {
            let field = label(refusal, color: palette.nsColor(.danger))
            field.setAccessibilityValue(refusal)
            return wrap(field)
        }
        switch row.trailing(calendar: .current) {
        case .undo:
            let button = NSButton(title: AgentActivityText.undo, target: self, action: #selector(undoClicked(_:)))
            button.bezelStyle = .push
            button.controlSize = .small
            button.cell?.representedObject = row.id
            button.isEnabled = !undoing.contains(row.id)
            button.setAccessibilityLabel(row.undoAccessibilityLabel)
            button.accessibilityID("agent-activity.undo")
            return wrap(button)
        case .undone(let tooltip):
            let field = label(AgentActivityText.undone, color: palette.nsColor(.secondaryText))
            field.toolTip = tooltip
            field.setAccessibilityValue(AgentActivityText.undone)
            return wrap(field)
        case .none:
            return wrap(label(AgentActivityText.dash, color: palette.nsColor(.secondaryText)))
        }
    }

    private func label(_ text: String, color: NSColor) -> NSTextField {
        let field = NSTextField(labelWithString: text)
        field.textColor = color
        field.isSelectable = true
        field.lineBreakMode = .byTruncatingTail
        return field
    }

    /// A cell holding one view, inset so a row fits two lines of text.
    private func wrap(_ content: NSView, fill: Bool = false) -> NSTableCellView {
        let cell = NSTableCellView()
        content.translatesAutoresizingMaskIntoConstraints = false
        content.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        cell.addSubview(content)
        if let field = content as? NSTextField { cell.textField = field }
        NSLayoutConstraint.activate([
            content.topAnchor.constraint(equalTo: cell.topAnchor, constant: 4),
            content.leadingAnchor.constraint(equalTo: cell.leadingAnchor, constant: 2),
            fill
                ? content.trailingAnchor.constraint(equalTo: cell.trailingAnchor, constant: -2)
                : content.trailingAnchor.constraint(lessThanOrEqualTo: cell.trailingAnchor, constant: -2),
            content.bottomAnchor.constraint(lessThanOrEqualTo: cell.bottomAnchor, constant: -4)
        ])
        return cell
    }
}
