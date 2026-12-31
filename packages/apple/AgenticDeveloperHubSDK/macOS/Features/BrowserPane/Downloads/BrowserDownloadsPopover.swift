import AppKit
import os
import UniformTypeIdentifiers
import AgenticDeveloperHubSDKDatabase

/// The popover the Downloads button opens (contract `adbrowser-downloads`,
/// criterion 3.2): one row per running download, each with its file name, a
/// progress bar and a cancel × at the right end, and `Show All Downloads`,
/// which opens the host's Downloads window.
///
/// Below the running rows, each download that finished in the last 24 hours
/// (``recentWindow``) and whose file is still there keeps a row, newest
/// first, with an Open button where a running row has its cancel ×; a click
/// anywhere else on that row shows the file in the Finder. They come from
/// the pane's download history, so a popover given none lists running
/// downloads only.
///
/// The rows follow the download manager and the history while the popover
/// shows: a download that starts gets a row, one that finishes turns into a
/// finished row in place, and one that fails or is canceled leaves.
@MainActor
public final class BrowserDownloadsPopover: NSViewController, NSPopoverDelegate {

    /// What `Show All Downloads` does: the host opens its Downloads window
    /// (ADWeb sets it). While no host has set it the button is disabled.
    public static var showAllDownloads: (@MainActor () -> Void)?

    static let identifier = "browser-downloads.popover"
    static let title = "Downloads"
    static let showAllTitle = "Show All Downloads"
    static let width: CGFloat = 380
    /// How long a finished download stays in the popover after it ended.
    static let recentWindow: TimeInterval = 24 * 60 * 60
    /// How many history entries are read to find the recent finished ones.
    static let recentScanLimit = 100
    private static let logger = Logger(subsystem: "AgenticDeveloperHubSDK", category: "BrowserDownloads")

    let popover = NSPopover()
    private let manager: BrowserDownloadManager
    private let history: (any BrowserDownloadsStoring)?
    private let now: () -> Date
    private let fileExists: (String) -> Bool
    private var observation: BrowserDownloadManager.Observation?
    /// Follows the history's changes while the popover shows.
    private var historyTask: Task<Void, Never>?
    /// The finished downloads of the last ``recentWindow``, newest first, as
    /// last read from the history.
    private(set) var recentFinished: [BrowserDownloadEntry] = []
    /// What a click on a finished row does: shows the file in the Finder.
    var revealFile: (URL) -> Void = { NSWorkspace.shared.activateFileViewerSelecting([$0]) }
    /// What a finished row's Open button does: opens the file in its app.
    var openFile: (URL) -> Void = { NSWorkspace.shared.open($0) }
    /// Makes a click on `anchor` close the popover rather than reopen it.
    private let toggle = BrowserPopoverAnchorToggle()
    /// The button the popover opened from.
    weak var anchor: NSView?

    let rowsStack = NSStackView()
    let showAllButton = NSButton(title: BrowserDownloadsPopover.showAllTitle, target: nil, action: nil)
    /// The rows showing, in the manager's order (oldest first).
    private(set) var rows: [BrowserDownloadsPopoverRow] = []

    init(
        manager: BrowserDownloadManager,
        history: (any BrowserDownloadsStoring)? = nil,
        now: @escaping () -> Date = Date.init,
        fileExists: @escaping (String) -> Bool = { FileManager.default.fileExists(atPath: $0) }
    ) {
        self.manager = manager
        self.history = history
        self.now = now
        self.fileExists = fileExists
        super.init(nibName: nil, bundle: nil)
        popover.behavior = .transient
        popover.contentViewController = self
        popover.delegate = self
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    /// Opens the popover under `button`, listing what runs now.
    func show(relativeTo button: NSView) {
        _ = view
        anchor = button
        toggle.reset()
        startObserving()
        popover.show(relativeTo: button.bounds, of: button, preferredEdge: .maxY)
        Self.logger.info("downloads popover opened: \(self.rows.count) running")
    }

    /// A click on the button the popover opened from: whether it closed the
    /// popover (``BrowserPopoverAnchorToggle``), so the caller does not open
    /// it again.
    func closesOnAnchorClick(_ event: NSEvent?) -> Bool {
        toggle.closesOnAnchorClick(event, popover: popover)
    }

    public func popoverWillClose(_ notification: Notification) {
        toggle.noteClosing(by: NSApp.currentEvent, anchor: anchor)
    }

    public func popoverDidClose(_ notification: Notification) {
        Self.logger.info("downloads popover closed")
        observation = nil
        historyTask?.cancel()
        historyTask = nil
    }

    /// Follows the manager and the history from now until the popover
    /// closes.
    func startObserving() {
        observation = manager.addObserver { [weak self] _ in self?.reload() }
        reload()
        historyTask?.cancel()
        historyTask = nil
        guard let history else { return }
        historyTask = Task { [weak self] in
            await self?.refreshRecent()
            for await _ in history.changes {
                guard !Task.isCancelled else { return }
                await self?.refreshRecent()
            }
        }
    }

    /// Reads the history again for the finished downloads of the last
    /// ``recentWindow``, then brings the rows in line.
    func refreshRecent() async {
        guard let history else { return }
        let entries: [BrowserDownloadEntry]
        do {
            entries = try await history.recent(limit: Self.recentScanLimit)
        } catch {
            let reason = error.localizedDescription
            Self.logger.error("downloads popover could not read the history: \(reason, privacy: .public)")
            return
        }
        recentFinished = Self.recentFinished(in: entries, now: now(), fileExists: fileExists)
        reload()
    }

    /// The entries that finished within ``recentWindow`` of `now` and whose
    /// file is still at its destination, newest first.
    static func recentFinished(
        in entries: [BrowserDownloadEntry],
        now: Date,
        fileExists: (String) -> Bool
    ) -> [BrowserDownloadEntry] {
        let cutoff = now.addingTimeInterval(-recentWindow)
        return entries
            .filter { entry in
                guard entry.state == .finished, let ended = entry.endedAt, ended >= cutoff,
                      let path = entry.destinationPath else { return false }
                return fileExists(path)
            }
            .sorted { ($0.endedAt ?? .distantPast) > ($1.endedAt ?? .distantPast) }
    }

    // MARK: - View

    public override func loadView() {
        let heading = NSTextField(labelWithString: Self.title)
        heading.font = .systemFont(ofSize: NSFont.smallSystemFontSize, weight: .semibold)
        heading.textColor = .secondaryLabelColor

        rowsStack.orientation = .vertical
        rowsStack.alignment = .leading
        rowsStack.spacing = 0
        rowsStack.setAccessibilityIdentifier("browser-downloads.rows")

        let separator = NSBox()
        separator.boxType = .separator

        showAllButton.bezelStyle = .push
        showAllButton.controlSize = .small
        showAllButton.target = self
        showAllButton.action = #selector(showAllDownloads(_:))
        showAllButton.setAccessibilityIdentifier("browser-downloads.show-all")
        showAllButton.setAccessibilityLabel(Self.showAllTitle)
        showAllButton.isEnabled = Self.showAllDownloads != nil
        let footerSpacer = NSView()
        footerSpacer.setContentHuggingPriority(.init(1), for: .horizontal)
        let footer = NSStackView(views: [footerSpacer, showAllButton])
        footer.orientation = .horizontal

        let stack = NSStackView(views: [heading, rowsStack, separator, footer])
        stack.orientation = .vertical
        stack.alignment = .leading
        stack.spacing = 8
        stack.edgeInsets = NSEdgeInsets(top: 10, left: 14, bottom: 10, right: 14)
        stack.translatesAutoresizingMaskIntoConstraints = false

        let root = NSView()
        root.setAccessibilityElement(true)
        root.setAccessibilityRole(.group)
        root.setAccessibilityLabel(Self.title)
        root.setAccessibilityIdentifier(Self.identifier)
        root.addSubview(stack)
        NSLayoutConstraint.activate([
            stack.leadingAnchor.constraint(equalTo: root.leadingAnchor),
            stack.trailingAnchor.constraint(equalTo: root.trailingAnchor),
            stack.topAnchor.constraint(equalTo: root.topAnchor),
            stack.bottomAnchor.constraint(equalTo: root.bottomAnchor),
            root.widthAnchor.constraint(equalToConstant: Self.width),
            rowsStack.widthAnchor.constraint(equalTo: stack.widthAnchor, constant: -28),
            separator.widthAnchor.constraint(equalTo: stack.widthAnchor, constant: -28),
            footer.widthAnchor.constraint(equalTo: stack.widthAnchor, constant: -28)
        ])
        view = root
    }

    // MARK: - Rows

    /// Brings the rows in line with the running downloads, in the
    /// manager's order, then the recent finished ones, newest first: a row
    /// per download, kept across updates so its progress bar moves (and a
    /// finished download's row turns finished in place) rather than being
    /// rebuilt.
    func reload() {
        _ = view
        let running = manager.running
        let runningIDs = Set(running.map(\.id))
        let finished = recentFinished.filter { !runningIDs.contains($0.id) }
        let byID = Dictionary(uniqueKeysWithValues: rows.map { ($0.id, $0) })
        let before = rows.count
        rows = (running + finished).map { entry in
            let row = byID[entry.id] ?? makeRow(for: entry)
            row.show(entry)
            return row
        }
        rowsStack.setViews(rows, in: .top)
        for row in rows where row.fillsStack == nil {
            let fill = row.widthAnchor.constraint(equalTo: rowsStack.widthAnchor)
            fill.isActive = true
            row.fillsStack = fill
        }
        rowsStack.isHidden = rows.isEmpty
        if rows.count != before { Self.logger.info("downloads popover rows: \(self.rows.count)") }
        showAllButton.isEnabled = Self.showAllDownloads != nil
        view.layoutSubtreeIfNeeded()
        popover.contentSize = view.fittingSize
    }

    private func makeRow(for entry: BrowserDownloadEntry) -> BrowserDownloadsPopoverRow {
        let row = BrowserDownloadsPopoverRow(id: entry.id)
        row.cancelButton.target = self
        row.cancelButton.action = #selector(cancelDownload(_:))
        row.openButton.target = self
        row.openButton.action = #selector(openDownload(_:))
        row.onReveal = { [weak self] path in self?.reveal(path) }
        return row
    }

    // MARK: - Actions

    @objc func cancelDownload(_ sender: NSButton) {
        guard let row = rows.first(where: { $0.cancelButton === sender }) else { return }
        Self.logger.info("downloads popover canceled a download")
        manager.cancel(id: row.id)
    }

    @objc func openDownload(_ sender: NSButton) {
        guard let row = rows.first(where: { $0.openButton === sender }), let path = row.finishedPath else { return }
        Self.logger.info("downloads popover opened a finished download")
        popover.performClose(nil)
        openFile(URL(fileURLWithPath: path))
    }

    /// Shows a finished download's file in the Finder.
    func reveal(_ path: String) {
        Self.logger.info("downloads popover showed a finished download in the Finder")
        popover.performClose(nil)
        revealFile(URL(fileURLWithPath: path))
    }

    @objc func showAllDownloads(_ sender: Any?) {
        guard let show = Self.showAllDownloads else { return }
        popover.performClose(nil)
        show()
    }
}

/// One download in the popover. Running: file icon, name, progress bar,
/// bytes so far, and the cancel × at the row's right end. Finished: the
/// icon, the name, its size and source, and an Open button where the × was;
/// a click anywhere else on it shows the file in the Finder (``onReveal``).
@MainActor
final class BrowserDownloadsPopoverRow: NSView {

    let id: UUID
    let iconView = NSImageView()
    let nameLabel = NSTextField(labelWithString: "")
    let progressBar = NSProgressIndicator()
    let detailLabel = NSTextField(labelWithString: "")
    let cancelButton = NSButton()
    let openButton = NSButton(title: "Open", target: nil, action: nil)
    /// The finished download's file, while the row shows a finished one.
    private(set) var finishedPath: String?
    /// What a click on a finished row does, given its file's path.
    var onReveal: ((String) -> Void)?
    /// Its width tied to the rows stack's, made once it is in the stack.
    var fillsStack: NSLayoutConstraint?

    init(id: UUID) {
        self.id = id
        super.init(frame: .zero)
        translatesAutoresizingMaskIntoConstraints = false
        setAccessibilityElement(true)
        setAccessibilityRole(.group)
        setAccessibilityIdentifier("browser-downloads.row")

        iconView.translatesAutoresizingMaskIntoConstraints = false
        iconView.imageScaling = .scaleProportionallyUpOrDown

        nameLabel.font = .systemFont(ofSize: 12.5)
        nameLabel.lineBreakMode = .byTruncatingTail
        nameLabel.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        nameLabel.setAccessibilityIdentifier("browser-downloads.name")

        progressBar.style = .bar
        progressBar.controlSize = .small
        progressBar.minValue = 0
        progressBar.maxValue = 1
        progressBar.isIndeterminate = false
        progressBar.translatesAutoresizingMaskIntoConstraints = false
        progressBar.setAccessibilityIdentifier("browser-downloads.progress")

        detailLabel.font = .systemFont(ofSize: NSFont.smallSystemFontSize)
        detailLabel.textColor = .secondaryLabelColor
        detailLabel.lineBreakMode = .byTruncatingTail
        detailLabel.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        detailLabel.setAccessibilityIdentifier("browser-downloads.detail")

        cancelButton.image = NSImage(systemSymbolName: "xmark.circle.fill", accessibilityDescription: "Cancel")
        cancelButton.imagePosition = .imageOnly
        cancelButton.isBordered = false
        cancelButton.bezelStyle = .regularSquare
        cancelButton.contentTintColor = .secondaryLabelColor
        cancelButton.symbolConfiguration = NSImage.SymbolConfiguration(pointSize: 13, weight: .regular)
        cancelButton.translatesAutoresizingMaskIntoConstraints = false
        cancelButton.setContentHuggingPriority(.required, for: .horizontal)
        cancelButton.setAccessibilityIdentifier("browser-downloads.cancel")

        openButton.bezelStyle = .push
        openButton.controlSize = .small
        openButton.translatesAutoresizingMaskIntoConstraints = false
        openButton.setContentHuggingPriority(.required, for: .horizontal)
        openButton.setContentCompressionResistancePriority(.required, for: .horizontal)
        openButton.setAccessibilityIdentifier("browser-downloads.open")
        openButton.isHidden = true

        let texts = NSStackView(views: [nameLabel, progressBar, detailLabel])
        texts.orientation = .vertical
        texts.alignment = .leading
        texts.spacing = 3
        texts.translatesAutoresizingMaskIntoConstraints = false

        addSubview(iconView)
        addSubview(texts)
        let trailing = NSStackView(views: [cancelButton, openButton])
        trailing.orientation = .horizontal
        trailing.spacing = 0
        trailing.translatesAutoresizingMaskIntoConstraints = false
        // The stack's own hugging: a stack view does not read its content hugging
        // priority, and a stretched one leaves its button short of the row's end.
        trailing.setHuggingPriority(.required, for: .horizontal)
        trailing.detachesHiddenViews = true
        addSubview(trailing)
        NSLayoutConstraint.activate([
            iconView.leadingAnchor.constraint(equalTo: leadingAnchor),
            iconView.centerYAnchor.constraint(equalTo: centerYAnchor),
            iconView.widthAnchor.constraint(equalToConstant: 24),
            iconView.heightAnchor.constraint(equalToConstant: 24),
            texts.leadingAnchor.constraint(equalTo: iconView.trailingAnchor, constant: 10),
            texts.topAnchor.constraint(equalTo: topAnchor, constant: 7),
            texts.bottomAnchor.constraint(equalTo: bottomAnchor, constant: -7),
            trailing.leadingAnchor.constraint(equalTo: texts.trailingAnchor, constant: 10),
            trailing.trailingAnchor.constraint(equalTo: trailingAnchor),
            trailing.centerYAnchor.constraint(equalTo: centerYAnchor),
            progressBar.widthAnchor.constraint(equalTo: texts.widthAnchor),
            nameLabel.widthAnchor.constraint(lessThanOrEqualTo: texts.widthAnchor),
            detailLabel.widthAnchor.constraint(lessThanOrEqualTo: texts.widthAnchor)
        ])
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    /// Shows `entry` as it stands now: a running download, or a finished
    /// one.
    func show(_ entry: BrowserDownloadEntry) {
        if nameLabel.stringValue != entry.fileName || iconView.image == nil {
            iconView.image = Self.icon(forFileNamed: entry.fileName)
        }
        nameLabel.stringValue = entry.fileName
        setAccessibilityLabel(entry.fileName)
        if entry.state == .finished, let path = entry.destinationPath {
            showFinished(entry, path: path)
            return
        }
        finishedPath = nil
        toolTip = nil
        setAccessibilityHelp(nil)
        openButton.isHidden = true
        cancelButton.isHidden = false
        progressBar.isHidden = false
        cancelButton.toolTip = "Cancel Download"
        cancelButton.setAccessibilityLabel("Cancel download of \(entry.fileName)")
        if let fraction = entry.fractionCompleted {
            if progressBar.isIndeterminate {
                progressBar.stopAnimation(nil)
                progressBar.isIndeterminate = false
            }
            progressBar.doubleValue = fraction
        } else if !progressBar.isIndeterminate {
            progressBar.isIndeterminate = true
            progressBar.startAnimation(nil)
        }
        detailLabel.stringValue = Self.detail(for: entry)
    }

    private func showFinished(_ entry: BrowserDownloadEntry, path: String) {
        finishedPath = path
        if progressBar.isIndeterminate { progressBar.stopAnimation(nil) }
        progressBar.isHidden = true
        cancelButton.isHidden = true
        openButton.isHidden = false
        openButton.toolTip = "Open \(entry.fileName)"
        openButton.setAccessibilityLabel("Open \(entry.fileName)")
        toolTip = "Show in Finder"
        setAccessibilityHelp("Shows the file in the Finder")
        detailLabel.stringValue = Self.finishedDetail(for: entry)
    }

    /// "94.1 MB · from mullvad.net", for a finished download.
    static func finishedDetail(for entry: BrowserDownloadEntry) -> String {
        var parts = [ByteCountFormatter.string(fromByteCount: entry.receivedBytes, countStyle: .file)]
        if let host = entry.sourceURL?.host, !host.isEmpty { parts.append("from \(host)") }
        return parts.joined(separator: " · ")
    }

    /// A click on a finished row, outside its Open button, shows the file in
    /// the Finder. The buttons take their own clicks, so this sees only the
    /// rest of the row.
    override func mouseDown(with event: NSEvent) {
        guard let path = finishedPath else { return super.mouseDown(with: event) }
        onReveal?(path)
    }

    override func accessibilityPerformPress() -> Bool {
        guard let path = finishedPath else { return false }
        onReveal?(path)
        return true
    }

    /// "58.4 MB of 94.1 MB · from mullvad.net", or with no announced size
    /// "12.7 MB · size unknown · from github.com".
    static func detail(for entry: BrowserDownloadEntry) -> String {
        let received = ByteCountFormatter.string(fromByteCount: entry.receivedBytes, countStyle: .file)
        var parts: [String] = []
        if let expected = entry.expectedBytes, expected > 0 {
            parts.append("\(received) of \(ByteCountFormatter.string(fromByteCount: expected, countStyle: .file))")
        } else {
            parts.append(received)
            parts.append("size unknown")
        }
        if let host = entry.sourceURL?.host, !host.isEmpty { parts.append("from \(host)") }
        return parts.joined(separator: " · ")
    }

    static func icon(forFileNamed name: String) -> NSImage {
        let ext = (name as NSString).pathExtension
        let type = ext.isEmpty ? nil : UTType(filenameExtension: ext)
        return NSWorkspace.shared.icon(for: type ?? .data)
    }
}
