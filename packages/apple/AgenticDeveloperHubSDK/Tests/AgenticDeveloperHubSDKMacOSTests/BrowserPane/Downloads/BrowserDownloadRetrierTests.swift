import XCTest
import AgenticDeveloperHubSDKDatabase
@testable import AgenticDeveloperHubSDKMacOS

/// The retry's transfer lets its webview go however the download ends,
/// a refused destination included (review finding f1: a refusal never
/// reaches the transfer as a cancel or a failure, so it used to hold its
/// webview forever). Driven over a fake transfer, with the release injected.
@MainActor
final class BrowserDownloadRetrierTests: XCTestCase {

    private var directory: URL!

    override func setUp() async throws {
        directory = FileManager.default.temporaryDirectory
            .appendingPathComponent("BrowserDownloadRetrierTests-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
    }

    override func tearDown() async throws {
        try? FileManager.default.removeItem(at: directory)
    }

    /// A fake wrapped the way the retry wraps a `WKDownload`, adopted by a
    /// manager whose destination is `destination`; `released` is fulfilled
    /// when the wrapper lets go.
    private func adoptRetained(
        _ fake: FakeDownloadTransfer, released: XCTestExpectation,
        destination: @escaping @MainActor (String) async -> URL?
    ) -> (BrowserDownloadManager, UUID) {
        let manager = BrowserDownloadManager()
        let retained = RetainingTransfer(wrapping: fake) { released.fulfill() }
        let id = manager.adopt(retained, history: nil, destination: destination)
        return (manager, id)
    }

    func testARefusedRetryDestinationReleasesTheWebView() async {
        let fake = FakeDownloadTransfer()
        let released = expectation(description: "released")
        let (manager, id) = adoptRetained(fake, released: released, destination: { _ in nil })

        let answer = await fake.respond()

        XCTAssertNil(answer)
        XCTAssertNil(manager.entry(id: id), "the refusal ended the download")
        XCTAssertFalse(fake.isCanceled, "a refusal is not a cancel")
        await fulfillment(of: [released], timeout: 2)
    }

    func testARetryCanceledWhileChoosingReleasesTheWebViewOnce() async {
        let fake = FakeDownloadTransfer()
        let released = expectation(description: "released")
        released.assertForOverFulfill = true
        // Filled in once adopted: the destination closure is made first.
        final class Adopted { var manager: BrowserDownloadManager?; var id: UUID? }
        let adopted = Adopted()
        let pair = adoptRetained(fake, released: released, destination: { [directory] name in
            // The user cancels the download while the sheet is up.
            if let id = adopted.id { adopted.manager?.cancel(id: id) }
            return directory!.appendingPathComponent(name)
        })
        adopted.manager = pair.0
        adopted.id = pair.1

        let answer = await fake.respond()

        XCTAssertNil(answer, "a download canceled while choosing gets no destination")
        XCTAssertTrue(fake.isCanceled)
        await fulfillment(of: [released], timeout: 2)
    }

    func testAFinishedRetryReleasesTheWebView() async throws {
        let fake = FakeDownloadTransfer()
        let released = expectation(description: "released")
        let (manager, id) = adoptRetained(fake, released: released, destination: { [directory] name in
            directory!.appendingPathComponent(name)
        })

        await fake.respond()
        try fake.receive(4)
        fake.finish()

        XCTAssertNil(manager.entry(id: id))
        await fulfillment(of: [released], timeout: 2)
    }

    func testAFailedRetryReleasesTheWebView() async {
        let fake = FakeDownloadTransfer()
        let released = expectation(description: "released")
        // The manager is kept: it is what holds the wrapper (the app's is
        // `.shared`), so a discarded one drops the wrapper before the
        // download even responds and nothing reaches it.
        let (manager, id) = adoptRetained(fake, released: released, destination: { [directory] name in
            directory!.appendingPathComponent(name)
        })

        let answer = await fake.respond()
        XCTAssertNotNil(answer, "the download got its destination")
        fake.fail()

        XCTAssertNil(manager.entry(id: id), "the failure ended the download")
        await fulfillment(of: [released], timeout: 2)
    }

    func testACanceledRetryReleasesTheWebViewOnlyOnceTheEngineLetsGo() async {
        let fake = FakeDownloadTransfer()
        fake.cancelCompletes = false
        let released = expectation(description: "released")
        released.isInverted = true
        let (manager, id) = adoptRetained(fake, released: released, destination: { [directory] name in
            directory!.appendingPathComponent(name)
        })
        await fake.respond()

        // The fake reports a cancelled failure before the engine lets go.
        manager.cancel(id: id)

        await fulfillment(of: [released], timeout: 0.3)
    }
}
