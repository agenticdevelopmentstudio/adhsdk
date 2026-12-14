import XCTest
import AppKit
import AgenticDeveloperHubSDKCore
import AgenticDeveloperHubSDKDatabase
@testable import AgenticDeveloperHubSDKMacOS

/// A pane hands each download its engine makes to the download manager, and
/// the download outlives the tab, the pane (its window closing), the engine
/// (a rebuild) and a popup tab that became the download (contract
/// adbrowser-downloads, criterion 1.1). A pane with no download history
/// records nothing (criterion 1.4, the Kitchen's case).
@MainActor
final class BrowserPaneDownloadsTests: XCTestCase {

    private var engines: [FakeBrowserEngine] = []
    private var directory: URL!
    private var manager: BrowserDownloadManager!
    private var history: RecordingDownloadsStore!
    /// The download folder these tests inject must win, scratch home or not.
    private var testHome: AppTestHomeCleared!

    override func setUp() async throws {
        testHome = AppTestHomeCleared()
        directory = FileManager.default.temporaryDirectory
            .appendingPathComponent("BrowserPaneDownloadsTests-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        manager = BrowserDownloadManager()
        history = RecordingDownloadsStore()
        engines = []
    }

    override func tearDown() async throws {
        defer { testHome.restore() }
        try? FileManager.default.removeItem(at: directory)
    }

    private func makeSettings() -> SettingsStore {
        let settings = UserSettings(
            with: InMemorySettingsStorageProvider(),
            secureSettingsProvider: InMemorySecureSettingsStorageProvider()
        )
        settings.set(directory.path, for: UserSettings.browserDownloadDirectory)
        return settings
    }

    private func makePane(recording: Bool = true) -> WebBrowserPaneViewController {
        let pane = WebBrowserPaneViewController(
            makeEngine: { [unowned self] configuration in
                let engine = FakeBrowserEngine(configuration: configuration)
                engines.append(engine)
                return engine
            },
            engineKind: .safari,
            minimizedSymbol: "safari",
            store: EphemeralPaneStateStore(),
            settings: makeSettings(),
            history: nil,
            homeURL: WebBrowserPaneViewController.blankPage
        )
        pane.downloadManager = manager
        pane.downloadHistory = recording ? history : nil
        _ = pane.view
        return pane
    }

    /// Starts a download from `engine` and lets it choose its destination.
    private func startDownload(
        from engine: FakeBrowserEngine, in pane: WebBrowserPaneViewController, named name: String = "big.iso"
    ) async throws -> (FakeDownloadTransfer, URL) {
        let transfer = FakeDownloadTransfer(url: "https://example.com/\(name)", expectedBytes: 8)
        XCTAssertTrue(pane.browserEngine(engine, didStartDownload: transfer))
        let urlAnswer = await transfer.respond(suggestedFilename: name)
        let url = try XCTUnwrap(urlAnswer)
        try transfer.receive(4)
        return (transfer, url)
    }

    /// The rest of the bytes, then the end, after whatever closed.
    private func complete(_ transfer: FakeDownloadTransfer, at url: URL) async throws {
        try transfer.receive(4)
        transfer.finish()
        await manager.flushHistory()
        XCTAssertTrue(manager.running.isEmpty)
        let size = try FileManager.default.attributesOfItem(atPath: url.path)[.size] as? NSNumber
        XCTAssertEqual(size?.intValue, 8, "the whole file is at its destination")
        XCTAssertEqual(url.deletingLastPathComponent().standardizedFileURL, directory.standardizedFileURL)
    }

    func testTheDestinationIsTheDownloadFolder() async throws {
        let pane = makePane()
        let (_, url) = try await startDownload(from: engines[0], in: pane)
        XCTAssertEqual(url.lastPathComponent, "big.iso")
        XCTAssertEqual(manager.running.first?.destinationPath, url.path)
    }

    // 1.1 (a)
    func testADownloadOutlivesItsTab() async throws {
        let pane = makePane()
        pane.newTab(nil)
        let downloading = engines[1]
        let (transfer, url) = try await startDownload(from: downloading, in: pane)
        pane.closeTab(engine: downloading)
        XCTAssertTrue(downloading.isTornDown, "precondition: the tab's engine is gone")
        XCTAssertFalse(transfer.isCanceled)
        try await complete(transfer, at: url)
    }

    // 1.1 (b), and the pane torn down with its window
    func testADownloadOutlivesItsPaneAndWindow() async throws {
        var pane: WebBrowserPaneViewController? = makePane()
        weak let released = pane
        let (transfer, url) = try await startDownload(from: engines[0], in: pane!)
        pane?.paneContentWillBeDiscarded()
        pane = nil
        XCTAssertTrue(engines[0].isTornDown)
        XCTAssertNil(released, "nothing of the download holds the pane")
        XCTAssertFalse(transfer.isCanceled)
        try await complete(transfer, at: url)
    }

    // 1.1 (c)
    func testADownloadOutlivesAnEngineRebuild() async throws {
        let pane = makePane()
        let old = engines[0]
        let (transfer, url) = try await startDownload(from: old, in: pane)
        pane.rebuildEngine()
        XCTAssertTrue(old.isTornDown, "precondition: the engine was replaced")
        XCTAssertTrue(pane.engine !== old)
        XCTAssertFalse(transfer.isCanceled)
        try await complete(transfer, at: url)
    }

    // 1.1 (d)
    func testAPopupTabThatBecameADownloadCanCloseAndItStillCompletes() async throws {
        let pane = makePane()
        let opener = engines[0]
        let popup = FakeBrowserEngine(configuration: opener.configuration)
        XCTAssertTrue(pane.browserEngine(opener, didOpenPopup: popup))
        let (transfer, url) = try await startDownload(from: popup, in: pane, named: "setup.dmg")
        pane.closeTab(engine: popup)
        XCTAssertTrue(popup.isTornDown)
        try await complete(transfer, at: url)
    }

    /// The destination is chosen after the pane is gone (a popup tab that
    /// closed before the response): the Download Folder still takes it.
    func testADestinationAskedForAfterThePaneIsGoneUsesTheFolder() async throws {
        var pane: WebBrowserPaneViewController? = makePane()
        let transfer = FakeDownloadTransfer(url: "https://example.com/late.zip")
        XCTAssertTrue(pane!.browserEngine(engines[0], didStartDownload: transfer))
        pane?.paneContentWillBeDiscarded()
        pane = nil
        let urlAnswer = await transfer.respond(suggestedFilename: "late.zip")
        let url = try XCTUnwrap(urlAnswer)
        XCTAssertEqual(url.deletingLastPathComponent().standardizedFileURL, directory.standardizedFileURL)
        transfer.finish()
    }

    func testDownloadsFromPanesInDifferentWindowsShareOneManager() async throws {
        let first = makePane()
        let firstEngine = engines[0]
        let second = makePane()
        let secondEngine = engines[1]
        _ = try await startDownload(from: firstEngine, in: first, named: "one.zip")
        _ = try await startDownload(from: secondEngine, in: second, named: "two.zip")
        XCTAssertEqual(manager.running.map(\.fileName), ["one.zip", "two.zip"])
    }

    // 1.4: the pane records into the history it was given, and a pane given
    // none records nothing while its downloads still work.
    func testAPaneWithAHistoryRecordsItsDownloads() async throws {
        let pane = makePane(recording: true)
        let (transfer, url) = try await startDownload(from: engines[0], in: pane)
        try await complete(transfer, at: url)
        XCTAssertEqual(history.saves.last?.state, .finished)
        XCTAssertEqual(history.saves.last?.destinationPath, url.path)
    }

    func testAPaneWithNoHistoryRecordsNothingAndStillDownloads() async throws {
        let pane = makePane(recording: false)
        XCTAssertNil(pane.downloadHistory)
        let (transfer, url) = try await startDownload(from: engines[0], in: pane)
        try await complete(transfer, at: url)
        XCTAssertTrue(history.saves.isEmpty)
    }

    func testThePanesLogHearsTheEnd() async throws {
        let pane = makePane()
        let (transfer, url) = try await startDownload(from: engines[0], in: pane)
        try await complete(transfer, at: url)
        XCTAssertTrue(pane.eventLog.entries.contains { $0.channel == "download" && $0.event == "finish" })
    }
}
