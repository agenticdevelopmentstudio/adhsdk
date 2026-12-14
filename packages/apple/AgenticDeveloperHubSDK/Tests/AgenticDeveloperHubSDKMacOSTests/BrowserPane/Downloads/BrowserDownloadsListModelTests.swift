import XCTest
import AgenticDeveloperHubSDKDatabase
@testable import AgenticDeveloperHubSDKMacOS

/// The Downloads window's list (contract adbrowser-downloads 2.2, 2.4, 2.5,
/// 2.6), over a real history file and a download manager driven by fake
/// transfers: the filter, Clear all, Remove, and running downloads that
/// change in place.
@MainActor
final class BrowserDownloadsListModelTests: XCTestCase {

    private var directory: URL!
    private var store: BrowserDownloadsStore!
    private var manager: BrowserDownloadManager!
    private var model: BrowserDownloadsListModel!

    override func setUp() async throws {
        directory = FileManager.default.temporaryDirectory
            .appendingPathComponent("BrowserDownloadsListModelTests-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        store = try BrowserDownloadsStore(path: directory.appendingPathComponent("History.db").path)
        manager = BrowserDownloadManager()
        model = BrowserDownloadsListModel(store: store, manager: manager)
    }

    override func tearDown() async throws {
        model = nil
        manager = nil
        store = nil
        try? FileManager.default.removeItem(at: directory)
    }

    @discardableResult
    private func seed(
        _ name: String, url: String? = nil, state: BrowserDownloadState = .finished,
        minutesAgo: Double = 0, writeFile: Bool = false
    ) throws -> BrowserDownloadEntry {
        let path = directory.appendingPathComponent(name).path
        if writeFile { FileManager.default.createFile(atPath: path, contents: Data("x".utf8)) }
        let entry = BrowserDownloadEntry(
            fileName: name, destinationPath: path, sourceURL: url.flatMap(URL.init(string:)),
            startedAt: Date().addingTimeInterval(-minutesAgo * 60), state: state)
        try store.save(entry)
        return entry
    }

    private func names() -> [String] { model.entries.map(\.fileName) }

    private func settle(until condition: @escaping () -> Bool, timeout: TimeInterval = 5) async {
        let deadline = Date().addingTimeInterval(timeout)
        while !condition(), Date() < deadline {
            try? await Task.sleep(nanoseconds: 5_000_000)
        }
    }

    // MARK: - 3.3(d) the store never waits on the main thread

    /// 3.3(d): a history write committed off the main thread returns while
    /// the main thread is held (as it is inside a quit), with a window's
    /// list observing the store: the observer never makes the write wait for
    /// the main thread. Observed with `queue: .main`, the save blocked in
    /// `-[NSOperation waitUntilFinished]` and this wait timed out.
    func testAHistoryWriteNeverWaitsForTheMainThread() throws {
        let store: BrowserDownloadsStore = self.store
        let written = DispatchSemaphore(value: 0)
        DispatchQueue.global(qos: .utility).async {
            try? store.save(BrowserDownloadEntry(
                fileName: "late.zip", destinationPath: nil, sourceURL: nil, startedAt: Date(), state: .canceled))
            written.signal()
        }
        // The main thread is held here and runs nothing until the write returns.
        XCTAssertEqual(written.wait(timeout: .now() + 3), .success,
                       "the store's write waited on the held main thread")
    }

    /// The write above still reaches the list once the main thread is free.
    func testAHistoryWriteOffTheMainThreadStillReloadsTheList() async throws {
        await model.reload()
        let store: BrowserDownloadsStore = self.store
        DispatchQueue.global(qos: .utility).async {
            try? store.save(BrowserDownloadEntry(
                fileName: "late.zip", destinationPath: nil, sourceURL: nil, startedAt: Date(), state: .canceled))
        }
        await settle(until: { [unowned self] in names() == ["late.zip"] })
        XCTAssertEqual(names(), ["late.zip"])
    }

    // MARK: - 2.2 filter

    func testTheFullHistoryNewestFirst() async throws {
        try seed("old.zip", minutesAgo: 30)
        try seed("new.zip", minutesAgo: 1)
        await model.reload()
        XCTAssertEqual(names(), ["new.zip", "old.zip"])
    }

    // 2.2.4, 2.2.5, 2.2.7, 2.2.8, 2.2.9, 2.2.10
    func testTypingNarrowsByNameOrAddressAndClearingRestoresTheList() async throws {
        try seed("Report.pdf", url: "https://a.example.com/r", minutesAgo: 3)
        try seed("photo.png", url: "https://cdn.example.org/report-images/p", minutesAgo: 2)
        try seed("notes.txt", url: "https://b.example.net/n", minutesAgo: 1)
        await model.reload()
        XCTAssertEqual(names().count, 3)

        model.filter = "report"
        await model.reload()
        XCTAssertEqual(names(), ["photo.png", "Report.pdf"], "by name, ignoring case, and by address")

        model.filter = "notes"
        await model.reload()
        XCTAssertEqual(names(), ["notes.txt"])

        model.filter = "nothing-matches"
        await model.reload()
        XCTAssertTrue(names().isEmpty)

        model.filter = ""
        await model.reload()
        XCTAssertEqual(names(), ["notes.txt", "photo.png", "Report.pdf"])
    }

    func testFilteredSectionsHoldOnlyTheMatches() async throws {
        try seed("today.zip", minutesAgo: 1)
        let earlier = BrowserDownloadEntry(
            fileName: "older.zip", sourceURL: nil, startedAt: Date().addingTimeInterval(-3 * 86_400), state: .finished)
        try await store.save(earlier)
        model.filter = "today"
        await model.reload()
        XCTAssertEqual(model.sections.map(\.title), ["Today"])
    }

    // MARK: - 2.2 Clear all

    // 2.2.11–2.2.15
    func testClearAllDropsEveryEndedEntryLeavesTheRunningOnesAndTheFiles() async throws {
        let finished = try seed("done.zip", minutesAgo: 4, writeFile: true)
        try seed("stopped.zip", state: .canceled, minutesAgo: 3)
        try seed("broken.zip", state: .failed, minutesAgo: 2)
        let running = BrowserDownloadEntry(fileName: "going.zip", sourceURL: nil, state: .running)
        try await store.save(running)
        await model.reload()
        XCTAssertEqual(names().count, 4)

        await model.clearAll()
        XCTAssertEqual(names(), ["going.zip"])
        XCTAssertTrue(FileManager.default.fileExists(atPath: finished.destinationPath!), "the file stays")
    }

    // 2.2.16
    func testClearAllOnAnEmptyHistoryIsHarmless() async {
        await model.clearAll()
        XCTAssertTrue(names().isEmpty)
    }

    // 2.2.17
    func testClearAllWithOnlyRunningEntriesChangesNothing() async throws {
        try await store.save(BrowserDownloadEntry(fileName: "a.zip", sourceURL: nil, state: .running))
        try await store.save(BrowserDownloadEntry(fileName: "b.zip", sourceURL: nil, state: .running))
        await model.reload()
        await model.clearAll()
        XCTAssertEqual(Set(names()), ["a.zip", "b.zip"])
    }

    // 2.2.18, 2.2.20
    func testClearAllWhileFilteredStillClearsAndStaysClearedForANewList() async throws {
        try seed("a.zip", minutesAgo: 2)
        try seed("b.zip", minutesAgo: 1)
        model.filter = "a"
        await model.reload()
        await model.clearAll()
        let reopened = BrowserDownloadsListModel(store: store, manager: manager)
        await reopened.reload()
        XCTAssertTrue(reopened.entries.isEmpty)
    }

    // MARK: - 2.4 / 2.5 remove

    // 2.4.9, 2.4.10, 2.4.16, 2.5.11
    func testRemoveDropsOneEntryAndLeavesItsFile() async throws {
        let kept = try seed("keep.zip", minutesAgo: 2)
        let gone = try seed("gone.zip", minutesAgo: 1, writeFile: true)
        let canceled = try seed("canceled.zip", state: .canceled, minutesAgo: 3)
        await model.reload()
        await model.remove(id: gone.id)
        await model.remove(id: canceled.id)
        XCTAssertEqual(model.entries.map(\.id), [kept.id])
        XCTAssertTrue(FileManager.default.fileExists(atPath: gone.destinationPath!))
        let reopened = BrowserDownloadsListModel(store: store, manager: manager)
        await reopened.reload()
        XCTAssertEqual(reopened.entries.map(\.id), [kept.id])
    }

    // MARK: - Review f8: a stale running entry

    /// Saves a running entry as another process would, through a second
    /// store over the same file whose owner is `pid`.
    private func saveRunning(_ name: String, ownedBy pid: Int32) throws -> BrowserDownloadEntry {
        let other = try BrowserDownloadsStore(
            database: BoundedDatabase(path: store.databasePath), ownerPID: pid, isLiveAppCopy: { _ in true })
        let entry = BrowserDownloadEntry(fileName: name, sourceURL: URL(string: "https://example.com/\(name)"))
        try other.save(entry)
        return entry
    }

    /// Review f8: a running entry no manager here runs, whose owner is not a
    /// live copy of the app, is listed failed (so its card offers Remove),
    /// and Remove drops it; one a live copy owns is still listed running.
    func testAStaleRunningEntryIsListedFailedAndCanBeRemoved() async throws {
        let stale = try saveRunning("orphan.zip", ownedBy: 4_242)
        let live = try saveRunning("other-copy.zip", ownedBy: 5_353)
        let model = BrowserDownloadsListModel(
            store: store, manager: manager, isLiveAppCopy: { $0 == 5_353 })
        await model.reload()

        XCTAssertEqual(model.entry(id: stale.id)?.state, .failed, "running nowhere")
        XCTAssertEqual(model.entry(id: live.id)?.state, .running, "another copy's, left to it")
        let card = BrowserDownloadCardContent(entry: try XCTUnwrap(model.entry(id: stale.id)))
        XCTAssertTrue(card.buttons.contains(.remove), "its card offers Remove")
        XCTAssertFalse(card.buttons.contains(.cancel), "not a Cancel nothing would answer")

        await model.remove(id: stale.id)
        XCTAssertNil(model.entry(id: stale.id))
        let removed = try await store.entry(id: stale.id)
        XCTAssertNil(removed, "gone from the history")
        XCTAssertNotNil(model.entry(id: live.id))
    }

    /// Review f8: Clear all drops a stale running entry with the ended ones,
    /// as it is listed failed, and leaves another live copy's running one.
    func testClearAllDropsAStaleRunningEntry() async throws {
        let stale = try saveRunning("orphan.zip", ownedBy: 4_242)
        let live = try saveRunning("other-copy.zip", ownedBy: 5_353)
        let model = BrowserDownloadsListModel(
            store: store, manager: manager, isLiveAppCopy: { $0 == 5_353 })
        await model.reload()
        await model.clearAll()
        let cleared = try await store.entry(id: stale.id)
        XCTAssertNil(cleared)
        XCTAssertEqual(model.entries.map(\.id), [live.id])
    }

    // MARK: - 2.6 live

    private func adopt(_ transfer: FakeDownloadTransfer) -> UUID {
        manager.adopt(transfer, history: store, destination: { [directory] name in
            directory!.appendingPathComponent(name)
        })
    }

    // 2.6.1, 2.6.2, 2.6.3, 2.6.4, 2.6.7
    func testADownloadStartedWhileTheListIsOpenShowsItsProgressThenFinishes() async throws {
        await model.reload()
        var changes: [BrowserDownloadEntry] = []
        model.onEntryChange = { changes.append($0) }

        let transfer = FakeDownloadTransfer(url: "https://example.com/big.bin", expectedBytes: 100)
        let id = adopt(transfer)
        await transfer.respond(suggestedFilename: "big.bin")
        await settle { self.model.entry(id: id)?.destinationPath != nil }
        XCTAssertEqual(model.entry(id: id)?.state, .running, "appears without reopening")

        try transfer.receive(40)
        await settle { self.model.entry(id: id)?.receivedBytes == 40 }
        XCTAssertEqual(model.entry(id: id)?.receivedBytes, 40)
        XCTAssertEqual(model.entry(id: id)?.fractionCompleted, 0.4)
        XCTAssertTrue(changes.contains { $0.id == id && $0.receivedBytes == 40 }, "updated in place")

        try transfer.receive(60)
        transfer.finish()
        await settle { self.model.entry(id: id)?.state == .finished }
        XCTAssertEqual(model.entry(id: id)?.state, .finished)
    }

    // 2.6.5: the popover's cancel is the manager's `cancel(id:)`.
    func testACanceledDownloadBecomesACanceledEntry() async throws {
        await model.reload()
        let transfer = FakeDownloadTransfer(expectedBytes: 100)
        let id = adopt(transfer)
        await transfer.respond()
        await settle { self.model.entry(id: id) != nil }
        manager.cancel(id: id)
        await settle { self.model.entry(id: id)?.state == .canceled }
        XCTAssertEqual(model.entry(id: id)?.state, .canceled)
    }

    // 2.6.6
    func testAFailedDownloadBecomesAFailedEntry() async throws {
        await model.reload()
        let transfer = FakeDownloadTransfer()
        let id = adopt(transfer)
        await transfer.respond()
        await settle { self.model.entry(id: id) != nil }
        transfer.fail()
        await settle { self.model.entry(id: id)?.state == .failed }
        XCTAssertEqual(model.entry(id: id)?.state, .failed)
    }

    // 2.6.8
    func testSeveralRunningDownloadsEachKeepTheirOwnProgress() async throws {
        await model.reload()
        let first = FakeDownloadTransfer(url: "https://example.com/one.bin", expectedBytes: 10)
        let second = FakeDownloadTransfer(url: "https://example.com/two.bin", expectedBytes: 10)
        let firstID = adopt(first)
        let secondID = adopt(second)
        await first.respond(suggestedFilename: "one.bin")
        await second.respond(suggestedFilename: "two.bin")
        await settle { self.model.entry(id: firstID) != nil && self.model.entry(id: secondID) != nil }
        try first.receive(3)
        try second.receive(7)
        await settle {
            self.model.entry(id: firstID)?.receivedBytes == 3 && self.model.entry(id: secondID)?.receivedBytes == 7
        }
        XCTAssertEqual(model.entry(id: firstID)?.receivedBytes, 3)
        XCTAssertEqual(model.entry(id: secondID)?.receivedBytes, 7)
    }
}
