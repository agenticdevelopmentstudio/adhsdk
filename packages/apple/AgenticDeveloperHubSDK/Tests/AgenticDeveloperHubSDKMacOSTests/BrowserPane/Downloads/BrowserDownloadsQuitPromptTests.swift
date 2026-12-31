import XCTest
import AppKit
import AgenticDeveloperHubSDKDatabase
@testable import AgenticDeveloperHubSDKMacOS

/// The quit prompt (contract adbrowser-downloads, criterion 3.3): no alert
/// with nothing running; with downloads running one alert, whose Finish
/// Downloading keeps them and the app, and whose Cancel Downloads and Quit
/// cancels and records them and quits again. The test answers the alert in
/// place of a person (the prompt's presenter seam).
@MainActor
final class BrowserDownloadsQuitPromptTests: XCTestCase {

    private var directory: URL!
    private var manager: BrowserDownloadManager!
    private var history: RecordingDownloadsStore!
    /// Every alert the prompt showed, and the answer to give it.
    private var shown: [NSAlert] = []
    private var answer: (@MainActor (BrowserDownloadsQuitPrompt.Choice) -> Void)?

    override func setUp() async throws {
        directory = FileManager.default.temporaryDirectory
            .appendingPathComponent("BrowserDownloadsQuitPromptTests-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        manager = BrowserDownloadManager()
        history = RecordingDownloadsStore()
        shown = []
        answer = nil
    }

    override func tearDown() async throws {
        try? FileManager.default.removeItem(at: directory)
    }

    private func makePrompt() -> BrowserDownloadsQuitPrompt {
        BrowserDownloadsQuitPrompt(manager: manager) { [unowned self] alert, choose in
            shown.append(alert)
            answer = choose
        }
    }

    @discardableResult
    private func start(_ name: String) async -> (UUID, FakeDownloadTransfer) {
        let transfer = FakeDownloadTransfer(url: "https://example.com/\(name)", expectedBytes: 10)
        let id = manager.adopt(transfer, history: history, destination: { [directory] name in
            directory!.appendingPathComponent(name)
        })
        await transfer.respond(suggestedFilename: name)
        return (id, transfer)
    }

    /// Waits until the run loop has turned past everything the prompt has
    /// scheduled: the retry is a run-loop block, and those run in order, so a
    /// marker queued behind it the same way runs after it, however loaded the
    /// machine is. Then drains the main queue.
    private func turnRunLoop() async {
        let turned = expectation(description: "the run loop turned")
        BrowserDownloadsQuitPrompt.onTheNextRunLoopTurn { turned.fulfill() }
        await fulfillment(of: [turned], timeout: 10)
        await drainMainQueue()
    }

    /// 3.3.1, 3.3.2: nothing running: no alert, the quit goes on.
    func testNoDownloadRunningQuitsWithNoAlert() {
        let prompt = makePrompt()
        XCTAssertFalse(prompt.holdsQuit(retry: { XCTFail("no retry") }))
        XCTAssertTrue(shown.isEmpty)
    }

    /// 3.3.3: every download already ended: no alert.
    func testEndedDownloadsDoNotAsk() async throws {
        let (_, finished) = await start("a.zip")
        try finished.receive(10)
        finished.finish()
        let (canceled, _) = await start("b.zip")
        manager.cancel(id: canceled)
        XCTAssertFalse(makePrompt().holdsQuit(retry: {}))
        XCTAssertTrue(shown.isEmpty)
    }

    /// 3.3.4, 3.3.6, 3.3.15, 3.3.16: one running download: the alert, with
    /// exactly the two buttons, each with an identifier and a label.
    func testARunningDownloadShowsTheAlert() async throws {
        await start("Install.dmg")
        let prompt = makePrompt()
        XCTAssertTrue(prompt.holdsQuit(retry: {}))
        let alert = try XCTUnwrap(shown.first)
        XCTAssertEqual(alert.buttons.map(\.title), ["Finish Downloading", "Cancel Downloads and Quit"])
        XCTAssertEqual(alert.buttons.map { $0.accessibilityIdentifier() },
                       ["alert.finish-downloading", "alert.cancel-downloads-and-quit"])
        XCTAssertEqual(alert.buttons.map { $0.accessibilityLabel() },
                       ["Finish Downloading", "Cancel Downloads and Quit"])
        XCTAssertEqual(alert.buttons.first?.keyEquivalent, "\r", "Finish Downloading is the default")
        XCTAssertEqual(alert.messageText, "A download is still running.")
        XCTAssertEqual(alert.informativeText, "If you quit now, \u{201C}Install.dmg\u{201D} will be canceled.")
    }

    /// 3.3.5, 3.3.10: several running: one alert; a second quit while it
    /// shows adds none; once answered, a later quit asks again.
    func testSeveralRunningShowOneAlert() async throws {
        await start("one.zip")
        await start("two.zip")
        await start("three.zip")
        let prompt = makePrompt()
        XCTAssertTrue(prompt.holdsQuit(retry: {}))
        XCTAssertTrue(prompt.holdsQuit(retry: {}), "held while the alert shows")
        XCTAssertEqual(shown.count, 1)
        XCTAssertEqual(shown.first?.messageText, "3 downloads are still running.")
        XCTAssertEqual(shown.first?.informativeText,
                       "If you quit now, \u{201C}one.zip\u{201D} and 2 other downloads will be canceled.")
        try XCTUnwrap(answer)(.finishDownloading)
        XCTAssertTrue(prompt.holdsQuit(retry: {}))
        XCTAssertEqual(shown.count, 2, "asks again")
    }

    /// 3.3.7, 3.3.8, 3.3.9: Finish Downloading: nothing is canceled, no quit
    /// follows, the download finishes, and still nothing quits.
    func testFinishDownloadingKeepsTheAppAndTheDownload() async throws {
        let (id, transfer) = await start("big.iso")
        let prompt = makePrompt()
        var retries = 0
        XCTAssertTrue(prompt.holdsQuit(retry: { retries += 1 }))
        try XCTUnwrap(answer)(.finishDownloading)
        await turnRunLoop()
        XCTAssertEqual(retries, 0, "the quit is canceled, not deferred")
        XCTAssertFalse(transfer.isCanceled)
        XCTAssertEqual(manager.entry(id: id)?.state, .running)
        try transfer.receive(10)
        transfer.finish()
        await turnRunLoop()
        XCTAssertEqual(retries, 0, "no quit once the download ends")
        await manager.flushHistory()
        let saved = try await history.entry(id: id)
        XCTAssertEqual(saved?.state, .finished)
    }

    /// 3.3.11, 3.3.12, 3.3.14: Cancel Downloads and Quit cancels every
    /// running download, records each canceled, and quits again once, which
    /// then finds nothing to ask about.
    func testCancelDownloadsAndQuitCancelsRecordsAndQuits() async throws {
        let (first, one) = await start("one.zip")
        let (second, two) = await start("two.zip")
        let prompt = makePrompt()
        var retries = 0
        XCTAssertTrue(prompt.holdsQuit(retry: { retries += 1 }))
        try XCTUnwrap(answer)(.cancelDownloadsAndQuit)
        XCTAssertTrue(one.isCanceled)
        XCTAssertTrue(two.isCanceled)
        XCTAssertTrue(manager.running.isEmpty)
        await turnRunLoop()
        XCTAssertEqual(retries, 1)
        XCTAssertFalse(prompt.holdsQuit(retry: {}), "the retried quit goes on")
        await manager.flushHistory()
        let firstSaved = try await history.entry(id: first)
        let secondSaved = try await history.entry(id: second)
        XCTAssertEqual(firstSaved?.state, .canceled)
        XCTAssertEqual(secondSaved?.state, .canceled)
    }

    /// 3.3.19: a download that finishes while the alert shows: Cancel
    /// Downloads and Quit still quits, and the finished one stays finished.
    func testADownloadThatFinishesWhileTheAlertShows() async throws {
        let (id, transfer) = await start("quick.zip")
        let prompt = makePrompt()
        var retries = 0
        XCTAssertTrue(prompt.holdsQuit(retry: { retries += 1 }))
        try transfer.receive(10)
        transfer.finish()
        try XCTUnwrap(answer)(.cancelDownloadsAndQuit)
        await turnRunLoop()
        XCTAssertEqual(retries, 1)
        await manager.flushHistory()
        let saved = try await history.entry(id: id)
        XCTAssertEqual(saved?.state, .finished)
    }

    /// 3.3(d): Cancel Downloads and Quit retries the quit where a run loop
    /// nested inside it still drains the main queue. The retry is
    /// `NSApp.terminate(nil)`, which, with the host answering
    /// `.terminateLater`, spins a nested run loop until the shutdown flush
    /// replies; the flush, its budget and the history's observers are
    /// main-queue work. Run from a main-actor `Task` (a main-queue job) the
    /// nested loop drained nothing and the quit hung for good, so this test
    /// spins a nested loop inside the retry, as `terminate` does, and needs a
    /// main-actor job to run in it.
    func testTheRetriedQuitRunsWhereANestedRunLoopDrainsTheMainQueue() async throws {
        await start("stuck.iso")
        let prompt = BrowserDownloadsQuitPrompt(manager: manager) { [unowned self] alert, choose in
            shown.append(alert)
            answer = choose
        }
        let mainJobRan = Flag()
        let retried = Flag()
        XCTAssertTrue(prompt.holdsQuit(retry: {
            retried.value = true
            // What a `.terminateLater` reply waits on: a main-actor job.
            Task { @MainActor in mainJobRan.value = true }
            let deadline = Date().addingTimeInterval(2)
            while !mainJobRan.value, Date() < deadline {
                _ = CFRunLoopRunInMode(.defaultMode, 0.05, true)
            }
        }))
        try XCTUnwrap(answer)(.cancelDownloadsAndQuit)
        let deadline = Date().addingTimeInterval(5)
        while !retried.value, Date() < deadline {
            try await Task.sleep(nanoseconds: 10_000_000)
        }
        XCTAssertTrue(retried.value, "the quit was retried")
        XCTAssertTrue(mainJobRan.value, "the main queue ran inside the retried quit's nested run loop")
        await manager.flushHistory()
        XCTAssertTrue(manager.running.isEmpty)
    }

    /// The alert's answer: the second button cancels and quits; anything
    /// else (the first, Return) finishes downloading.
    func testTheResponseMapping() {
        XCTAssertEqual(BrowserDownloadsQuitPrompt.choice(for: .alertSecondButtonReturn), .cancelDownloadsAndQuit)
        XCTAssertEqual(BrowserDownloadsQuitPrompt.choice(for: .alertFirstButtonReturn), .finishDownloading)
        XCTAssertEqual(BrowserDownloadsQuitPrompt.informativeText(names: ["a", "b"]),
                       "If you quit now, \u{201C}a\u{201D} and 1 other download will be canceled.")
    }
}

/// A main-actor flag a closure can set and a test read.
@MainActor
private final class Flag {
    var value = false
}
