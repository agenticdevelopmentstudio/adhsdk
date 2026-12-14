import AppKit
import os
import UniformTypeIdentifiers
import AgenticDeveloperHubSDKDatabase

/// The popover the Downloads button opens (contract `adbrowser-downloads`,
/// criterion 3.2): one row per running download, each with its file name, a
/// progress bar and a cancel × at the right end, and `Show All Downloads`,
/// which opens the host's Downloads window.
///
/// The rows follow the download manager while the popover shows: a download
/// that starts gets a row, one that finishes, fails or is canceled leaves.
@MainActor
public final class BrowserDownloadsPopover: NSViewController, NSPopoverDelegate {

    /// What `Show All Downloads` does: the host opens its Downloads window
    /// (ADWeb sets it). While no host has set it the button is disabled.
    public static var showAllDownloads: (@MainActor () -> Void)?

    static let identifier = "browser-downloads.popover"
    static let title = "Downloads"
    static let showAllTitle = "Show All Downloads"
    static let width: CGFloat = 380
    private static let logger = Logger(subsystem: "AgenticDeveloperHubSDK", category: "BrowserDownloads")

    let popover = NSPopover()
    private let manager: BrowserDownloadManager
    private var observation: BrowserDownloadManager.Observation?
    /// Makes a click on `anchor` close the popover rather than reopen it.
    private let toggle = BrowserPopoverAnchorToggle()
    /// The button the popover opened from.
    weak var anchor: NSView?

    let rowsStack = NSStackView()
    let showAllButton = NSButton(title: BrowserDownloadsPopover.showAllTitle, target: nil, action: nil)
    /// The rows showing, in the manager's order (oldest first).
    private(set) var rows: [BrowserDownloadsPopoverRow] = []

    init(manager: BrowserDownloadManager) {
        self.manager = manager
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
    }

    /// Follows the manager from now until the popover closes.
    func startObserving() {
        observation = manager.addObserver { [weak self] _ in self?.reload() }
        reload()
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

    /// Brings the rows in line with the running downloads: a row per
    /// download, kept across updates so its progress bar moves rather than
    /// being rebuilt, in the manager's order.
    func reload() {
        _ = view
        let running = manager.running
        let byID = Dictionary(uniqueKeysWithValues: rows.map { ($0.id, $0) })
        let before = rows.count
        rows = running.map { entry in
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
        return row
    }

    // MARK: - Actions

    @objc func cancelDownload(_ sender: NSButton) {
        guard let row = rows.first(where: { $0.cancelButton === sender }) else { return }
        Self.logger.info("downloads popover canceled a download")
        manager.cancel(id: row.id)
    }

    @objc func showAllDownloads(_ sender: Any?) {
        guard let show = Self.showAllDownloads else { return }
        popover.performClose(nil)
        show()
    }
}

/// One running download in the popover: file icon, name, progress bar, bytes
/// so far, and the cancel × at the row's right end.
@MainActor
final class BrowserDownloadsPopoverRow: NSView {

    let id: UUID
    let iconView = NSImageView()
    let nameLabel = NSTextField(labelWithString: "")
    let progressBar = NSProgressIndicator()
    let detailLabel = NSTextField(labelWithString: "")
    let cancelButton = NSButton()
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
        nameLabel.lineBreakMode = .byTruncatingMiddle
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

        let texts = NSStackView(views: [nameLabel, progressBar, detailLabel])
        texts.orientation = .vertical
        texts.alignment = .leading
        texts.spacing = 3
        texts.translatesAutoresizingMaskIntoConstraints = false

        addSubview(iconView)
        addSubview(texts)
        addSubview(cancelButton)
        NSLayoutConstraint.activate([
            iconView.leadingAnchor.constraint(equalTo: leadingAnchor),
            iconView.centerYAnchor.constraint(equalTo: centerYAnchor),
            iconView.widthAnchor.constraint(equalToConstant: 24),
            iconView.heightAnchor.constraint(equalToConstant: 24),
            texts.leadingAnchor.constraint(equalTo: iconView.trailingAnchor, constant: 10),
            texts.topAnchor.constraint(equalTo: topAnchor, constant: 7),
            texts.bottomAnchor.constraint(equalTo: bottomAnchor, constant: -7),
            cancelButton.leadingAnchor.constraint(equalTo: texts.trailingAnchor, constant: 10),
            cancelButton.trailingAnchor.constraint(equalTo: trailingAnchor),
            cancelButton.centerYAnchor.constraint(equalTo: centerYAnchor),
            progressBar.widthAnchor.constraint(equalTo: texts.widthAnchor),
            nameLabel.widthAnchor.constraint(lessThanOrEqualTo: texts.widthAnchor),
            detailLabel.widthAnchor.constraint(lessThanOrEqualTo: texts.widthAnchor)
        ])
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    /// Shows `entry` as it stands now.
    func show(_ entry: BrowserDownloadEntry) {
        if nameLabel.stringValue != entry.fileName || iconView.image == nil {
            iconView.image = Self.icon(forFileNamed: entry.fileName)
        }
        nameLabel.stringValue = entry.fileName
        setAccessibilityLabel(entry.fileName)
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
