import XCTest
import AppKit
import AgenticDeveloperHubSDKCore
import AgenticDeveloperHubSDKDatabase
@testable import AgenticDeveloperHubSDKMacOS

/// The popover and the Downloads window together (contract
/// adbrowser-downloads, criteria 3.2(d) and 3.2(g)): `Show All Downloads`
/// opens or brings back the one window, and a download cancelled with × in
/// the popover becomes a Canceled card in the open window, in place.
///
/// The window lists through the shared manager, as in the app, so the
/// downloads here are the shared manager's; every test cancels what it
/// started. The case ids in each test's comment are the phase's `Cases:`
/// note.
@MainActor
final class BrowserDownloadsPopoverWindowTests: XCTestCase {

    private var directory: URL!
    private var store: BrowserDownloadsStore!
    private let manager = BrowserDownloadManager.shared

    override func setUp() async throws {
        directory = FileManager.default.temporaryDirectory
            .appendingPathComponent("BrowserDownloadsPopoverWindowTests-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        store = try BrowserDownloadsStore(path: directory.appendingPathComponent("History.db").path)
        BrowserDownloadsWindowController.store = store
        // What ADWeb sets (ADWebFeatures): the popover's button opens the window.
        BrowserDownloadsPopover.showAllDownloads = { BrowserDownloadsWindowController.show() }
    }

    override func tearDown() async throws {
        manager.cancelAll()
        await manager.flushHistory()
        BrowserDownloadsPopover.showAllDownloads = nil
        BrowserDownloadsWindowController.resetForTesting()
        BrowserDownloadsWindowController.store = nil
        store = nil
        try? FileManager.default.removeItem(at: directory)
    }

    // MARK: - Helpers

    private func start(_ name: String) async -> UUID {
        let transfer = FakeDownloadTransfer(url: "https://example.com/files/\(name)", expectedBytes: 100)
        let id = manager.adopt(transfer, history: store, destination: { [directory] name in
            directory!.appendingPathComponent(name)
        })
        await transfer.respond(suggestedFilename: name)
        return id
    }

    private func makePopover() -> BrowserDownloadsPopover {
        let popover = BrowserDownloadsPopover(manager: manager)
        popover.startObserving()
        return popover
    }

    private func settle(until condition: @escaping () -> Bool, timeout: TimeInterval = 5) async {
        let deadline = Date().addingTimeInterval(timeout)
        while !condition(), Date() < deadline {
            try? await Task.sleep(nanoseconds: 5_000_000)
        }
    }

    private func openWindow() throws -> (BrowserDownloadsWindowController, NSWindow) {
        makePopover().showAllDownloads(nil)
        let controller = try XCTUnwrap(BrowserDownloadsWindowController.existing)
        let window = try XCTUnwrap(controller.window)
        return (controller, window)
    }

    private func cards(_ controller: BrowserDownloadsWindowController, id: UUID) -> [BrowserDownloadEntry] {
        controller.content.rows.compactMap {
            if case .card(let entry) = $0, entry.id == id { return entry }
            return nil
        }
    }

    private func downloadWindows() -> [NSWindow] {
        NSApp.windows.filter { $0.accessibilityIdentifier() == "browser-downloads.window" && $0.isVisible }
    }

    private func pressCancel(_ id: UUID, in popover: BrowserDownloadsPopover) throws {
        let row = try XCTUnwrap(popover.rows.first { $0.id == id })
        popover.cancelDownload(row.cancelButton)
    }

    // MARK: - 3.2(d) Show All Downloads

    /// 3.2.16, 3.2.17, 3.2.18, 3.2.19: Show All Downloads opens the window
    /// when none is open, brings the same one back after it was closed or
    /// sent behind, never makes a second, and activates nothing.
    func testShowAllDownloadsOpensTheWindowAndBringsTheSameOneBack() throws {
        XCTAssertNil(BrowserDownloadsWindowController.existing, "no window before the press")
        let wasActive = NSApp.isActive
        let popover = makePopover()
        XCTAssertTrue(popover.showAllButton.isEnabled)
        popover.showAllDownloads(nil)
        let controller = try XCTUnwrap(BrowserDownloadsWindowController.existing)
        let window = try XCTUnwrap(controller.window)
        XCTAssertTrue(window.isVisible)
        XCTAssertFalse(popover.popover.isShown, "the press closes the popover")
        let number = window.windowNumber

        window.close()
        XCTAssertFalse(window.isVisible)
        makePopover().showAllDownloads(nil)
        XCTAssertTrue(BrowserDownloadsWindowController.existing === controller)
        XCTAssertTrue(controller.window === window)
        XCTAssertTrue(window.isVisible, "brought back after closing")

        window.orderBack(nil)
        makePopover().showAllDownloads(nil)
        XCTAssertTrue(BrowserDownloadsWindowController.existing === controller)
        XCTAssertTrue(window.isVisible, "brought back from behind")
        XCTAssertEqual(window.windowNumber, number)
        XCTAssertEqual(downloadWindows().count, 1, "never a second window")
        XCTAssertEqual(NSApp.isActive, wasActive, "showing the window activates nothing")
    }

    // MARK: - 3.2(g) A cancel reaches the open window

    /// 3.2.22, 3.2.23, 3.2.24, 3.2.26, 3.2.27: with the window open, a
    /// download started after it opened shows a running card; × in the
    /// popover turns that same card Canceled in the same window, with one
    /// card for it, matching what the store records.
    func testACancelInThePopoverTurnsTheOpenWindowsCardCanceled() async throws {
        let (controller, window) = try openWindow()
        let number = window.windowNumber
        let id = await start("late.zip")
        await settle { self.cards(controller, id: id).first?.state == .running }
        XCTAssertEqual(cards(controller, id: id).map(\.state), [.running], "a running card, without reopening")

        let popover = makePopover()
        try pressCancel(id, in: popover)
        await settle { self.cards(controller, id: id).first?.state == .canceled }

        XCTAssertEqual(cards(controller, id: id).map(\.state), [.canceled], "one card, now Canceled")
        XCTAssertTrue(BrowserDownloadsWindowController.existing === controller)
        XCTAssertTrue(controller.window === window)
        XCTAssertTrue(window.isVisible, "the window stayed open")
        XCTAssertEqual(window.windowNumber, number, "the same window throughout")
        XCTAssertEqual(downloadWindows().count, 1)
        controller.content.tableView.layoutSubtreeIfNeeded()
        let cell = try XCTUnwrap(controller.content.cardCell(id: id))
        XCTAssertEqual(cell.statusLabel.stringValue, "Canceled")
        XCTAssertTrue(cell.progressBar.isHidden, "no progress on a Canceled card")

        await manager.flushHistory()
        let stored = try await store.entry(id: id)
        XCTAssertEqual(stored?.state, .canceled, "the card matches the store")
        XCTAssertEqual(stored?.state, cards(controller, id: id).first?.state)
    }

    /// 3.2.25, 3.2.28: with several running and the window behind other
    /// windows, × turns only that download's card Canceled; the others stay
    /// running.
    func testCancellingOneOfSeveralChangesOnlyItsCardEvenBehindOtherWindows() async throws {
        let first = await start("one.zip")
        let second = await start("two.zip")
        let (controller, window) = try openWindow()
        await settle {
            self.cards(controller, id: first).first?.state == .running
                && self.cards(controller, id: second).first?.state == .running
        }
        window.orderBack(nil)

        let popover = makePopover()
        try pressCancel(first, in: popover)
        await settle { self.cards(controller, id: first).first?.state == .canceled }

        XCTAssertEqual(cards(controller, id: first).map(\.state), [.canceled])
        XCTAssertEqual(cards(controller, id: second).map(\.state), [.running], "the other keeps running")
        XCTAssertEqual(manager.entry(id: second)?.state, .running)
        XCTAssertEqual(popover.rows.map(\.id), [second])
        XCTAssertTrue(controller.window === window)
    }

    // MARK: - 3.3(d) after Cancel Downloads and Quit

    /// 3.3.12, 3.3.13, 3.3.14: what Cancel Downloads and Quit cancels
    /// (`cancelAll()`, then the history flushed before the store closes) is
    /// what the next launch's Downloads window lists: every one Canceled,
    /// none running or resumed. The next launch is a new store over the same
    /// file and a manager that knows no downloads.
    func testDownloadsCanceledAtQuitAreCanceledInTheNextLaunchsWindow() async throws {
        let first = await start("one.zip")
        let second = await start("two.zip")
        manager.cancelAll()
        await manager.flushHistory()
        store = nil

        let relaunched = try BrowserDownloadsStore(path: directory.appendingPathComponent("History.db").path)
        let model = BrowserDownloadsListModel(store: relaunched, manager: BrowserDownloadManager())
        await model.reload()
        XCTAssertEqual(model.entry(id: first)?.state, .canceled)
        XCTAssertEqual(model.entry(id: second)?.state, .canceled)
        XCTAssertFalse(model.entries.contains { $0.state == .running }, "nothing resumes")
    }
}
