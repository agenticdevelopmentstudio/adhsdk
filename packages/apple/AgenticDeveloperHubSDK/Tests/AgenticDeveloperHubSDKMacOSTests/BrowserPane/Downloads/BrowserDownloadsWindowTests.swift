import XCTest
import AppKit
import AgenticDeveloperHubSDKCore
import AgenticDeveloperHubSDKDatabase
@testable import AgenticDeveloperHubSDKMacOS

/// The Downloads window and Window ▸ Downloads (contract adbrowser-downloads
/// 2.1, 2.2, 2.4, 2.5, 2.7): one window, opted into by the host's store; the
/// header and every card control carrying its identifier and label; each
/// control doing what it says, through injected actions.
@MainActor
final class BrowserDownloadsWindowTests: XCTestCase {

    private var directory: URL!
    private var store: BrowserDownloadsStore!
    /// The download folder these tests inject must win, scratch home or not.
    private var testHome: AppTestHomeCleared!

    override func setUp() async throws {
        testHome = AppTestHomeCleared()
        directory = FileManager.default.temporaryDirectory
            .appendingPathComponent("BrowserDownloadsWindowTests-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        store = try BrowserDownloadsStore(path: directory.appendingPathComponent("History.db").path)
    }

    override func tearDown() async throws {
        defer { testHome.restore() }
        BrowserDownloadsWindowController.resetForTesting()
        BrowserDownloadsWindowController.store = nil
        store = nil
        try? FileManager.default.removeItem(at: directory)
    }

    // MARK: - 2.1 the menu item and the one window

    // 2.1.5, 2.1.6, 2.1.7
    func testTheWindowMenuOffersDownloadsOnlyWithAStore() {
        let menus = WebBrowserAppMenus(keyPane: { nil })
        BrowserDownloadsWindowController.store = nil
        XCTAssertTrue(menus.window.isEmpty, "a host with no download history (the Kitchen) gets no item")
        XCTAssertFalse(BrowserDownloadsWindowController.canShow)
        XCTAssertNil(BrowserDownloadsWindowController.shared())

        BrowserDownloadsWindowController.store = store
        XCTAssertEqual(menus.window.map(\.title), ["Downloads"])
        XCTAssertEqual(menus.window.first?.identifier, "downloads", "menu.window.downloads in the menu bar")
    }

    func testTheItemSitsUnderMenuWindowDownloadsInTheMenuBar() throws {
        BrowserDownloadsWindowController.store = store
        let menus = WebBrowserAppMenus(keyPane: { nil })
        let bar = StandardMainMenu.make(.init(appName: "Test", windowCommands: menus.window))
        let window = try XCTUnwrap(bar.items.first { $0.accessibilityIdentifier() == "menu.window" }?.submenu)
        let item = try XCTUnwrap(window.items.first { $0.title == "Downloads" })
        XCTAssertEqual(item.accessibilityIdentifier(), "menu.window.downloads")
    }

    // 2.1.1–2.1.4
    func testShowingTwiceOrAfterClosingIsTheSameOneWindow() throws {
        BrowserDownloadsWindowController.store = store
        BrowserDownloadsWindowController.show()
        let first = try XCTUnwrap(BrowserDownloadsWindowController.existing)
        let window = try XCTUnwrap(first.window)
        XCTAssertEqual(BrowserDownloadsWindowController.windowID, "web-downloads")
        XCTAssertEqual(first.windowID, "web-downloads")
        XCTAssertEqual(window.accessibilityIdentifier(), "browser-downloads.window")

        BrowserDownloadsWindowController.show()
        XCTAssertTrue(BrowserDownloadsWindowController.existing === first)
        window.close()
        BrowserDownloadsWindowController.show()
        XCTAssertTrue(BrowserDownloadsWindowController.existing === first)
        XCTAssertTrue(first.window === window)
        let open = NSApp.windows.filter { $0.accessibilityIdentifier() == "browser-downloads.window" && $0.isVisible }
        XCTAssertEqual(open.count, 1)
    }

    // MARK: - The view

    private struct Recorded {
        var opened: [URL] = []
        var revealed: [URL] = []
        var copied: [URL] = []
        var retried: [URL] = []
        var canceled: [UUID] = []
    }

    private var recorded = Recorded()

    private func makeView(fileExists: @escaping (String) -> Bool = { _ in true })
        -> BrowserDownloadsViewController {
        let actions = BrowserDownloadsActions(
            openFile: { [unowned self] in recorded.opened.append($0) },
            showInFolder: { [unowned self] in recorded.revealed.append($0) },
            copyLink: { [unowned self] in recorded.copied.append($0) },
            retry: { [unowned self] in recorded.retried.append($0) },
            cancel: { [unowned self] in recorded.canceled.append($0) })
        let controller = BrowserDownloadsViewController(
            model: BrowserDownloadsListModel(store: store, manager: BrowserDownloadManager()),
            actions: actions, fileExists: fileExists)
        let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 760, height: 600),
                              styleMask: [.titled], backing: .buffered, defer: false)
        window.contentViewController = controller
        controller.view.layoutSubtreeIfNeeded()
        return controller
    }

    private func settleRows(_ controller: BrowserDownloadsViewController, count: Int) async {
        await controller.model.reload()
        let deadline = Date().addingTimeInterval(5)
        while controller.rows.count != count, Date() < deadline {
            try? await Task.sleep(nanoseconds: 5_000_000)
        }
        controller.tableView.layoutSubtreeIfNeeded()
    }

    // 2.2.1–2.2.3, 2.7.2–2.7.5
    func testTheHeaderAndListCarryTheirIdentifiersAndLabels() {
        let controller = makeView()
        // The themed field keeps its placeholder as an attributed string.
        let placeholder = controller.searchField.placeholderString
            ?? controller.searchField.placeholderAttributedString?.string
        XCTAssertEqual(placeholder, "Search download history")
        XCTAssertEqual(controller.searchField.accessibilityIdentifier(), "browser-downloads.filter")
        XCTAssertEqual(controller.clearButton.title, "Clear all")
        XCTAssertEqual(controller.clearButton.accessibilityIdentifier(), "browser-downloads.clear")
        XCTAssertEqual(controller.tableView.accessibilityIdentifier(), "browser-downloads.list")
        let title = controller.view.subviews.compactMap { $0 as? NSTextField }
            .first { $0.accessibilityIdentifier() == "browser-downloads.title" }
        XCTAssertEqual(title?.stringValue, "Downloads")

        // Title left, field centred, Clear all right.
        let bounds = controller.view.bounds
        XCTAssertLessThan(title!.frame.midX, bounds.midX)
        XCTAssertEqual(controller.searchField.frame.midX, bounds.midX, accuracy: 1)
        XCTAssertGreaterThan(controller.clearButton.frame.midX, bounds.midX)
    }

    // 2.3 in the view: headings then cards.
    func testRowsAreHeadingsFollowedByTheirCards() {
        let today = BrowserDownloadEntry(fileName: "a", sourceURL: nil, startedAt: Date(), state: .finished)
        let rows = BrowserDownloadsViewController.rows(for: [
            BrowserDownloadsSection(title: "Today", day: Date(), entries: [today])
        ])
        XCTAssertEqual(rows, [.heading("Today"), .card(today)])
    }

    // 2.4.1–2.4.3, 2.4.6–2.4.8, 2.4.11, 2.7.6–2.7.8, 2.7.10, 2.7.11
    func testAFinishedCardsControlsCarryTheirIdsLabelsAndActions() async throws {
        let path = directory.appendingPathComponent("a-very-long-file-name-\(String(repeating: "x", count: 200)).zip")
        FileManager.default.createFile(atPath: path.path, contents: Data("x".utf8))
        let entry = BrowserDownloadEntry(
            fileName: path.lastPathComponent, destinationPath: path.path,
            sourceURL: URL(string: "https://example.com/files/a.zip"), state: .finished)
        try await store.save(entry)
        let controller = makeView()
        await settleRows(controller, count: 2)
        let cell = try XCTUnwrap(controller.cardCell(id: entry.id))

        XCTAssertFalse(cell.nameLink.isHidden)
        XCTAssertEqual(cell.nameLink.accessibilityIdentifier(), "browser-downloads.open")
        XCTAssertEqual(cell.nameLink.accessibilityLabel(), entry.fileName)
        XCTAssertEqual(cell.nameLink.cell?.lineBreakMode, .byTruncatingMiddle, "a long name ends in an ellipsis")
        XCTAssertNotNil(cell.iconView.image)
        XCTAssertEqual(cell.fromLabel.stringValue, "From example.com")
        XCTAssertFalse(cell.fromLabel.isHidden)

        let visible = cell.buttons.filter { !$0.value.isHidden }
        XCTAssertEqual(Set(visible.keys), [.copyLink, .showInFolder, .remove])
        for (kind, control) in cell.buttons {
            XCTAssertEqual(control.accessibilityIdentifier(), kind.accessibilityID)
            XCTAssertEqual(control.accessibilityLabel(), kind.label, "every button has a label")
        }

        cell.nameLink.performClick(nil)
        (cell.buttons[.copyLink] as? NSButton)?.performClick(nil)
        (cell.buttons[.showInFolder] as? NSButton)?.performClick(nil)
        XCTAssertEqual(recorded.opened, [path])
        XCTAssertEqual(recorded.copied, [URL(string: "https://example.com/files/a.zip")!])
        XCTAssertEqual(recorded.revealed, [path])

        // 2.4.9 / 2.4.10: remove drops the row, the file stays.
        (cell.buttons[.remove] as? NSButton)?.performClick(nil)
        await settleRows(controller, count: 0)
        XCTAssertTrue(controller.rows.isEmpty)
        XCTAssertTrue(FileManager.default.fileExists(atPath: path.path))
    }

    // 2.4.5, 2.4.12, 2.4.13, 2.4.15
    func testAMissingFileIsStruckThroughAndNoSourceHidesFromAndCopy() async throws {
        let entry = BrowserDownloadEntry(
            fileName: "gone.zip", destinationPath: directory.appendingPathComponent("gone.zip").path,
            sourceURL: nil, state: .finished)
        try await store.save(entry)
        let controller = makeView(fileExists: { _ in false })
        await settleRows(controller, count: 2)
        let cell = try XCTUnwrap(controller.cardCell(id: entry.id))
        XCTAssertTrue(cell.nameLink.isHidden, "not a link")
        XCTAssertFalse(cell.nameLabel.isHidden)
        let struck = cell.nameLabel.attributedStringValue.attribute(.strikethroughStyle, at: 0, effectiveRange: nil)
        XCTAssertEqual(struck as? Int, NSUnderlineStyle.single.rawValue)
        XCTAssertTrue(cell.fromLabel.isHidden, "no From line without a source")
        XCTAssertFalse((cell.buttons[.copyLink] as? NSButton)?.isEnabled ?? true)
        cell.nameLink.performClick(nil)
        XCTAssertTrue(recorded.opened.isEmpty)
    }

    // 2.5.1–2.5.10, 2.7.9
    func testACanceledCardHasMoreWithRetryInPlaceOfShowInFolder() async throws {
        let source = URL(string: "https://example.com/files/again.zip")!
        let entry = BrowserDownloadEntry(fileName: "again.zip", sourceURL: source, state: .canceled)
        try await store.save(entry)
        let controller = makeView()
        await settleRows(controller, count: 2)
        let cell = try XCTUnwrap(controller.cardCell(id: entry.id))

        let visible = Set(cell.buttons.filter { !$0.value.isHidden }.keys)
        XCTAssertEqual(visible, [.copyLink, .more, .remove])
        XCTAssertEqual(cell.statusLabel.stringValue, "Canceled")
        XCTAssertEqual(cell.moreButton.accessibilityIdentifier(), "browser-downloads.more")
        XCTAssertEqual(cell.moreButton.accessibilityLabel(), "More Actions")
        let commands = cell.moreButton.itemArray.dropFirst().map(\.title)
        XCTAssertEqual(commands, ["Retry"], "the more menu holds one command")

        cell.retry(nil)
        XCTAssertEqual(recorded.retried, [source])
        (cell.buttons[.copyLink] as? NSButton)?.performClick(nil)
        XCTAssertEqual(recorded.copied, [source])
    }

    // MARK: - Card layout

    /// Review f3: a card with no progress bar (here a canceled one) lays out
    /// its name and `From` line across the space between the icon and the
    /// buttons. The text column's width once came from the hidden bar alone,
    /// so both labels collapsed to nothing.
    func testANonRunningCardShowsItsNameAndFromLineAtTheWindowsWidth() async throws {
        let entry = BrowserDownloadEntry(
            fileName: "quarterly-report.pdf", sourceURL: URL(string: "https://downloads.example.com/r.pdf"),
            state: .canceled)
        try await store.save(entry)
        let controller = makeView()
        await settleRows(controller, count: 2)
        let cell = try XCTUnwrap(controller.cardCell(id: entry.id))
        controller.view.layoutSubtreeIfNeeded()
        cell.layoutSubtreeIfNeeded()

        XCTAssertGreaterThan(cell.frame.width, 600, "the card is laid out at the window's width")
        XCTAssertFalse(cell.nameLabel.isHidden)
        XCTAssertFalse(cell.fromLabel.isHidden)
        for label in [cell.nameLabel, cell.fromLabel] {
            XCTAssertGreaterThanOrEqual(
                label.frame.width, label.intrinsicContentSize.width - 1,
                "\(label.stringValue) shows its whole text, not a collapsed label")
            XCTAssertGreaterThan(label.frame.width, 40)
        }
        let firstButton = try XCTUnwrap(cell.buttons[.copyLink])
        let nameRight = cell.convert(cell.nameLabel.bounds, from: cell.nameLabel).maxX
        let buttonsLeft = cell.convert(firstButton.bounds, from: firstButton).minX
        XCTAssertLessThanOrEqual(nameRight, buttonsLeft, "the name stops short of the buttons")
    }

    /// Review f3: a name longer than the card truncates in the middle rather
    /// than pushing the buttons out or collapsing.
    func testALongNameOnANonRunningCardTruncatesBesideTheButtons() async throws {
        let entry = BrowserDownloadEntry(
            fileName: "a-very-long-file-name-\(String(repeating: "x", count: 300)).zip",
            sourceURL: URL(string: "https://example.com/x.zip"), state: .failed)
        try await store.save(entry)
        let controller = makeView()
        await settleRows(controller, count: 2)
        let cell = try XCTUnwrap(controller.cardCell(id: entry.id))
        cell.layoutSubtreeIfNeeded()

        XCTAssertGreaterThan(cell.nameLabel.frame.width, 200, "the name fills the text column")
        let firstButton = try XCTUnwrap(cell.buttons[.copyLink])
        let nameRight = cell.convert(cell.nameLabel.bounds, from: cell.nameLabel).maxX
        let buttonsLeft = cell.convert(firstButton.bounds, from: firstButton).minX
        XCTAssertLessThanOrEqual(nameRight, buttonsLeft, "the buttons stay on the card")
    }

    /// Review f4: the more button draws the vertical ellipsis alone, never
    /// its title item's text squeezed beside it.
    func testTheMoreButtonDrawsOnlyItsEllipsisImage() {
        let cell = BrowserDownloadCardCell()
        XCTAssertEqual(cell.moreButton.imagePosition, .imageOnly)
        XCTAssertEqual((cell.moreButton.cell as? NSPopUpButtonCell)?.imagePosition, .imageOnly)
        XCTAssertTrue(cell.moreButton.itemArray.first?.image === BrowserDownloadCardCell.verticalEllipsis)
    }

    /// Review f5: a card's more menu does not outlive its card. Clear all
    /// and a list change both reload the table, and each reload closes any
    /// open card menu first, so no drawn Retry is left aimed at a reused cell.
    func testReloadingTheListClosesAnOpenCardMenu() async throws {
        let entry = BrowserDownloadEntry(
            fileName: "again.zip", sourceURL: URL(string: "https://example.com/again.zip"), state: .canceled)
        try await store.save(entry)
        let controller = makeView()
        await settleRows(controller, count: 2)
        let cell = try XCTUnwrap(controller.cardCell(id: entry.id))
        // Opened the way AppKit tells the card: tracking a menu is modal,
        // so a test cannot pop it up.
        let menu = try XCTUnwrap(cell.moreButton.menu)
        XCTAssertTrue(menu.delegate === cell, "the card hears its menu open and close")
        cell.menuWillOpen(menu)

        let beforeChange = cell.menuCloses
        try await store.save(BrowserDownloadEntry(fileName: "other.zip", sourceURL: nil, state: .failed))
        await settleRows(controller, count: 3)
        XCTAssertGreaterThan(cell.menuCloses, beforeChange, "a list change closes the menu")

        // The list's cells were made again by the reload: the card's cell now.
        let shown = try XCTUnwrap(controller.cardCell(id: entry.id))
        shown.menuWillOpen(try XCTUnwrap(shown.moreButton.menu))
        let beforeClear = shown.menuCloses
        controller.clearAll(nil)
        let deadline = Date().addingTimeInterval(5)
        while !controller.rows.isEmpty, Date() < deadline {
            try? await Task.sleep(nanoseconds: 5_000_000)
        }
        XCTAssertTrue(controller.rows.isEmpty)
        XCTAssertGreaterThan(shown.menuCloses, beforeClear, "Clear all closes the menu")
    }

    /// Review f6: the more button's accessibility title is a word, not the
    /// class name `NSMenuItem` an untitled title item gave it; the words are
    /// not drawn, the button being image-only.
    func testTheMoreButtonHasARealAccessibilityTitle() {
        let cell = BrowserDownloadCardCell()
        XCTAssertEqual(cell.moreButton.accessibilityTitle(), "More Actions")
        XCTAssertEqual(cell.moreButton.itemArray.first?.title, "More Actions")
        XCTAssertEqual(cell.moreButton.title, "More Actions")
        XCTAssertNotEqual(cell.moreButton.accessibilityTitle(), "NSMenuItem")
        XCTAssertEqual(cell.moreButton.imagePosition, .imageOnly, "the title is never drawn")
        XCTAssertEqual(cell.moreButton.itemArray.dropFirst().map(\.title), ["Retry"])
    }

    /// Review f8: a running row that nothing runs, its owner's pid now held
    /// by another program (launchd, pid 1, under the default check), shows
    /// as failed in the window with Remove, and Remove drops it.
    func testAStaleRunningRowOffersRemoveInTheWindow() async throws {
        let other = try BrowserDownloadsStore(
            database: BoundedDatabase(path: store.databasePath), ownerPID: 1, isLiveAppCopy: { _ in true })
        let entry = BrowserDownloadEntry(
            fileName: "orphan.zip", sourceURL: URL(string: "https://example.com/orphan.zip"))
        try await other.save(entry)
        let controller = makeView()
        await settleRows(controller, count: 2)
        let cell = try XCTUnwrap(controller.cardCell(id: entry.id))

        let visible = Set(cell.buttons.filter { !$0.value.isHidden }.keys)
        XCTAssertTrue(visible.contains(.remove), "\(visible)")
        XCTAssertFalse(visible.contains(.cancel), "\(visible)")
        XCTAssertEqual(cell.statusLabel.stringValue, "Failed")

        (cell.buttons[.remove] as? NSButton)?.performClick(nil)
        await settleRows(controller, count: 0)
        XCTAssertTrue(controller.rows.isEmpty)
        let removed = try await store.entry(id: entry.id)
        XCTAssertNil(removed)
    }

    // MARK: - Retry and copy link, for real

    // 2.5.8, 2.5.9: a new entry, saved in the Download Folder.
    func testRetryStartsANewDownloadIntoTheDownloadFolder() async throws {
        let settings = UserSettings(
            with: InMemorySettingsStorageProvider(),
            secureSettingsProvider: InMemorySecureSettingsStorageProvider())
        settings.set(directory.appendingPathComponent("Downloads").path, for: UserSettings.browserDownloadDirectory)
        settings.set(false, for: UserSettings.browserAsksDownloadLocation)
        let manager = BrowserDownloadManager()
        var started: FakeDownloadTransfer?
        let retrier = BrowserDownloadRetrier(history: store, manager: manager, settings: settings) { url in
            let transfer = FakeDownloadTransfer(url: url.absoluteString)
            started = transfer
            return transfer
        }
        let old = BrowserDownloadEntry(
            fileName: "again.zip", sourceURL: URL(string: "https://example.com/again.zip"), state: .failed)
        try await store.save(old)

        let retried = await retrier.retry(old.sourceURL!)
        let id = try XCTUnwrap(retried)
        XCTAssertNotEqual(id, old.id, "a new entry")
        let destination = await started?.respond(suggestedFilename: "again.zip")
        XCTAssertEqual(destination?.deletingLastPathComponent().path,
                       directory.appendingPathComponent("Downloads").path)
        started?.finish()
        await manager.flushHistory()
        let oldState = try await store.entry(id: old.id)?.state
        let newState = try await store.entry(id: id)?.state
        XCTAssertEqual(oldState, .failed, "the old entry is kept")
        XCTAssertEqual(newState, .finished)
    }

    // 2.5.12
    func testARetryThatCannotStartChangesNothing() async throws {
        let retrier = BrowserDownloadRetrier(history: store, manager: BrowserDownloadManager()) { _ in nil }
        let id = await retrier.retry(URL(string: "https://example.com/x")!)
        XCTAssertNil(id)
        XCTAssertEqual(try store.count(), 0)
    }

    // 2.4.7 through the standard actions, on a private pasteboard.
    func testCopyLinkPutsTheAddressOnThePasteboard() {
        let pasteboard = NSPasteboard(name: NSPasteboard.Name("BrowserDownloadsWindowTests-\(UUID().uuidString)"))
        defer { pasteboard.releaseGlobally() }
        let actions = BrowserDownloadsActions.standard(
            retrier: BrowserDownloadRetrier(history: nil), pasteboard: pasteboard)
        actions.copyLink(URL(string: "https://example.com/a.zip")!)
        XCTAssertEqual(pasteboard.string(forType: .string), "https://example.com/a.zip")
    }
}
