import XCTest
import AppKit
import AgenticDeveloperHubSDKCore
import AgenticDeveloperHubSDKDatabase
@testable import AgenticDeveloperHubSDKMacOS

/// The Downloads button beside the address bar and its popover (contract
/// adbrowser-downloads, criteria 3.1 and 3.2), over a fake download source.
/// The case ids in each test's comment are the phase's `Cases:` note.
@MainActor
final class BrowserDownloadsToolbarTests: XCTestCase {

    private var directory: URL!
    private var manager: BrowserDownloadManager!
    private var history: RecordingDownloadsStore!
    private var engines: [FakeBrowserEngine] = []

    override func setUp() async throws {
        directory = FileManager.default.temporaryDirectory
            .appendingPathComponent("BrowserDownloadsToolbarTests-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        manager = BrowserDownloadManager()
        history = RecordingDownloadsStore()
        engines = []
        BrowserDownloadsPopover.showAllDownloads = nil
    }

    override func tearDown() async throws {
        BrowserDownloadsPopover.showAllDownloads = nil
        try? FileManager.default.removeItem(at: directory)
    }

    // MARK: - Helpers

    @discardableResult
    private func start(
        _ name: String = "archive.zip", expectedBytes: Int64? = 100
    ) async -> (UUID, FakeDownloadTransfer) {
        let transfer = FakeDownloadTransfer(url: "https://example.com/files/\(name)", expectedBytes: expectedBytes)
        let id = manager.adopt(transfer, history: history, destination: { [directory] name in
            directory!.appendingPathComponent(name)
        })
        await transfer.respond(suggestedFilename: name)
        return (id, transfer)
    }

    /// Progress arrives through KVO and hops to the main actor; this lets it.
    private func settle(until condition: @escaping () -> Bool, timeout: TimeInterval = 5) async {
        let deadline = Date().addingTimeInterval(timeout)
        while !condition(), Date() < deadline {
            try? await Task.sleep(nanoseconds: 5_000_000)
        }
    }

    private func makePane(recording: Bool) -> WebBrowserPaneViewController {
        let settings = UserSettings(
            with: InMemorySettingsStorageProvider(),
            secureSettingsProvider: InMemorySecureSettingsStorageProvider())
        settings.set(directory.path, for: UserSettings.browserDownloadDirectory)
        let pane = WebBrowserPaneViewController(
            makeEngine: { [unowned self] configuration in
                let engine = FakeBrowserEngine(configuration: configuration)
                engines.append(engine)
                return engine
            },
            engineKind: .safari, minimizedSymbol: "safari", store: EphemeralPaneStateStore(),
            settings: settings, history: nil, homeURL: WebBrowserPaneViewController.blankPage)
        pane.downloadManager = manager
        pane.downloadHistory = recording ? history : nil
        _ = pane.view
        return pane
    }

    private func makePopover() -> BrowserDownloadsPopover {
        let popover = BrowserDownloadsPopover(manager: manager)
        popover.startObserving()
        return popover
    }

    private func descendants(of view: NSView) -> [NSView] {
        view.subviews + view.subviews.flatMap { descendants(of: $0) }
    }

    // MARK: - 3.1 The button

    /// 3.1.1, 3.1.13, 3.1.16: a pane whose host keeps a history shows the
    /// button in its address row, still with nothing running.
    func testAPaneWithAHistoryShowsTheButtonBesideTheAddressBar() throws {
        let pane = makePane(recording: true)
        XCTAssertFalse(pane.downloadsButton.isHidden)
        let bar = try XCTUnwrap(pane.downloadsButton.superview as? NSStackView)
        let views = bar.arrangedSubviews
        let box = try XCTUnwrap(views.firstIndex { $0 === pane.addressBox })
        XCTAssertEqual(views.firstIndex { $0 === pane.downloadsButton }, box + 1, "right after the address box")
        XCTAssertFalse(pane.downloadsButton.isAnimating)
        XCTAssertEqual(pane.downloadsButton.runningCount, 0)
    }

    /// 3.1.11, 3.1.13: a pane with no history (the Kitchen's) shows none.
    func testAPaneWithNoHistoryShowsNoButton() {
        let pane = makePane(recording: false)
        XCTAssertTrue(pane.downloadsButton.isHidden)
        let shown = descendants(of: pane.view).filter {
            !$0.isHiddenOrHasHiddenAncestor && $0.accessibilityIdentifier() == "browser.downloads-button"
        }
        XCTAssertTrue(shown.isEmpty)
    }

    /// 3.1.12: the Kitchen's pane still downloads with no store and no button.
    func testAPaneWithNoHistoryStillDownloads() async throws {
        let pane = makePane(recording: false)
        let transfer = FakeDownloadTransfer(url: "https://example.com/a.bin", expectedBytes: 2)
        XCTAssertTrue(pane.browserEngine(engines[0], didStartDownload: transfer))
        await transfer.respond(suggestedFilename: "a.bin")
        try transfer.receive(2)
        transfer.finish()
        XCTAssertTrue(manager.running.isEmpty)
        XCTAssertTrue(history.saves.isEmpty)
    }

    /// Opting in later (the host sets the history after building the pane)
    /// shows the button; dropping it hides it again.
    func testTheButtonFollowsTheOptIn() {
        let pane = makePane(recording: false)
        pane.downloadHistory = history
        XCTAssertFalse(pane.downloadsButton.isHidden)
        pane.downloadHistory = nil
        XCTAssertTrue(pane.downloadsButton.isHidden)
    }

    /// 3.1.3, 3.1.4, 3.1.5, 3.1.6: animates from one running download,
    /// keeps animating while others still run, stops with the last.
    func testTheButtonAnimatesWhileAnyDownloadRuns() async throws {
        let pane = makePane(recording: true)
        let button = pane.downloadsButton
        let (_, first) = await start("one.zip")
        XCTAssertTrue(button.isAnimating)
        XCTAssertEqual(button.runningCount, 1)
        XCTAssertEqual(button.symbolName, BrowserDownloadsButton.runningSymbol)
        let (_, second) = await start("two.zip")
        XCTAssertTrue(button.isAnimating)
        XCTAssertEqual(button.runningCount, 2)
        XCTAssertFalse(button.badge.superview?.isHidden ?? true, "a count from two up")
        XCTAssertEqual(button.badge.stringValue, "2")
        first.finish()
        XCTAssertTrue(button.isAnimating, "one still runs")
        XCTAssertEqual(button.runningCount, 1)
        XCTAssertTrue(button.badge.superview?.isHidden ?? false)
        second.finish()
        XCTAssertFalse(button.isAnimating)
        XCTAssertEqual(button.runningCount, 0)
        XCTAssertEqual(button.symbolName, BrowserDownloadsButton.stillSymbol)
    }

    /// 3.1.7: stops when the last download is canceled.
    func testTheButtonStopsWhenTheLastDownloadIsCanceled() async {
        let pane = makePane(recording: true)
        let (id, _) = await start()
        XCTAssertTrue(pane.downloadsButton.isAnimating)
        manager.cancel(id: id)
        XCTAssertFalse(pane.downloadsButton.isAnimating)
    }

    /// 3.1.8: stops when the last download fails.
    func testTheButtonStopsWhenTheLastDownloadFails() async {
        let pane = makePane(recording: true)
        let (_, transfer) = await start()
        XCTAssertTrue(pane.downloadsButton.isAnimating)
        transfer.fail()
        XCTAssertFalse(pane.downloadsButton.isAnimating)
    }

    /// 3.1.14, 3.1.15: every pane's button follows every download, wherever
    /// it started, including one whose pane has gone.
    func testEveryPaneFollowsEveryDownload() async throws {
        let first = makePane(recording: true)
        var second: WebBrowserPaneViewController? = makePane(recording: true)
        let transfer = FakeDownloadTransfer(url: "https://example.com/b.bin", expectedBytes: 4)
        XCTAssertTrue(try XCTUnwrap(second).browserEngine(engines[1], didStartDownload: transfer))
        await transfer.respond(suggestedFilename: "b.bin")
        XCTAssertTrue(first.downloadsButton.isAnimating, "a download from another pane")
        second = nil
        XCTAssertTrue(first.downloadsButton.isAnimating, "it outlives its pane")
        transfer.finish()
        XCTAssertFalse(first.downloadsButton.isAnimating)
    }

    /// 3.1.9, 3.1.10: its identifier and label, and a value that tells the
    /// states apart.
    func testTheButtonsIdentifierAndLabel() {
        let button = BrowserDownloadsButton()
        XCTAssertEqual(button.accessibilityIdentifier(), "browser.downloads-button")
        XCTAssertEqual(button.accessibilityLabel(), "Downloads")
        XCTAssertEqual(button.accessibilityValue() as? String, "No downloads running")
        button.showRunning(1)
        XCTAssertEqual(button.accessibilityValue() as? String, "1 download running")
        button.showRunning(3)
        XCTAssertEqual(button.accessibilityValue() as? String, "3 downloads running")
    }

    /// With less motion asked for, the ring shows but does not turn.
    func testReducedMotionShowsTheRingStill() {
        let button = BrowserDownloadsButton()
        button.reducesMotion = { true }
        button.showRunning(1)
        XCTAssertFalse(button.isAnimating)
        XCTAssertEqual(button.symbolName, BrowserDownloadsButton.runningSymbol)
    }

    // MARK: - 3.2 The popover

    /// 3.2.2, 3.2.15: with nothing running, no rows, and Show All Downloads.
    func testThePopoverWithNothingRunning() {
        let popover = makePopover()
        XCTAssertTrue(popover.rows.isEmpty)
        XCTAssertTrue(popover.rowsStack.isHidden)
        XCTAssertFalse(popover.showAllButton.isHidden)
        XCTAssertEqual(popover.showAllButton.title, "Show All Downloads")
        XCTAssertEqual(popover.showAllButton.accessibilityIdentifier(), "browser-downloads.show-all")
    }

    /// 3.2.1 (the identifier): the popover's content is
    /// `browser-downloads.popover`, an accessibility element.
    func testThePopoversIdentifier() {
        let popover = makePopover()
        XCTAssertEqual(popover.view.accessibilityIdentifier(), "browser-downloads.popover")
        XCTAssertTrue(popover.view.isAccessibilityElement())
    }

    /// 3.2.3, 3.2.4, 3.2.7, 3.2.8: one row per running download, with its
    /// name, a progress bar, and a labelled cancel × at the right end.
    func testOneRowPerRunningDownload() async throws {
        await start("one.zip")
        await start("two.dmg")
        let popover = makePopover()
        XCTAssertEqual(popover.rows.map(\.nameLabel.stringValue), ["one.zip", "two.dmg"])
        XCTAssertEqual(Set(popover.rows.map(\.id)).count, 2, "no duplicates")
        let row = try XCTUnwrap(popover.rows.first)
        XCTAssertEqual(row.cancelButton.accessibilityIdentifier(), "browser-downloads.cancel")
        XCTAssertEqual(row.cancelButton.accessibilityLabel(), "Cancel download of one.zip")
        row.layoutSubtreeIfNeeded()
        row.frame = NSRect(x: 0, y: 0, width: 352, height: 50)
        row.layoutSubtreeIfNeeded()
        // In the row's coordinates: each sits in a stack of its own.
        let cancel = row.cancelButton.convert(row.cancelButton.bounds, to: row)
        let progress = row.progressBar.convert(row.progressBar.bounds, to: row)
        XCTAssertEqual(cancel.maxX, row.bounds.maxX, accuracy: 0.5, "at the row's right end")
        XCTAssertGreaterThan(cancel.minX, progress.maxX)
    }

    /// A finished row's Open button sits where the × was, at the right end.
    func testAFinishedRowsOpenButtonIsAtTheRightEnd() async throws {
        let (id, _) = await start("one.zip")
        let popover = makePopover()
        let row = try XCTUnwrap(popover.rows.first)
        var entry = try XCTUnwrap(manager.entry(id: id))
        entry.state = .finished
        entry.destinationPath = directory.appendingPathComponent("one.zip").path
        row.show(entry)
        popover.view.layoutSubtreeIfNeeded()
        XCTAssertTrue(row.cancelButton.isHidden)
        XCTAssertFalse(row.openButton.isHidden)
        let stack = try XCTUnwrap(row.openButton.superview)
        let open = row.convert(row.openButton.alignmentRect(forFrame: row.openButton.frame), from: stack)
        XCTAssertEqual(open.maxX, row.bounds.maxX, accuracy: 0.5)
    }

    /// The finished rows: a day's downloads whose file is still there, the
    /// most recently finished first, exactly 24 hours included.
    func testRecentFinishedKeepsADaysFilesNewestFirst() {
        let now = Date(timeIntervalSince1970: 1_800_000_000)
        func entry(_ name: String, hoursAgo: Double, state: BrowserDownloadState = .finished) -> BrowserDownloadEntry {
            BrowserDownloadEntry(
                fileName: name, destinationPath: "/tmp/\(name)", sourceURL: nil,
                endedAt: now.addingTimeInterval(-hoursAgo * 3600), state: state)
        }
        let recent = BrowserDownloadsPopover.recentFinished(
            in: [entry("two", hoursAgo: 2), entry("old", hoursAgo: 25), entry("gone", hoursAgo: 1),
                 entry("day", hoursAgo: 24), entry("canceled", hoursAgo: 1, state: .canceled),
                 entry("one", hoursAgo: 1)],
            now: now, fileExists: { $0 != "/tmp/gone" })
        XCTAssertEqual(recent.map(\.fileName), ["one", "two", "day"])
    }

    /// 3.2.5: a row's progress bar advances as bytes arrive, kept rather
    /// than rebuilt.
    func testTheProgressBarAdvances() async throws {
        let (_, transfer) = await start("big.iso", expectedBytes: 100)
        let popover = makePopover()
        let row = try XCTUnwrap(popover.rows.first)
        XCTAssertEqual(row.progressBar.doubleValue, 0, accuracy: 0.001)
        try transfer.receive(40)
        await settle { row.progressBar.doubleValue > 0.39 }
        XCTAssertEqual(row.progressBar.doubleValue, 0.4, accuracy: 0.001)
        try transfer.receive(30)
        await settle { row.progressBar.doubleValue > 0.69 }
        XCTAssertEqual(row.progressBar.doubleValue, 0.7, accuracy: 0.001)
        XCTAssertTrue(popover.rows.first === row, "the same row moves")
        XCTAssertEqual(row.detailLabel.stringValue.hasSuffix("from example.com"), true)
    }

    /// 3.2.6: a download of unknown size gets an indeterminate bar.
    func testAnUnknownSizeIsIndeterminate() async throws {
        await start("stream.bin", expectedBytes: nil)
        let popover = makePopover()
        let row = try XCTUnwrap(popover.rows.first)
        XCTAssertTrue(row.progressBar.isIndeterminate)
        XCTAssertTrue(row.detailLabel.stringValue.contains("size unknown"))
    }

    /// 3.2.9, 3.2.10, 3.2.11: × cancels only its download, which leaves the
    /// popover and is recorded canceled.
    func testCancelLeavesThePopoverAndIsRecordedCanceled() async throws {
        let (firstID, _) = await start("one.zip")
        let (secondID, second) = await start("two.zip")
        let popover = makePopover()
        let row = try XCTUnwrap(popover.rows.first { $0.id == firstID })
        popover.cancelDownload(row.cancelButton)
        XCTAssertEqual(popover.rows.map(\.id), [secondID], "only the other is left")
        XCTAssertFalse(second.isCanceled)
        await manager.flushHistory()
        let saved = try await history.entry(id: firstID)
        XCTAssertEqual(saved?.state, .canceled)
        XCTAssertEqual(manager.entry(id: secondID)?.state, .running)
    }

    /// 3.2.12, 3.2.13: one that finishes, or fails, leaves the popover.
    func testFinishedAndFailedDownloadsLeave() async {
        let (_, finishing) = await start("one.zip")
        let (_, failing) = await start("two.zip")
        let popover = makePopover()
        XCTAssertEqual(popover.rows.count, 2)
        finishing.finish()
        XCTAssertEqual(popover.rows.map(\.nameLabel.stringValue), ["two.zip"])
        failing.fail()
        XCTAssertTrue(popover.rows.isEmpty)
    }

    /// 3.2.14: a download that starts while it shows gets a row.
    func testADownloadThatStartsWhileOpenGetsARow() async {
        let popover = makePopover()
        XCTAssertTrue(popover.rows.isEmpty)
        await start("late.zip")
        XCTAssertEqual(popover.rows.map(\.nameLabel.stringValue), ["late.zip"])
    }

    /// 3.2.16, 3.2.17: Show All Downloads calls the host's hook (ADWeb's
    /// Downloads window), each time it is pressed; with no hook it is
    /// disabled and does nothing.
    func testShowAllDownloadsCallsTheHostsHook() {
        let disabled = makePopover()
        XCTAssertFalse(disabled.showAllButton.isEnabled, "no host hook")
        disabled.showAllDownloads(nil)

        var shown = 0
        BrowserDownloadsPopover.showAllDownloads = { shown += 1 }
        let popover = makePopover()
        XCTAssertTrue(popover.showAllButton.isEnabled)
        popover.showAllDownloads(nil)
        popover.showAllDownloads(nil)
        XCTAssertEqual(shown, 2)
    }

    /// 3.2.20, 3.2.21: pressing the button while the popover shows closes
    /// it; a press after that opens it again, with the current rows.
    func testTheButtonTogglesThePopover() async throws {
        let window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 900, height: 600),
            styleMask: [.titled], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        defer { window.close() }
        let pane = makePane(recording: true)
        window.contentViewController = pane
        // Behind every other window: a popover needs its anchor on screen,
        // and ordering back never brings the test runner forward.
        window.orderBack(nil)
        window.layoutIfNeeded()
        pane.downloadsButtonClicked(nil)
        let popover = try XCTUnwrap(pane.downloadsPopover)
        await settle { popover.popover.isShown }
        XCTAssertTrue(popover.popover.isShown)
        pane.downloadsButtonClicked(nil)
        await settle { !popover.popover.isShown }
        XCTAssertFalse(popover.popover.isShown, "the second press closes it")
        await start("again.zip")
        pane.downloadsButtonClicked(nil)
        await settle { popover.popover.isShown }
        XCTAssertTrue(popover.popover.isShown, "the third opens it again")
        XCTAssertEqual(popover.rows.map(\.nameLabel.stringValue), ["again.zip"])
        popover.popover.close()
    }
}
