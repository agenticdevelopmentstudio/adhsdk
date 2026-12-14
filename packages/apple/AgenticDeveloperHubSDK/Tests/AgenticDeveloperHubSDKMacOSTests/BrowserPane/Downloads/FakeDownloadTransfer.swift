import Foundation
import AgenticDeveloperHubSDKDatabase
@testable import AgenticDeveloperHubSDKMacOS

/// A download source a test drives by hand: it asks for its destination,
/// writes bytes there as the test says, and finishes or fails on cue, the
/// way a `WKDownload` reports to its delegate.
@MainActor
final class FakeDownloadTransfer: BrowserDownloadTransfer {
    let sourceURL: URL?
    let progress: Progress
    weak var delegate: BrowserDownloadTransferDelegate?
    private(set) var destination: URL?
    private(set) var isCanceled = false
    /// Whether the engine has let go after a cancel, as `WKDownload`'s
    /// completion handler reports.
    var cancelCompletes = true

    /// - Parameter expectedBytes: The announced size; `nil` announces none.
    init(url: String = "https://example.com/files/archive.zip", expectedBytes: Int64? = nil) {
        sourceURL = URL(string: url)
        progress = Progress(totalUnitCount: expectedBytes ?? -1)
    }

    /// The server's response arrived: asks the manager where to write.
    @discardableResult
    func respond(suggestedFilename: String = "archive.zip") async -> URL? {
        destination = await delegate?.transfer(self, destinationFor: suggestedFilename)
        if let destination {
            FileManager.default.createFile(atPath: destination.path, contents: Data())
        }
        return destination
    }

    /// `count` more bytes arrive and are written.
    func receive(_ count: Int) throws {
        if let destination {
            let handle = try FileHandle(forWritingTo: destination)
            try handle.seekToEnd()
            try handle.write(contentsOf: Data(repeating: 0x2A, count: count))
            try handle.close()
        }
        progress.completedUnitCount += Int64(count)
    }

    func finish() { delegate?.transferDidFinish(self) }

    func fail() { delegate?.transfer(self, didFailWith: URLError(.networkConnectionLost)) }

    func cancel(completion: @escaping @MainActor () -> Void) {
        isCanceled = true
        // A real engine stops writing and reports a cancelled failure, which
        // the manager must ignore.
        delegate?.transfer(self, didFailWith: URLError(.cancelled))
        if cancelCompletes { completion() }
    }
}

/// A download history in memory, recording every save in order.
final class RecordingDownloadsStore: BrowserDownloadsStoring, @unchecked Sendable {
    private let lock = NSLock()
    private var entries: [UUID: BrowserDownloadEntry] = [:]
    private var _saves: [BrowserDownloadEntry] = []
    var saves: [BrowserDownloadEntry] { lock.withLock { _saves } }

    func save(_ entry: BrowserDownloadEntry) async throws {
        lock.withLock {
            entries[entry.id] = entry
            _saves.append(entry)
        }
    }
    func remove(id: UUID) async throws { _ = lock.withLock { entries.removeValue(forKey: id) } }
    func removeEnded() async throws { lock.withLock { entries = entries.filter { !$0.value.state.hasEnded } } }
    func entry(id: UUID) async throws -> BrowserDownloadEntry? { lock.withLock { entries[id] } }
    func recent(limit: Int) async throws -> [BrowserDownloadEntry] {
        lock.withLock { Array(entries.values.sorted { $0.startedAt > $1.startedAt }.prefix(limit)) }
    }
    func search(_ text: String, limit: Int) async throws -> [BrowserDownloadEntry] {
        try await recent(limit: limit)
    }
}

/// Clears `APP_TEST_HOME` for one test and puts it back afterwards.
///
/// Under a scratch home ``BrowserSettings/downloadDirectory(in:environment:)``
/// keeps every download inside it, on purpose, so a folder a test injects
/// through the settings gives way to the scratch home's `Downloads`. A test
/// that injects its own folder therefore runs with the variable cleared, so
/// it passes the same with or without a scratch home around the run.
struct AppTestHomeCleared {
    private let saved: String?

    init() {
        let name = AppStorageLocation.testHomeVariable
        saved = ProcessInfo.processInfo.environment[name]
        unsetenv(name)
    }

    func restore() {
        guard let saved else { return }
        setenv(AppStorageLocation.testHomeVariable, saved, 1)
    }
}
