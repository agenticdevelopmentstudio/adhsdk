import XCTest
import AgenticDeveloperHubSDKDatabase
import GRDB
import OSLog
@testable import AgenticDeveloperHubSDKActivity

@MainActor
final class UsageCollectorTests: XCTestCase {
    func test_focus_then_switch_persists_one_closed_segment() throws {
        let db = try BoundedDatabase(path: ":memory:")
        let store = UsageStore(database: db); try store.runMigrations()
        let focus = FakeFocusSource(); let windows = FakeWindowSource()
        let idle = FakeIdleSource(); let power = FakePowerSource()
        var clock = Date(timeIntervalSince1970: 0)
        let collector = UsageCollector(store: store, tracker: FocusTracker(),
            focus: focus, windows: windows, idle: idle, power: power, machineID: UUID(),
            names: .acme, now: { clock }, makeID: UUID.init)
        collector.start()
        let a = WindowFocus(app: AppInfo(bundleID: "A", name: "A", pid: 1), windowID: 1, title: "x", documentPath: nil)
        let b = WindowFocus(app: AppInfo(bundleID: "B", name: "B", pid: 2), windowID: 2, title: "y", documentPath: nil)
        focus.emit(a)
        clock = clock.addingTimeInterval(4)
        focus.emit(b)                       // closes A
        let page = try store.segments(sinceRowID: 0, limit: 10)
        XCTAssertEqual(page.segments.count, 1)
        XCTAssertEqual(page.segments[0].focus.app.bundleID, "A")
        XCTAssertEqual(page.segments[0].durationMs, 4000)
    }

    func testWindowEventsAreNoLongerWrittenToTheRetiredTable() throws {
        // context_event_window replaces usage_window_events exactly; two tables
        // recording the same fact is two tables that eventually disagree.
        //
        // Positive control first, and not optional (M-4): without it, "0
        // rows in usage_window_events" below could be true for the wrong
        // reason — nothing happened at all — rather than because the event
        // moved to its new table. Prove the same kind of window event still
        // lands in context_event_window before proving it no longer lands
        // in usage_window_events.
        let contextDB = try BoundedDatabase(path: ":memory:")
        let contextStore = ContextStore(database: contextDB); try contextStore.runMigrations()
        let contextMachineID = UUID()
        try contextStore.upsertMachine(
            MachineDescriptor(id: contextMachineID, platform: .macOS, nativeID: "NATIVE",
                              nativeIDKind: .ioPlatformUUID, hostname: "h", model: "m",
                              osVersion: "26.0"),
            seenAt: Date(timeIntervalSince1970: 1_000))
        let contextSource = FakeWindowSource()
        let contextTrigger = WindowLifecycleContextTrigger(source: contextSource,
                                                            now: { Date(timeIntervalSince1970: 6_000) })
        contextTrigger.onEvent = { detail, when in
            try? contextStore.insert(ContextEvent(machineID: contextMachineID, occurredAt: when, detail: detail))
        }
        try contextTrigger.start()
        contextSource.emit(.created, AppInfo(bundleID: "A", name: "A", pid: 1), 5, "win")
        let contextRowCount = try contextDB.read { db in
            try Int.fetchOne(db, sql: "SELECT COUNT(*) FROM context_event_window") ?? 0
        }
        XCTAssertEqual(contextRowCount, 1, "positive control: a window event must still land somewhere")

        let db = try BoundedDatabase(path: ":memory:")
        let store = UsageStore(database: db); try store.runMigrations()
        let windows = FakeWindowSource()
        let collector = UsageCollector(store: store, tracker: FocusTracker(),
            focus: FakeFocusSource(), windows: windows, idle: FakeIdleSource(),
            power: FakePowerSource(), machineID: UUID(),
            names: .acme, now: { Date() }, makeID: UUID.init)
        collector.start()
        windows.emit(.created, AppInfo(bundleID: "A", name: "A", pid: 1), 5, "win")
        let count = try db.read { db in try Int.fetchOne(db, sql: "SELECT COUNT(*) FROM usage_window_events") ?? 0 }
        XCTAssertEqual(count, 0)
    }

    // MARK: - The host's names

    func testAFailedStoreOperationWritesAStderrLineStartingWithTheDaemonsName() throws {
        let db = try BoundedDatabase(path: ":memory:")
        let focus = FakeFocusSource()
        let collector = makeCollector(database: db, focus: focus, names: .acme)
        XCTAssertTrue(collector.start())

        let output = try standardError {
            try failAStoreOperation(of: db, focus: focus)
        }

        XCTAssertTrue(output.contains { $0.hasPrefix("acmed: insertSegment failed: ") }, "got \(output)")
    }

    func testAFailedMigrationNamesTheDaemonAndStartAnswersFalse() throws {
        let db = try databaseThatCannotMigrate()
        let collector = makeCollector(database: db, focus: FakeFocusSource(), names: .acme)

        var started = true
        let output = try standardError { started = collector.start() }

        XCTAssertFalse(started)
        XCTAssertTrue(output.contains { $0.hasPrefix("acmed: runMigrations failed: ") }, "got \(output)")
    }

    func testAFailureIsLoggedUnderTheHostsSubsystem() throws {
        // A subsystem of this run's own, so an entry under it can only have
        // come from the collector built below.
        let subsystem = "com.example.acmed.\(UUID().uuidString)"
        let db = try databaseThatCannotMigrate()
        let collector = makeCollector(
            database: db, focus: FakeFocusSource(),
            names: ActivityHostNames(appName: "Acme", daemonName: "acmed", logSubsystem: subsystem))

        _ = try standardError { collector.start() }

        let store = try OSLogStore(scope: .currentProcessIdentifier)
        let entries = try store.getEntries(matching: NSPredicate(format: "subsystem == %@", subsystem))
            .compactMap { $0 as? OSLogEntryLog }
        XCTAssertEqual(entries.map(\.category), ["collector"])
    }

    // MARK: - Helpers

    private func makeCollector(
        database: BoundedDatabase, focus: FakeFocusSource, names: ActivityHostNames
    ) -> UsageCollector {
        UsageCollector(
            store: UsageStore(database: database), tracker: FocusTracker(),
            focus: focus, windows: FakeWindowSource(), idle: FakeIdleSource(),
            power: FakePowerSource(), machineID: UUID(), names: names)
    }

    /// Takes the segments table away from a running collector, then closes a
    /// segment: its insert has nowhere to go.
    private func failAStoreOperation(of database: BoundedDatabase, focus: FakeFocusSource) throws {
        try database.write { try $0.execute(sql: "DROP TABLE usage_focus_segments") }
        for (pid, name) in [(Int32(1), "A"), (Int32(2), "B")] {
            focus.emit(WindowFocus(app: AppInfo(bundleID: name, name: name, pid: pid),
                                   windowID: UInt32(pid), title: name, documentPath: nil))
        }
    }

    /// A database whose migration bookkeeping table has the wrong shape, so
    /// reading the applied versions throws.
    private func databaseThatCannotMigrate() throws -> BoundedDatabase {
        let db = try BoundedDatabase(path: ":memory:")
        try db.write { try $0.execute(sql: "CREATE TABLE schema_migrations (unrelated TEXT)") }
        return db
    }

    /// The lines `body` writes to this process's standard error. The
    /// descriptor itself is redirected, to a file rather than a pipe so that
    /// no amount of output can block the writer.
    private func standardError(during body: () throws -> Void) throws -> [String] {
        let url = FileManager.default.temporaryDirectory
            .appendingPathComponent("activity-stderr-\(UUID().uuidString)")
        XCTAssertTrue(FileManager.default.createFile(atPath: url.path, contents: nil))
        defer { try? FileManager.default.removeItem(at: url) }
        let file = try FileHandle(forWritingTo: url)
        defer { try? file.close() }

        let saved = dup(STDERR_FILENO)
        XCTAssertGreaterThanOrEqual(saved, 0)
        dup2(file.fileDescriptor, STDERR_FILENO)
        defer {
            dup2(saved, STDERR_FILENO)
            close(saved)
        }
        try body()
        return try String(contentsOf: url, encoding: .utf8).components(separatedBy: "\n")
    }
}
