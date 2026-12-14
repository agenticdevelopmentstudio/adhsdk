import XCTest
import AgenticDeveloperHubSDKDatabase
@testable import AgenticDeveloperHubSDKMacOS

/// The download manager (contract adbrowser-downloads, criteria 1.1 and
/// 1.2), over a fake download source: it owns each transfer until it ends,
/// reports progress to observers, cancels by id, and leaves no partial file.
@MainActor
final class BrowserDownloadManagerTests: XCTestCase {

    private var directory: URL!
    private var manager: BrowserDownloadManager!
    private var history: RecordingDownloadsStore!

    override func setUp() async throws {
        directory = FileManager.default.temporaryDirectory
            .appendingPathComponent("BrowserDownloadManagerTests-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        manager = BrowserDownloadManager()
        history = RecordingDownloadsStore()
    }

    override func tearDown() async throws {
        try? FileManager.default.removeItem(at: directory)
        manager = nil
    }

    private func destination(_ name: String) -> URL { directory.appendingPathComponent(name) }

    @discardableResult
    private func adopt(_ transfer: FakeDownloadTransfer, history: (any BrowserDownloadsStoring)? = nil,
                       onEnd: (@MainActor (BrowserDownloadEntry) -> Void)? = nil) -> UUID {
        manager.adopt(transfer, history: history ?? self.history, destination: { [directory] name in
            directory!.appendingPathComponent(name)
        }, onEnd: onEnd)
    }

    /// Progress arrives through KVO and hops to the main actor; this lets it.
    private func settle(until condition: @escaping () -> Bool, timeout: TimeInterval = 5) async {
        let deadline = Date().addingTimeInterval(timeout)
        while !condition(), Date() < deadline {
            try? await Task.sleep(nanoseconds: 5_000_000)
        }
    }

    // MARK: - 1.1 ownership

    func testNoDownloadMeansNoEntries() {
        XCTAssertTrue(manager.running.isEmpty)
        XCTAssertFalse(manager.hasRunningDownloads)
    }

    func testAnAdoptedDownloadRunsToItsEndAndIsThenReleased() async throws {
        weak var released: FakeDownloadTransfer?
        var ended: BrowserDownloadEntry?
        let id: UUID
        do {
            let transfer = FakeDownloadTransfer(expectedBytes: 10)
            released = transfer
            id = adopt(transfer, onEnd: { ended = $0 })
            XCTAssertEqual(manager.entry(id: id)?.state, .running)
            await transfer.respond()
            try transfer.receive(10)
            transfer.finish()
        }
        XCTAssertNil(manager.entry(id: id), "an ended download is no longer running")
        XCTAssertNil(released, "the manager lets the transfer go once it ends")
        XCTAssertEqual(ended?.state, .finished)
        XCTAssertEqual(ended?.receivedBytes, 10)
        XCTAssertTrue(FileManager.default.fileExists(atPath: destination("archive.zip").path))
    }

    /// The manager, not whoever handed it the transfer, holds it: once the
    /// caller drops every reference, the download still finishes.
    func testTheManagerAloneKeepsTheTransferAlive() async throws {
        let id = adopt(FakeDownloadTransfer())
        weak let held = manager.transferForTesting(id: id) as? FakeDownloadTransfer
        XCTAssertNotNil(held, "held by the manager with no other reference")
        await held?.respond()
        held?.finish()
        XCTAssertNil(manager.entry(id: id))
    }

    func testSeveralDownloadsRunIndependently() async throws {
        let first = FakeDownloadTransfer(url: "https://a.example/one.zip")
        let second = FakeDownloadTransfer(url: "https://b.example/two.zip")
        let firstID = adopt(first)
        let secondID = adopt(second)
        XCTAssertEqual(manager.running.map(\.id), [firstID, secondID])
        await first.respond(suggestedFilename: "one.zip")
        await second.respond(suggestedFilename: "two.zip")
        first.finish()
        XCTAssertEqual(manager.running.map(\.id), [secondID], "the second runs on")
        second.fail()
        XCTAssertTrue(manager.running.isEmpty)
    }

    func testAFailedDownloadEndsFailedAndLeavesNoPartialFile() async throws {
        let transfer = FakeDownloadTransfer()
        var ended: BrowserDownloadEntry?
        adopt(transfer, onEnd: { ended = $0 })
        let urlAnswer = await transfer.respond()
        let url = try XCTUnwrap(urlAnswer)
        try transfer.receive(5)
        transfer.fail()
        XCTAssertEqual(ended?.state, .failed)
        XCTAssertFalse(FileManager.default.fileExists(atPath: url.path))
    }

    func testARefusedDestinationEndsCanceled() async {
        let transfer = FakeDownloadTransfer()
        var ended: BrowserDownloadEntry?
        manager.adopt(transfer, history: history, destination: { _ in nil }, onEnd: { ended = $0 })
        let url = await transfer.respond()
        XCTAssertNil(url)
        XCTAssertEqual(ended?.state, .canceled)
        XCTAssertTrue(manager.running.isEmpty)
    }

    // MARK: - 1.2 progress

    func testProgressAdvancesAndObserversHearIt() async throws {
        let transfer = FakeDownloadTransfer(expectedBytes: 100)
        var heard: [Int64] = []
        let observation = manager.addObserver { heard.append($0.receivedBytes) }
        let id = adopt(transfer)
        await transfer.respond()
        try transfer.receive(30)
        await settle { self.manager.entry(id: id)?.receivedBytes == 30 }
        try transfer.receive(30)
        await settle { self.manager.entry(id: id)?.receivedBytes == 60 }
        let entry = try XCTUnwrap(manager.entry(id: id))
        XCTAssertEqual(entry.expectedBytes, 100, "the announced size")
        XCTAssertEqual(entry.fractionCompleted ?? -1, 0.6, accuracy: 0.0001)
        XCTAssertFalse(entry.isIndeterminate)
        XCTAssertTrue(heard.contains(30) && heard.contains(60), "\(heard)")
        observation.cancel()
    }

    func testAnUnknownSizeIsIndeterminate() async throws {
        let transfer = FakeDownloadTransfer(expectedBytes: nil)
        let id = adopt(transfer)
        await transfer.respond()
        try transfer.receive(12)
        await settle { self.manager.entry(id: id)?.receivedBytes == 12 }
        let entry = try XCTUnwrap(manager.entry(id: id))
        XCTAssertNil(entry.expectedBytes)
        XCTAssertNil(entry.fractionCompleted)
        XCTAssertTrue(entry.isIndeterminate)
    }

    func testSeveralObserversAllHearAndARemovedOneHearsNoMore() async throws {
        var first = 0
        var second = 0
        let firstObservation = manager.addObserver { _ in first += 1 }
        let secondObservation = manager.addObserver { _ in second += 1 }
        adopt(FakeDownloadTransfer())
        XCTAssertEqual(first, 1)
        XCTAssertEqual(second, 1)
        secondObservation.cancel()
        adopt(FakeDownloadTransfer())
        XCTAssertEqual(first, 2)
        XCTAssertEqual(second, 1, "a removed observer hears nothing more")
        firstObservation.cancel()
    }

    func testDownloadsRunWithNoObserver() async throws {
        let transfer = FakeDownloadTransfer()
        let id = adopt(transfer)
        await transfer.respond()
        try transfer.receive(3)
        transfer.finish()
        XCTAssertNil(manager.entry(id: id))
    }

    func testEachDownloadReportsProgressUnderItsOwnID() async throws {
        let first = FakeDownloadTransfer(expectedBytes: 10)
        let second = FakeDownloadTransfer(expectedBytes: 20)
        let firstID = adopt(first)
        let secondID = adopt(second)
        await first.respond(suggestedFilename: "1.bin")
        await second.respond(suggestedFilename: "2.bin")
        try first.receive(4)
        try second.receive(9)
        await settle {
            self.manager.entry(id: firstID)?.receivedBytes == 4 && self.manager.entry(id: secondID)?.receivedBytes == 9
        }
        XCTAssertEqual(manager.entry(id: firstID)?.receivedBytes, 4)
        XCTAssertEqual(manager.entry(id: secondID)?.receivedBytes, 9)
    }

    // MARK: - 1.2 cancel

    func testCancelByIDStopsThatDownloadOnly() async throws {
        let kept = FakeDownloadTransfer(url: "https://a.example/keep.zip")
        let canceled = FakeDownloadTransfer(url: "https://a.example/stop.zip")
        let keptID = adopt(kept)
        var ended: BrowserDownloadEntry?
        let canceledID = adopt(canceled, onEnd: { ended = $0 })
        await kept.respond(suggestedFilename: "keep.zip")
        await canceled.respond(suggestedFilename: "stop.zip")
        manager.cancel(id: canceledID)
        XCTAssertTrue(canceled.isCanceled)
        XCTAssertFalse(kept.isCanceled)
        XCTAssertEqual(ended?.state, .canceled, "the cancelled failure the engine reports is ignored")
        XCTAssertEqual(manager.running.map(\.id), [keptID])
        kept.finish()
        XCTAssertTrue(FileManager.default.fileExists(atPath: destination("keep.zip").path))
    }

    func testACanceledDownloadLeavesNoPartialFile() async throws {
        let transfer = FakeDownloadTransfer(expectedBytes: 1_000)
        let id = adopt(transfer)
        let urlAnswer = await transfer.respond()
        let url = try XCTUnwrap(urlAnswer)
        try transfer.receive(400)
        XCTAssertTrue(FileManager.default.fileExists(atPath: url.path), "precondition: a partial file")
        manager.cancel(id: id)
        XCTAssertFalse(FileManager.default.fileExists(atPath: url.path))
    }

    func testCancelOfAnUnknownIDDoesNothing() {
        let transfer = FakeDownloadTransfer()
        adopt(transfer)
        manager.cancel(id: UUID())
        XCTAssertFalse(transfer.isCanceled)
        XCTAssertEqual(manager.running.count, 1)
    }

    func testCancelOfAFinishedDownloadKeepsItsStateAndFile() async throws {
        let transfer = FakeDownloadTransfer()
        var ends: [BrowserDownloadState] = []
        let id = adopt(transfer, onEnd: { ends.append($0.state) })
        let urlAnswer = await transfer.respond()
        let url = try XCTUnwrap(urlAnswer)
        try transfer.receive(8)
        transfer.finish()
        manager.cancel(id: id)
        manager.cancel(id: id)
        XCTAssertEqual(ends, [.finished])
        XCTAssertFalse(transfer.isCanceled)
        XCTAssertTrue(FileManager.default.fileExists(atPath: url.path))
    }

    func testCancelingTwiceIsANoOp() async {
        let transfer = FakeDownloadTransfer()
        var ends = 0
        let id = adopt(transfer, onEnd: { _ in ends += 1 })
        await transfer.respond()
        manager.cancel(id: id)
        manager.cancel(id: id)
        XCTAssertEqual(ends, 1)
    }

    // MARK: - History

    func testTheHistoryHearsTheStartTheDestinationAndTheEnd() async throws {
        let transfer = FakeDownloadTransfer(url: "https://example.com/report.pdf")
        let id = adopt(transfer)
        let urlAnswer = await transfer.respond(suggestedFilename: "report.pdf")
        let url = try XCTUnwrap(urlAnswer)
        transfer.finish()
        await manager.flushHistory()
        let saves = history.saves.filter { $0.id == id }
        XCTAssertEqual(saves.first?.state, .running)
        XCTAssertNil(saves.first?.endedAt)
        let last = try XCTUnwrap(saves.last)
        XCTAssertEqual(last.state, .finished)
        XCTAssertEqual(last.destinationPath, url.path)
        XCTAssertEqual(last.fileName, "report.pdf")
        XCTAssertEqual(last.sourceURL?.absoluteString, "https://example.com/report.pdf")
        XCTAssertNotNil(last.endedAt)
    }

    func testCanceledAndFailedDownloadsAreRecordedSo() async throws {
        let canceled = FakeDownloadTransfer()
        let failed = FakeDownloadTransfer()
        let canceledID = adopt(canceled)
        let failedID = adopt(failed)
        await canceled.respond(suggestedFilename: "c.zip")
        await failed.respond(suggestedFilename: "f.zip")
        manager.cancel(id: canceledID)
        failed.fail()
        await manager.flushHistory()
        let stored = try await history.entry(id: canceledID)
        XCTAssertEqual(stored?.state, .canceled)
        let storedFailed = try await history.entry(id: failedID)
        XCTAssertEqual(storedFailed?.state, .failed)
    }

    func testNoHistoryRecordsNothingAndTheDownloadStillRuns() async throws {
        let transfer = FakeDownloadTransfer()
        let id = manager.adopt(transfer, history: nil, destination: { [directory] name in
            directory!.appendingPathComponent(name)
        })
        await transfer.respond()
        transfer.finish()
        await manager.flushHistory()
        XCTAssertTrue(history.saves.isEmpty)
        XCTAssertNil(manager.entry(id: id))
        XCTAssertTrue(FileManager.default.fileExists(atPath: destination("archive.zip").path))
    }

    /// The real store, end to end: one row, finished, with its destination.
    func testTheRealStoreHoldsOneFinishedRow() async throws {
        let store = try BrowserDownloadsStore(path: directory.appendingPathComponent("ADWeb.db").path)
        let transfer = FakeDownloadTransfer()
        let id = adopt(transfer, history: store)
        let urlAnswer = await transfer.respond()
        let url = try XCTUnwrap(urlAnswer)
        try transfer.receive(4)
        transfer.finish()
        await manager.flushHistory()
        XCTAssertEqual(try store.count(), 1)
        let stored = try await store.entry(id: id)
        let row = try XCTUnwrap(stored)
        XCTAssertEqual(row.state, .finished)
        XCTAssertEqual(row.destinationPath, url.path)
        XCTAssertEqual(row.receivedBytes, 4)
    }

    // MARK: - Replacing a file the user chose (review finding f9)

    /// The user's existing `archive.zip`, which the save sheet agreed to
    /// replace, holding `original`.
    private func existingFile(_ original: String = "the user's file") throws -> URL {
        let url = destination("archive.zip")
        try Data(original.utf8).write(to: url)
        return url
    }

    /// The folder's files, so a temporary sibling left behind shows.
    private func folderContents() throws -> [String] {
        try FileManager.default.contentsOfDirectory(atPath: directory.path).sorted()
    }

    func testAnExistingFileIsKeptWhenTheDownloadReplacingItFails() async throws {
        let existing = try existingFile()
        let transfer = FakeDownloadTransfer()
        var ended: BrowserDownloadEntry?
        adopt(transfer, onEnd: { ended = $0 })
        let writingAnswer = await transfer.respond()
        let writing = try XCTUnwrap(writingAnswer)
        XCTAssertNotEqual(writing.path, existing.path, "the engine writes beside the user's file")
        XCTAssertEqual(writing.deletingLastPathComponent().path, existing.deletingLastPathComponent().path)
        try transfer.receive(5)
        transfer.fail()
        XCTAssertEqual(ended?.state, .failed)
        XCTAssertEqual(ended?.destinationPath, existing.path, "the entry names the user's chosen file")
        XCTAssertEqual(try String(contentsOf: existing, encoding: .utf8), "the user's file")
        XCTAssertEqual(try folderContents(), ["archive.zip"], "the temporary file is removed")
    }

    func testAnExistingFileIsKeptWhenTheDownloadReplacingItIsCanceled() async throws {
        let existing = try existingFile()
        let transfer = FakeDownloadTransfer(expectedBytes: 1_000)
        var ended: BrowserDownloadEntry?
        let id = adopt(transfer, onEnd: { ended = $0 })
        let writingAnswer = await transfer.respond()
        let writing = try XCTUnwrap(writingAnswer)
        try transfer.receive(400)
        XCTAssertTrue(FileManager.default.fileExists(atPath: writing.path), "precondition: a partial file")
        manager.cancel(id: id)
        XCTAssertEqual(ended?.state, .canceled)
        XCTAssertEqual(try String(contentsOf: existing, encoding: .utf8), "the user's file")
        XCTAssertEqual(try folderContents(), ["archive.zip"], "the temporary file is removed")
    }

    func testAnExistingFileIsReplacedOnlyWhenTheDownloadFinishes() async throws {
        let existing = try existingFile("old")
        let transfer = FakeDownloadTransfer(expectedBytes: 6)
        var ended: BrowserDownloadEntry?
        adopt(transfer, onEnd: { ended = $0 })
        await transfer.respond()
        try transfer.receive(6)
        XCTAssertEqual(try String(contentsOf: existing, encoding: .utf8), "old", "kept while it runs")
        transfer.finish()
        XCTAssertEqual(ended?.state, .finished)
        XCTAssertEqual(ended?.destinationPath, existing.path)
        XCTAssertEqual(ended?.receivedBytes, 6, "the size is the final file's, read after the move")
        XCTAssertEqual(try Data(contentsOf: existing), Data(repeating: 0x2A, count: 6))
        XCTAssertEqual(try folderContents(), ["archive.zip"], "the temporary file is gone")
    }

    func testAFreshDestinationIsWrittenInPlace() async throws {
        let transfer = FakeDownloadTransfer()
        adopt(transfer)
        let writing = await transfer.respond()
        XCTAssertEqual(writing?.path, destination("archive.zip").path)
    }
}
