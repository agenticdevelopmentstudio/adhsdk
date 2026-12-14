import XCTest
import GRDB
@testable import AgenticDeveloperHubSDKDatabase

/// The download history (contract adbrowser-downloads, criterion 1.3): one
/// row per download as a table in the app's one database, with its own GRDB
/// migration; states running, finished, canceled and failed; stale running
/// rows failed at open; remove and clear drop rows only; search ignores case.
final class BrowserDownloadsStoreTests: XCTestCase {

    private var directory: URL!
    private var databaseURL: URL { directory.appendingPathComponent("ADWeb.db") }

    override func setUpWithError() throws {
        directory = FileManager.default.temporaryDirectory
            .appendingPathComponent("BrowserDownloadsStoreTests-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
    }

    override func tearDownWithError() throws {
        try? FileManager.default.removeItem(at: directory)
    }

    /// The store over a shared app database, as `AppDataStores` opens it.
    private func openStore(
        ownerPID: Int32 = ProcessInfo.processInfo.processIdentifier,
        alive: @escaping (Int32) -> Bool = { _ in false }
    ) throws -> (BrowserDownloadsStore, AppDatabase) {
        let database = try AppDatabase(url: databaseURL)
        let store = try BrowserDownloadsStore(database: database.pool, ownerPID: ownerPID, isLiveAppCopy: alive)
        return (store, database)
    }

    private func entry(
        _ name: String, url: String = "https://example.com/file", state: BrowserDownloadState = .running,
        at time: TimeInterval = 1_000, destination: String? = nil
    ) -> BrowserDownloadEntry {
        BrowserDownloadEntry(
            fileName: name, destinationPath: destination, sourceURL: URL(string: url),
            startedAt: Date(timeIntervalSince1970: time),
            endedAt: state == .running ? nil : Date(timeIntervalSince1970: time + 5),
            state: state)
    }

    // MARK: - Schema (1.3.17, 1.3.18)

    func testTheTableIsInTheAppsOneFileWithItsOwnMigration() throws {
        let (store, database) = try openStore()
        XCTAssertEqual(store.databasePath, database.path)
        let (tables, migrations) = try database.pool.read { connection in
            (try String.fetchAll(connection, sql: "SELECT name FROM sqlite_master WHERE type = 'table'"),
             try String.fetchAll(connection, sql: "SELECT identifier FROM grdb_migrations"))
        }
        XCTAssertTrue(tables.contains(BrowserDownloadsStore.tableName))
        XCTAssertTrue(migrations.contains("browser-downloads-v1"), "\(migrations)")
        let files = try FileManager.default.contentsOfDirectory(atPath: directory.path)
            .filter { $0.hasSuffix(".db") }
        XCTAssertEqual(files, ["ADWeb.db"], "no file of its own")
    }

    func testReopeningAppliesTheMigrationOnce() throws {
        _ = try openStore()
        let (_, database) = try openStore()
        let count = try database.pool.read { connection in
            try Int.fetchOne(
                connection, sql: "SELECT COUNT(*) FROM grdb_migrations WHERE identifier = 'browser-downloads-v1'")
        }
        XCTAssertEqual(count, 1)
    }

    func testTheColumnsHoldEveryFieldTheCriterionNames() throws {
        let (_, database) = try openStore()
        let columns = try database.pool.read { connection in
            try connection.columns(in: BrowserDownloadsStore.tableName).map(\.name)
        }
        for name in ["file_name", "destination_path", "source_url", "started_at", "ended_at", "state"] {
            XCTAssertTrue(columns.contains(name), "\(name) in \(columns)")
        }
    }

    // MARK: - States (1.3.1–1.3.8)

    func testAnEmptyStoreListsNothing() throws {
        let (store, _) = try openStore()
        XCTAssertEqual(try store.recent(), [])
        XCTAssertEqual(try store.count(), 0)
    }

    func testEachStateRoundTripsWithEveryField() throws {
        let (store, _) = try openStore()
        for state in BrowserDownloadState.allCases {
            var saved = entry("\(state.rawValue).zip", state: state, destination: "/tmp/\(state.rawValue).zip")
            saved.receivedBytes = 42
            saved.expectedBytes = state == .running ? nil : 42
            try store.save(saved)
            XCTAssertEqual(try store.entry(id: saved.id), saved, "\(state)")
        }
    }

    func testARunningEntryHasNoEndTimeAndAnEndedOneHasOne() throws {
        let (store, _) = try openStore()
        let running = entry("a.zip")
        try store.save(running)
        XCTAssertNil(try store.entry(id: running.id)?.endedAt)
        var finished = running
        finished.state = .finished
        finished.endedAt = Date(timeIntervalSince1970: 2_000)
        finished.destinationPath = "/Users/me/Downloads/a.zip"
        try store.save(finished)
        let stored = try XCTUnwrap(try store.entry(id: running.id))
        XCTAssertEqual(stored.state, .finished)
        XCTAssertEqual(stored.destinationPath, "/Users/me/Downloads/a.zip")
        XCTAssertEqual(stored.endedAt, Date(timeIntervalSince1970: 2_000))
    }

    func testOneDownloadIsOneRowThroughItsChangesAndSeveralAreSeveral() throws {
        let (store, _) = try openStore()
        var one = entry("one.zip", at: 1_000)
        try store.save(one)
        one.destinationPath = "/tmp/one.zip"
        try store.save(one)
        one.state = .canceled
        one.endedAt = Date(timeIntervalSince1970: 1_001)
        try store.save(one)
        try store.save(entry("two.zip", state: .failed, at: 2_000))
        XCTAssertEqual(try store.count(), 2)
        XCTAssertEqual(try store.recent().map(\.fileName), ["two.zip", "one.zip"], "newest first")
        XCTAssertEqual(try store.entry(id: one.id)?.state, .canceled)
    }

    // MARK: - Relaunch and stale rows (1.3.9, 1.3.10)

    func testEntriesSurviveARelaunch() throws {
        let saved = entry("kept.pdf", state: .finished, destination: "/tmp/kept.pdf")
        do {
            let (store, _) = try openStore()
            try store.save(saved)
        }
        let (reopened, _) = try openStore()
        XCTAssertEqual(try reopened.entry(id: saved.id), saved)
    }

    func testARunningEntryOfADeadProcessIsFailedAtOpen() throws {
        let stale = entry("crashed.dmg")
        do {
            let (store, _) = try openStore(ownerPID: 4_242)
            try store.save(stale)
        }
        let (reopened, _) = try openStore(ownerPID: 777, alive: { _ in false })
        XCTAssertEqual(reopened.staleEntriesFailedAtOpen, 1)
        let stored = try XCTUnwrap(try reopened.entry(id: stale.id))
        XCTAssertEqual(stored.state, .failed)
        XCTAssertNotNil(stored.endedAt)
    }

    func testARunningEntryOwnedByThisVeryPidIsStaleToo() throws {
        let stale = entry("reused.dmg")
        do {
            let (store, _) = try openStore(ownerPID: 900)
            try store.save(stale)
        }
        let (reopened, _) = try openStore(ownerPID: 900, alive: { _ in true })
        XCTAssertEqual(try reopened.entry(id: stale.id)?.state, .failed, "a fresh process owns nothing yet")
    }

    func testARunningEntryAnotherLiveCopyOwnsIsLeftRunning() throws {
        let live = entry("other-copy.zip")
        do {
            let (store, _) = try openStore(ownerPID: 1_234)
            try store.save(live)
        }
        let (reopened, _) = try openStore(ownerPID: 5_678, alive: { $0 == 1_234 })
        XCTAssertEqual(try reopened.entry(id: live.id)?.state, .running)
        XCTAssertEqual(reopened.staleEntriesFailedAtOpen, 0)
    }

    /// Review f8: a pid outlives its process. A running row whose owner's
    /// pid now names a live process that is not this app (launchd, pid 1,
    /// which is always alive) is failed at open by the default check, not
    /// left running forever.
    func testARunningEntryWhosePidIsAliveButNotThisAppIsFailedAtOpen() throws {
        XCTAssertTrue(BrowserDownloadsStore.isProcessAlive(1), "pid 1 is alive")
        XCTAssertFalse(BrowserDownloadsStore.isLiveAppCopy(1), "and is not a copy of this app")
        let orphan = entry("orphan.zip")
        do {
            let (store, _) = try openStore(ownerPID: 1)
            try store.save(orphan)
        }
        let database = try AppDatabase(url: databaseURL)
        let reopened = try BrowserDownloadsStore(database: database.pool, ownerPID: 777)
        XCTAssertEqual(reopened.staleEntriesFailedAtOpen, 1)
        XCTAssertEqual(try reopened.entry(id: orphan.id)?.state, .failed)
    }

    /// Review f8: the default check still recognises a live copy of the app
    /// (here this very test process, standing in for a second copy).
    func testARunningEntryALiveCopyOwnsIsLeftRunningByTheDefaultCheck() throws {
        let own = ProcessInfo.processInfo.processIdentifier
        XCTAssertTrue(BrowserDownloadsStore.isLiveAppCopy(own))
        let live = entry("live-copy.zip")
        do {
            let (store, _) = try openStore(ownerPID: own)
            try store.save(live)
        }
        let database = try AppDatabase(url: databaseURL)
        let reopened = try BrowserDownloadsStore(database: database.pool, ownerPID: 777)
        XCTAssertEqual(try reopened.entry(id: live.id)?.state, .running)
    }

    /// Review f8: an app is its bundle identifier when its executable sits in
    /// an app bundle, else its executable's name.
    func testAnExecutableOutsideAnAppBundleIsKnownByItsName() {
        XCTAssertEqual(BrowserDownloadsStore.appIdentity(ofExecutable: "/usr/bin/xctest"), "executable:xctest")
        XCTAssertNotEqual(BrowserDownloadsStore.appIdentity(ofExecutable: "/usr/bin/xctest"),
                          BrowserDownloadsStore.appIdentity(ofExecutable: "/sbin/launchd"))
        XCTAssertNil(BrowserDownloadsStore.executablePath(of: 0))
    }

    /// Review f8: the owners of the running rows, for the Downloads window
    /// to tell a stale one from another copy's.
    func testRunningOwnersNamesTheOwnerOfEachRunningRowOnly() throws {
        let running = entry("going.zip")
        let done = entry("done.zip", state: .finished)
        let (store, _) = try openStore(ownerPID: 4_321)
        try store.save(running)
        try store.save(done)
        XCTAssertEqual(try store.runningOwners(), [running.id: 4_321])
    }

    func testEndedEntriesAreNotTouchedAtOpen() throws {
        let done = entry("done.zip", state: .finished)
        do {
            let (store, _) = try openStore()
            try store.save(done)
        }
        let (reopened, _) = try openStore(ownerPID: 1)
        XCTAssertEqual(try reopened.entry(id: done.id), done)
    }

    // MARK: - Remove and clear (1.3.11–1.3.13)

    private func makeFile(_ name: String) throws -> URL {
        let url = directory.appendingPathComponent(name)
        try Data("bytes".utf8).write(to: url)
        return url
    }

    func testRemovingOneEntryDropsOnlyItsRowAndNeverTheFile() throws {
        let (store, _) = try openStore()
        let file = try makeFile("keep-me.zip")
        let removed = entry("keep-me.zip", state: .finished, destination: file.path)
        let other = entry("other.zip", state: .finished, at: 2_000)
        try store.save(removed)
        try store.save(other)
        try store.remove(id: removed.id)
        XCTAssertEqual(try store.recent().map(\.id), [other.id])
        XCTAssertTrue(FileManager.default.fileExists(atPath: file.path), "the file stays on disk")
    }

    func testClearingDropsTheEndedRowsKeepsTheRunningOnesAndNoFiles() throws {
        let (store, _) = try openStore()
        let finishedFile = try makeFile("finished.zip")
        try store.save(entry("finished.zip", state: .finished, at: 1, destination: finishedFile.path))
        try store.save(entry("canceled.zip", state: .canceled, at: 2))
        try store.save(entry("failed.zip", state: .failed, at: 3))
        let running = entry("running.zip", at: 4)
        try store.save(running)
        try store.removeEnded()
        XCTAssertEqual(try store.recent().map(\.id), [running.id])
        XCTAssertTrue(FileManager.default.fileExists(atPath: finishedFile.path))
    }

    func testRemovingAnEntryWhoseFileIsAlreadyGoneStillSucceeds() throws {
        let (store, _) = try openStore()
        let gone = entry("gone.zip", state: .finished, destination: directory.appendingPathComponent("gone.zip").path)
        try store.save(gone)
        XCTAssertNoThrow(try store.remove(id: gone.id))
        try store.save(entry("gone2.zip", state: .finished, destination: "/nonexistent/gone2.zip"))
        XCTAssertNoThrow(try store.removeEnded())
        XCTAssertEqual(try store.count(), 0)
    }

    // MARK: - Search (1.3.14–1.3.16)

    func testSearchMatchesTheFileNameIgnoringCase() throws {
        let (store, _) = try openStore()
        try store.save(entry("Quarterly-Report.PDF", url: "https://files.example.com/x"))
        try store.save(entry("other.zip", url: "https://files.example.com/y", at: 2_000))
        XCTAssertEqual(try store.search("quarterly-report.pdf").map(\.fileName), ["Quarterly-Report.PDF"])
        XCTAssertEqual(try store.search("REPORT").map(\.fileName), ["Quarterly-Report.PDF"])
    }

    func testSearchMatchesTheSourceAddressIgnoringCase() throws {
        let (store, _) = try openStore()
        try store.save(entry("a.zip", url: "https://Downloads.Example.org/a"))
        try store.save(entry("b.zip", url: "https://elsewhere.net/b", at: 2_000))
        XCTAssertEqual(try store.search("downloads.example.ORG").map(\.fileName), ["a.zip"])
    }

    func testSearchIgnoresCaseBeyondASCII() throws {
        let (store, _) = try openStore()
        try store.save(entry("Résumé.pdf"))
        XCTAssertEqual(try store.search("RÉSUMÉ").count, 1)
    }

    func testSearchWithNoMatchIsEmptyAndAnEmptySearchIsEverything() throws {
        let (store, _) = try openStore()
        try store.save(entry("a.zip"))
        try store.save(entry("b.zip", at: 2_000))
        XCTAssertEqual(try store.search("nowhere"), [])
        XCTAssertEqual(try store.search("").count, 2)
        XCTAssertEqual(try store.search("%").count, 0, "wildcards mean themselves")
    }

    // MARK: - The async face and its changes

    func testTheProtocolsWritesPostAChange() async throws {
        let (store, _) = try openStore()
        let storing: any BrowserDownloadsStoring = store
        let changed = expectation(forNotification: .browserDownloadsDidChange, object: store)
        try await storing.save(entry("a.zip"))
        await fulfillment(of: [changed], timeout: 5)
        let recent = try await storing.recent(limit: 10)
        XCTAssertEqual(recent.count, 1)
    }
}
