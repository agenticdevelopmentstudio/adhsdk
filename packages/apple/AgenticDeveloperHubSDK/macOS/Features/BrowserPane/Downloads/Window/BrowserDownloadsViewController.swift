//
//  BrowserDownloadsViewController.swift
//  AgenticDeveloperHubSDK
//

import AppKit
import UniformTypeIdentifiers
import AgenticDeveloperHubSDKCore
import AgenticDeveloperHubSDKCoreUI
import AgenticDeveloperHubSDKCoreMacOS
import AgenticDeveloperHubSDKDatabase

/// What a Downloads window's cards do, injected so a test sees each one
/// without opening Finder or touching the person's pasteboard
/// (`dependency-injection`).
@MainActor
public struct BrowserDownloadsActions {
    /// Opens a downloaded file with its default app.
    public var openFile: (URL) -> Void
    /// Reveals a downloaded file in Finder.
    public var showInFolder: (URL) -> Void
    /// Puts a download's address on the pasteboard.
    public var copyLink: (URL) -> Void
    /// Downloads an address again, as a new entry.
    public var retry: (URL) -> Void
    /// Cancels a running download.
    public var cancel: (UUID) -> Void

    public init(
        openFile: @escaping (URL) -> Void,
        showInFolder: @escaping (URL) -> Void,
        copyLink: @escaping (URL) -> Void,
        retry: @escaping (URL) -> Void,
        cancel: @escaping (UUID) -> Void
    ) {
        self.openFile = openFile
        self.showInFolder = showInFolder
        self.copyLink = copyLink
        self.retry = retry
        self.cancel = cancel
    }

    /// The app's own: the workspace, the general pasteboard, `retrier` and
    /// `manager`.
    public static func standard(
        retrier: BrowserDownloadRetrier, manager: BrowserDownloadManager = .shared,
        pasteboard: NSPasteboard = .general
    ) -> BrowserDownloadsActions {
        BrowserDownloadsActions(
            openFile: { NSWorkspace.shared.open($0) },
            showInFolder: { NSWorkspace.shared.activateFileViewerSelecting([$0]) },
            copyLink: { url in
                pasteboard.clearContents()
                pasteboard.setString(url.absoluteString, forType: .string)
            },
            retry: { url in Task { await retrier.retry(url) } },
            cancel: { manager.cancel(id: $0) })
    }
}

/// The Downloads window's content, after Brave's `chrome://downloads`: a
/// header with the `Downloads` title at its left, the `Search download
/// history` field at its centre and `Clear all` at its right, over a list of
/// cards under date headings (`Today`, `Yesterday`, the full date).
///
/// It knows its list model and its actions and nothing of the window that
/// hosts it (`manage-complexity-through-boundaries`).
@MainActor
public final class BrowserDownloadsViewController: NSViewController {

    /// One row of the list: a date heading or a download's card.
    enum Row: Equatable {
        case heading(String)
        case card(BrowserDownloadEntry)
    }

    let model: BrowserDownloadsListModel
    private let actions: BrowserDownloadsActions
    private let fileExists: (String) -> Bool

    private let titleLabel = NSTextField(labelWithString: "Downloads")
    let searchField = ThemedSearchField()
    let clearButton = NSButton(title: "Clear all", target: nil, action: nil)
    let tableView = NSTableView()
    private let scrollView = NSScrollView()
    private let headerRule = ThemedSeparatorView(role: .border)

    private(set) var rows: [Row] = []
    private var themeObserver: ThemePaletteObserver?
    private var palette: SemanticPalette = ThemePaletteObserver.currentPalette

    public init(
        model: BrowserDownloadsListModel,
        actions: BrowserDownloadsActions,
        fileExists: @escaping (String) -> Bool = { FileManager.default.fileExists(atPath: $0) }
    ) {
        self.model = model
        self.actions = actions
        self.fileExists = fileExists
        super.init(nibName: nil, bundle: nil)
    }

    @available(*, unavailable)
    public required init?(coder: NSCoder) { fatalError("init(coder:) is not supported") }

    // MARK: - View

    public override func loadView() {
        let root = NSView()

        titleLabel.translatesAutoresizingMaskIntoConstraints = false
        titleLabel.setAccessibilityRole(.staticText)
        _ = titleLabel.accessibilityID("browser-downloads.title")

        searchField.placeholderString = "Search download history"
        searchField.delegate = self
        searchField.target = self
        searchField.action = #selector(filterChanged(_:))
        searchField.sendsWholeSearchString = false
        searchField.sendsSearchStringImmediately = true
        searchField.translatesAutoresizingMaskIntoConstraints = false
        searchField.setAccessibilityLabel("Search download history")
        _ = searchField.accessibilityID("browser-downloads.filter")

        clearButton.bezelStyle = .accessoryBarAction
        clearButton.toolTip = "Clear all finished, canceled and failed downloads from the list"
        clearButton.setAccessibilityLabel("Clear all")
        clearButton.target = self
        clearButton.action = #selector(clearAll(_:))
        clearButton.translatesAutoresizingMaskIntoConstraints = false
        _ = clearButton.accessibilityID("browser-downloads.clear")

        let column = NSTableColumn(identifier: NSUserInterfaceItemIdentifier("BrowserDownloadsColumn"))
        column.resizingMask = .autoresizingMask
        tableView.addTableColumn(column)
        tableView.headerView = nil
        tableView.style = .plain
        tableView.selectionHighlightStyle = .none
        tableView.focusRingType = .none
        tableView.intercellSpacing = NSSize(width: 0, height: 0)
        tableView.floatsGroupRows = false
        tableView.columnAutoresizingStyle = .uniformColumnAutoresizingStyle
        tableView.dataSource = self
        tableView.delegate = self
        tableView.setAccessibilityLabel("Downloads")
        _ = tableView.accessibilityID("browser-downloads.list")

        scrollView.documentView = tableView
        scrollView.hasVerticalScroller = true
        scrollView.scrollerStyle = .overlay
        scrollView.autohidesScrollers = true
        scrollView.drawsBackground = true
        scrollView.translatesAutoresizingMaskIntoConstraints = false

        for view in [titleLabel, searchField, clearButton, headerRule, scrollView] { root.addSubview(view) }
        let searchWidth = searchField.widthAnchor.constraint(equalToConstant: 420)
        searchWidth.priority = .defaultHigh
        NSLayoutConstraint.activate([
            searchField.topAnchor.constraint(equalTo: root.safeAreaLayoutGuide.topAnchor, constant: 12),
            searchField.centerXAnchor.constraint(equalTo: root.centerXAnchor),
            searchWidth,
            searchField.leadingAnchor.constraint(greaterThanOrEqualTo: titleLabel.trailingAnchor, constant: 12),
            searchField.trailingAnchor.constraint(lessThanOrEqualTo: clearButton.leadingAnchor, constant: -12),

            titleLabel.leadingAnchor.constraint(equalTo: root.leadingAnchor, constant: 18),
            titleLabel.centerYAnchor.constraint(equalTo: searchField.centerYAnchor),

            clearButton.trailingAnchor.constraint(equalTo: root.trailingAnchor, constant: -18),
            clearButton.centerYAnchor.constraint(equalTo: searchField.centerYAnchor),

            headerRule.topAnchor.constraint(equalTo: searchField.bottomAnchor, constant: 12),
            headerRule.leadingAnchor.constraint(equalTo: root.leadingAnchor),
            headerRule.trailingAnchor.constraint(equalTo: root.trailingAnchor),

            scrollView.topAnchor.constraint(equalTo: headerRule.bottomAnchor),
            scrollView.leadingAnchor.constraint(equalTo: root.leadingAnchor),
            scrollView.trailingAnchor.constraint(equalTo: root.trailingAnchor),
            scrollView.bottomAnchor.constraint(equalTo: root.bottomAnchor)
        ])
        titleLabel.setContentCompressionResistancePriority(.required, for: .horizontal)
        clearButton.setContentCompressionResistancePriority(.required, for: .horizontal)
        searchField.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        view = root

        themeObserver = ThemePaletteObserver(host: view) { [weak self] palette in
            self?.applyTheme(palette)
        }
    }

    public override func viewDidLoad() {
        super.viewDidLoad()
        model.onChange = { [weak self] in self?.reloadRows() }
        model.onEntryChange = { [weak self] entry in self?.updateCard(entry) }
        searchField.stringValue = model.filter
        Task { await model.reload() }
    }

    /// Each time the window comes back, so the headings follow the clock.
    public override func viewWillAppear() {
        super.viewWillAppear()
        Task { await model.reload() }
    }

    private func applyTheme(_ palette: SemanticPalette) {
        self.palette = palette
        let background = palette.windowBackgroundColor
        view.wantsLayer = true
        view.layer?.backgroundColor = background.cgColor
        scrollView.backgroundColor = background
        tableView.backgroundColor = background
        searchField.applyTheme(palette)
        titleLabel.font = palette.font(.title, weight: .semibold)
        titleLabel.textColor = palette.primaryTextColor
        reloadTable()
    }

    // MARK: - Rows

    /// The model's sections as table rows: each heading, then its cards.
    static func rows(for sections: [BrowserDownloadsSection]) -> [Row] {
        sections.flatMap { section in [Row.heading(section.title)] + section.entries.map(Row.card) }
    }

    private func reloadRows() {
        rows = Self.rows(for: model.sections)
        reloadTable()
    }

    /// Every reload of the table goes through here. A card's more menu still
    /// open across a reload (the list changed under it, Clear all) would stay
    /// drawn with no card behind it, unreachable to accessibility, and its
    /// Retry would act on whatever entry the reused cell shows next; so the
    /// open card menu is closed first. The card reports its menu opening and
    /// closing (its menu's delegate), so the one to close is known without
    /// walking the table's row views, which hold only what is laid out.
    private func reloadTable() {
        if let cell = cellWithOpenMenu {
            cellWithOpenMenu = nil
            cell.closeMenu()
        }
        tableView.reloadData()
    }

    /// The card whose more menu is open, if any.
    private weak var cellWithOpenMenu: BrowserDownloadCardCell?

    fileprivate func cardMenuWillOpen(_ cell: BrowserDownloadCardCell) {
        cellWithOpenMenu = cell
    }

    fileprivate func cardMenuDidClose(_ cell: BrowserDownloadCardCell) {
        if cellWithOpenMenu === cell { cellWithOpenMenu = nil }
    }

    /// A running card's progress changed: only that card is redrawn.
    private func updateCard(_ entry: BrowserDownloadEntry) {
        guard let index = rowIndex(of: entry.id) else { return }
        rows[index] = .card(entry)
        if let cell = tableView.view(atColumn: 0, row: index, makeIfNecessary: false) as? BrowserDownloadCardCell {
            cell.show(BrowserDownloadCardContent(entry: entry, fileExists: fileExists), palette: palette)
        }
    }

    private func rowIndex(of id: UUID) -> Int? {
        rows.firstIndex { row in
            if case .card(let card) = row { return card.id == id }
            return false
        }
    }

    /// The card cell showing `id`, when it is on screen. For tests.
    func cardCell(id: UUID) -> BrowserDownloadCardCell? {
        guard let index = rowIndex(of: id) else { return nil }
        return tableView.view(atColumn: 0, row: index, makeIfNecessary: true) as? BrowserDownloadCardCell
    }

    // MARK: - Actions

    @objc private func filterChanged(_ sender: Any?) {
        model.filter = searchField.stringValue
    }

    /// No confirmation, as in Brave: it drops list entries only, and the
    /// files stay where they are.
    @objc func clearAll(_ sender: Any?) {
        Task { await model.clearAll() }
    }

    fileprivate func perform(_ button: BrowserDownloadCardContent.Button, on content: BrowserDownloadCardContent) {
        switch button {
        case .copyLink:
            if let url = content.sourceURL { actions.copyLink(url) }
        case .showInFolder:
            if let url = content.fileURL { actions.showInFolder(url) }
        case .remove:
            Task { await model.remove(id: content.id) }
        case .cancel:
            actions.cancel(content.id)
        case .more:
            break
        }
    }

    fileprivate func open(_ content: BrowserDownloadCardContent) {
        guard content.nameIsLink, let url = content.fileURL else { return }
        actions.openFile(url)
    }

    fileprivate func retry(_ content: BrowserDownloadCardContent) {
        guard let url = content.sourceURL else { return }
        actions.retry(url)
    }
}

// MARK: - Filter

extension BrowserDownloadsViewController: NSSearchFieldDelegate {
    public func controlTextDidChange(_ notification: Notification) {
        model.filter = searchField.stringValue
    }
}

// MARK: - Table

extension BrowserDownloadsViewController: NSTableViewDataSource, NSTableViewDelegate {

    public func numberOfRows(in tableView: NSTableView) -> Int { rows.count }

    public func tableView(_ tableView: NSTableView, isGroupRow row: Int) -> Bool {
        guard rows.indices.contains(row), case .heading = rows[row] else { return false }
        return true
    }

    public func tableView(_ tableView: NSTableView, heightOfRow row: Int) -> CGFloat {
        guard rows.indices.contains(row) else { return 1 }
        if case .heading = rows[row] { return 36 }
        return 76
    }

    public func tableView(_ tableView: NSTableView, shouldSelectRow row: Int) -> Bool { false }

    public func tableView(_ tableView: NSTableView, viewFor tableColumn: NSTableColumn?, row: Int) -> NSView? {
        guard rows.indices.contains(row) else { return nil }
        switch rows[row] {
        case .heading(let title):
            let cell = (tableView.makeView(withIdentifier: BrowserDownloadsHeadingCell.identifier, owner: nil)
                as? BrowserDownloadsHeadingCell) ?? BrowserDownloadsHeadingCell()
            cell.show(title, palette: palette)
            return cell
        case .card(let entry):
            let cell = (tableView.makeView(withIdentifier: BrowserDownloadCardCell.identifier, owner: nil)
                as? BrowserDownloadCardCell) ?? BrowserDownloadCardCell()
            cell.controller = self
            cell.show(BrowserDownloadCardContent(entry: entry, fileExists: fileExists), palette: palette)
            return cell
        }
    }

    public func tableView(_ tableView: NSTableView, rowViewForRow row: Int) -> NSTableRowView? {
        let rowView = BrowserDownloadsRowView()
        rowView.palette = palette
        return rowView
    }
}

/// A row with the window's background, group row or not: AppKit paints a
/// group row's own material otherwise, which ignores the theme.
@MainActor
private final class BrowserDownloadsRowView: NSTableRowView {
    var palette: SemanticPalette?
    override func drawBackground(in dirtyRect: NSRect) {
        guard let palette else { return super.drawBackground(in: dirtyRect) }
        palette.windowBackgroundColor.setFill()
        dirtyRect.fill()
    }
}

/// A date heading: `Today`, `Yesterday`, or the full date.
@MainActor
final class BrowserDownloadsHeadingCell: NSTableCellView {
    static let identifier = NSUserInterfaceItemIdentifier("BrowserDownloadsHeadingCell")
    let label = NSTextField(labelWithString: "")

    init() {
        super.init(frame: .zero)
        identifier = Self.identifier
        label.translatesAutoresizingMaskIntoConstraints = false
        addSubview(label)
        textField = label
        NSLayoutConstraint.activate([
            label.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 22),
            label.trailingAnchor.constraint(lessThanOrEqualTo: trailingAnchor, constant: -22),
            label.bottomAnchor.constraint(equalTo: bottomAnchor, constant: -6)
        ])
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) is not supported") }

    func show(_ title: String, palette: SemanticPalette) {
        label.stringValue = title
        label.font = palette.font(.heading, weight: .semibold)
        label.textColor = palette.primaryTextColor
        setAccessibilityRole(.staticText)
        setAccessibilityLabel(title)
    }
}

/// One download's card: its icon, its name (a link that opens a finished
/// file, struck through when the file is gone or the download did not
/// finish), `From <origin>`, its status or progress, and its buttons.
@MainActor
final class BrowserDownloadCardCell: NSTableCellView {
    static let identifier = NSUserInterfaceItemIdentifier("BrowserDownloadCardCell")

    weak var controller: BrowserDownloadsViewController?
    private(set) var content: BrowserDownloadCardContent?

    private let card = ThemedBox(fill: .card, stroke: .outline, cornerRadius: 10)
    let iconView = NSImageView()
    let nameLink = NSButton(title: "", target: nil, action: nil)
    let nameLabel = NSTextField(labelWithString: "")
    let fromLabel = NSTextField(labelWithString: "")
    let statusLabel = NSTextField(labelWithString: "")
    let progressBar = NSProgressIndicator()
    private let buttonStack = NSStackView()
    private(set) var buttons: [BrowserDownloadCardContent.Button: NSView] = [:]
    let moreButton = NSPopUpButton(frame: .zero, pullsDown: true)

    init() {
        super.init(frame: .zero)
        identifier = Self.identifier
        card.translatesAutoresizingMaskIntoConstraints = false
        addSubview(card)

        iconView.imageScaling = .scaleProportionallyUpOrDown
        iconView.translatesAutoresizingMaskIntoConstraints = false
        iconView.setAccessibilityElement(false)

        nameLink.isBordered = false
        nameLink.target = self
        nameLink.action = #selector(openFile(_:))
        nameLink.alignment = .left
        nameLink.cell?.lineBreakMode = .byTruncatingTail
        nameLink.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        _ = nameLink.accessibilityID("browser-downloads.open")
        nameLabel.lineBreakMode = .byTruncatingTail
        nameLabel.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        _ = nameLabel.accessibilityID("browser-downloads.name")
        fromLabel.lineBreakMode = .byTruncatingTail
        fromLabel.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        statusLabel.lineBreakMode = .byTruncatingTail
        progressBar.style = .bar
        progressBar.controlSize = .small
        progressBar.minValue = 0
        progressBar.maxValue = 1
        progressBar.setAccessibilityLabel("Download progress")

        let texts = NSStackView(views: [nameLink, nameLabel, fromLabel, progressBar, statusLabel])
        texts.orientation = .vertical
        texts.alignment = .leading
        texts.spacing = 2
        texts.translatesAutoresizingMaskIntoConstraints = false
        texts.setHuggingPriority(.defaultLow, for: .horizontal)

        moreButton.isBordered = false
        moreButton.pullsDown = true
        (moreButton.cell as? NSPopUpButtonCell)?.arrowPosition = .noArrow
        // Image only: a pull-down draws its title item's text beside the
        // image otherwise, which at 28pt squeezes to `⋮...`.
        moreButton.imagePosition = .imageOnly
        // The title item names the button: a pull-down's accessibility title
        // is its title item's, and an untitled item read as `NSMenuItem`.
        // The button is image-only, so the words are never drawn.
        let moreTitle = NSMenuItem(title: BrowserDownloadCardContent.Button.more.label, action: nil, keyEquivalent: "")
        moreTitle.image = Self.verticalEllipsis
        moreTitle.setAccessibilityTitle(BrowserDownloadCardContent.Button.more.label)
        moreButton.menu?.addItem(moreTitle)
        moreButton.setAccessibilityTitle(BrowserDownloadCardContent.Button.more.label)
        let retry = NSMenuItem(title: "Retry", action: #selector(retry(_:)), keyEquivalent: "")
        retry.target = self
        retry.setAccessibilityIdentifier("browser-downloads.retry")
        moreButton.menu?.addItem(retry)
        moreButton.menu?.delegate = self

        buttonStack.orientation = .horizontal
        buttonStack.spacing = 4
        // The stack hugs its buttons, which sit in its trailing gravity area:
        // left at the default low hugging, the stack took whatever width the
        // text column left over and drew its buttons at its leading edge,
        // ~220pt after a short name instead of at the card's right edge.
        buttonStack.setHuggingPriority(.required, for: .horizontal)
        buttonStack.setClippingResistancePriority(.required, for: .horizontal)
        buttonStack.translatesAutoresizingMaskIntoConstraints = false
        for kind in BrowserDownloadCardContent.Button.allCases {
            let control: NSView
            if kind == .more {
                control = moreButton
            } else {
                let button = NSButton(
                    image: Self.symbol(for: kind), target: self, action: #selector(buttonPressed(_:)))
                button.isBordered = false
                button.bezelStyle = .accessoryBarAction
                button.imagePosition = .imageOnly
                button.tag = BrowserDownloadCardContent.Button.allCases.firstIndex(of: kind) ?? 0
                control = button
            }
            control.toolTip = kind.label
            control.setAccessibilityLabel(kind.label)
            _ = control.accessibilityID(kind.accessibilityID)
            control.translatesAutoresizingMaskIntoConstraints = false
            NSLayoutConstraint.activate([
                control.widthAnchor.constraint(equalToConstant: 28),
                control.heightAnchor.constraint(equalToConstant: 24)
            ])
            buttons[kind] = control
            buttonStack.addView(control, in: .trailing)
        }
        buttonStack.setContentHuggingPriority(.required, for: .horizontal)
        buttonStack.setContentCompressionResistancePriority(.required, for: .horizontal)

        card.addSubview(iconView)
        card.addSubview(texts)
        card.addSubview(buttonStack)
        // The bar's width gives way on a card narrower than it, so the labels
        // beside it truncate rather than the bar pushing past the buttons.
        let progressWidth = progressBar.widthAnchor.constraint(equalToConstant: 220)
        progressWidth.priority = .defaultHigh
        progressBar.widthAnchor.constraint(lessThanOrEqualTo: texts.widthAnchor).isActive = true
        NSLayoutConstraint.activate([
            card.topAnchor.constraint(equalTo: topAnchor, constant: 4),
            card.bottomAnchor.constraint(equalTo: bottomAnchor, constant: -4),
            card.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 16),
            card.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -16),

            iconView.leadingAnchor.constraint(equalTo: card.leadingAnchor, constant: 14),
            iconView.centerYAnchor.constraint(equalTo: card.centerYAnchor),
            iconView.widthAnchor.constraint(equalToConstant: 32),
            iconView.heightAnchor.constraint(equalToConstant: 32),

            // The text column is pinned to the buttons, not merely kept
            // short of them: its width is then the space between the icon
            // and the buttons on every card. Bounded only by `<=`, its width
            // came from the 220pt progress bar alone, so on a card with no
            // bar (finished, canceled, failed) the stack shrank to nothing
            // and its low-resistance labels with it.
            texts.leadingAnchor.constraint(equalTo: iconView.trailingAnchor, constant: 12),
            texts.centerYAnchor.constraint(equalTo: card.centerYAnchor),
            texts.trailingAnchor.constraint(equalTo: buttonStack.leadingAnchor, constant: -12),
            progressWidth,

            buttonStack.trailingAnchor.constraint(equalTo: card.trailingAnchor, constant: -10),
            buttonStack.centerYAnchor.constraint(equalTo: card.centerYAnchor)
        ])
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) is not supported") }

    func show(_ content: BrowserDownloadCardContent, palette: SemanticPalette) {
        self.content = content
        let nameFont = palette.font(.body, weight: .medium)

        nameLink.isHidden = !content.nameIsLink
        nameLabel.isHidden = content.nameIsLink
        if content.nameIsLink {
            nameLink.attributedTitle = NSAttributedString(string: content.fileName, attributes: [
                .font: nameFont,
                .foregroundColor: palette.accentColor,
                .underlineStyle: NSUnderlineStyle.single.rawValue,
                .paragraphStyle: Self.truncating
            ])
            nameLink.setAccessibilityLabel(content.fileName)
            nameLink.toolTip = "Open \(content.fileName)"
        } else {
            var attributes: [NSAttributedString.Key: Any] = [
                .font: nameFont, .foregroundColor: palette.primaryTextColor, .paragraphStyle: Self.truncating
            ]
            if content.nameIsStruckThrough {
                attributes[.strikethroughStyle] = NSUnderlineStyle.single.rawValue
                attributes[.foregroundColor] = palette.secondaryTextColor
            }
            nameLabel.attributedStringValue = NSAttributedString(string: content.fileName, attributes: attributes)
            nameLabel.setAccessibilityLabel(content.fileName)
        }

        fromLabel.isHidden = content.fromLine == nil
        fromLabel.stringValue = content.fromLine ?? ""
        fromLabel.font = palette.font(.caption)
        fromLabel.textColor = palette.secondaryTextColor

        statusLabel.isHidden = content.status == nil
        statusLabel.stringValue = content.status ?? ""
        statusLabel.font = palette.font(.caption)
        statusLabel.textColor = palette.secondaryTextColor

        switch content.progress {
        case .some(.some(let fraction)):
            progressBar.isHidden = false
            progressBar.isIndeterminate = false
            progressBar.doubleValue = fraction
        case .some(.none):
            progressBar.isHidden = false
            progressBar.isIndeterminate = true
            progressBar.startAnimation(nil)
        case .none:
            progressBar.stopAnimation(nil)
            progressBar.isHidden = true
        }

        switch content.icon {
        case .warning:
            let image = NSImage(systemSymbolName: "exclamationmark.circle.fill", accessibilityDescription: nil)
            iconView.image = image?.withSymbolConfiguration(.init(pointSize: 26, weight: .regular))
            iconView.contentTintColor = palette.warningColor
        case .file(let path, let fileName):
            iconView.contentTintColor = nil
            iconView.image = Self.fileIcon(path: path, fileName: fileName)
        }

        for (kind, control) in buttons {
            control.isHidden = !content.buttons.contains(kind)
            (control as? NSControl)?.isEnabled = kind != .copyLink || content.sourceURL != nil
            (control as? NSButton)?.contentTintColor = palette.secondaryTextColor
        }
        moreButton.menu?.item(withTitle: "Retry")?.isEnabled = content.sourceURL != nil

        setAccessibilityElement(true)
        setAccessibilityRole(.group)
        setAccessibilityLabel([content.fileName, content.status].compactMap { $0 }.joined(separator: ", "))
    }

    private static let truncating: NSParagraphStyle = {
        let style = NSMutableParagraphStyle()
        style.lineBreakMode = .byTruncatingTail
        return style
    }()

    /// The file's own icon when it is on disk, else its type's.
    static func fileIcon(path: String?, fileName: String) -> NSImage {
        if let path, FileManager.default.fileExists(atPath: path) {
            return NSWorkspace.shared.icon(forFile: path)
        }
        let ext = (fileName as NSString).pathExtension
        let type = ext.isEmpty ? nil : UTType(filenameExtension: ext)
        return NSWorkspace.shared.icon(for: type ?? .data)
    }

    private static func symbol(for kind: BrowserDownloadCardContent.Button) -> NSImage {
        let name = switch kind {
        case .copyLink: "link"
        case .showInFolder: "folder"
        case .more: "ellipsis"
        case .cancel: "xmark.circle"
        case .remove: "xmark"
        }
        return NSImage(systemSymbolName: name, accessibilityDescription: kind.label) ?? NSImage()
    }

    /// `⋮`: SF Symbols has only the horizontal ellipsis, so it is drawn
    /// turned a quarter.
    static let verticalEllipsis: NSImage = {
        guard let base = NSImage(systemSymbolName: "ellipsis", accessibilityDescription: "More Actions") else {
            return NSImage()
        }
        let size = NSSize(width: base.size.height, height: base.size.width)
        let image = NSImage(size: size, flipped: false) { rect in
            let transform = NSAffineTransform()
            transform.translateX(by: rect.width / 2, yBy: rect.height / 2)
            transform.rotate(byDegrees: 90)
            transform.translateX(by: -base.size.width / 2, yBy: -base.size.height / 2)
            transform.concat()
            base.draw(in: NSRect(origin: .zero, size: base.size))
            return true
        }
        image.isTemplate = true
        image.accessibilityDescription = "More Actions"
        return image
    }()

    // MARK: - Actions

    @objc private func openFile(_ sender: Any?) {
        guard let content else { return }
        controller?.open(content)
    }

    @objc private func buttonPressed(_ sender: NSButton) {
        guard let content, BrowserDownloadCardContent.Button.allCases.indices.contains(sender.tag) else { return }
        controller?.perform(BrowserDownloadCardContent.Button.allCases[sender.tag], on: content)
    }

    @objc func retry(_ sender: Any?) {
        guard let content else { return }
        controller?.retry(content)
    }

    /// How many times ``closeMenu()`` ran. For tests: a menu cannot be
    /// tracked in one, since tracking it is modal, so a test opens it by
    /// calling ``menuWillOpen(_:)`` as AppKit does.
    private(set) var menuCloses = 0

    /// Closes the more menu if it is open; nothing when it is not.
    func closeMenu() {
        menuCloses += 1
        moreButton.menu?.cancelTrackingWithoutAnimation()
    }
}

extension BrowserDownloadCardCell: NSMenuDelegate {
    func menuWillOpen(_ menu: NSMenu) {
        controller?.cardMenuWillOpen(self)
    }

    func menuDidClose(_ menu: NSMenu) {
        controller?.cardMenuDidClose(self)
    }
}
