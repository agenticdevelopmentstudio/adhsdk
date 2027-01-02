import XCTest
import GRDB
import SQLite3
@testable import AgenticDeveloperHubSDKDatabase

final class BoundedDatabaseTests: XCTestCase {

    private var dir: URL!
    private var path: String!

    override func setUpWithError() throws {
        dir = URL(fileURLWithPath: NSTemporaryDirectory())
            .appendingPathComponent("bdb-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        path = dir.appendingPathComponent("bdb.db").path
    }

    override func tearDownWithError() throws {
        // The whole directory, so the db's -wal and -shm go with it.
        try? FileManager.default.removeItem(at: dir)
    }

    func testWriteThenReadAcrossLanes() throws {
        let store = try BoundedDatabase(path: path, readers: 2)
        try store.write { conn in try conn.execute(sql: "CREATE TABLE t(x INTEGER); INSERT INTO t VALUES (42)") }
        // A reader connection sees the committed write through WAL.
        let value = try store.read { conn in try Int.fetchOne(conn, sql: "SELECT x FROM t") }
        XCTAssertEqual(value, 42)
    }

    func testReadYourWritesInsideWrite() throws {
        let store = try BoundedDatabase(path: path)
        try store.write { conn in
            try conn.execute(sql: "CREATE TABLE t(x INTEGER)")
            try conn.execute(sql: "INSERT INTO t VALUES (7)")
            // A read issued inside the write is reentrant → runs on the writer
            // connection and sees its own uncommitted row.
            let inner = try store.read { reader in try Int.fetchOne(reader, sql: "SELECT x FROM t") }
            XCTAssertEqual(inner, 7)
        }
    }

    func testNestedOpOnAnotherInstanceUsesItsOwnConnectionAndKeepsTheOuterMarker() throws {
        let first = try BoundedDatabase(path: path)
        let second = try BoundedDatabase(path: dir.appendingPathComponent("other.db").path)
        try second.write { conn in try conn.execute(sql: "CREATE TABLE only_second(x INTEGER)") }

        try first.write { conn in
            try conn.execute(sql: "CREATE TABLE only_first(x INTEGER); INSERT INTO only_first VALUES (1)")
            XCTAssertTrue(first.isReentrant)
            XCTAssertFalse(second.isReentrant)

            // A read and a write on the other database, nested in this op, reach that
            // database's own file — not this op's connection.
            try second.write { other in
                XCTAssertTrue(second.isReentrant)
                try other.execute(sql: "INSERT INTO only_second VALUES (2)")
            }
            let inner = try second.read { other in try Int.fetchOne(other, sql: "SELECT x FROM only_second") }
            XCTAssertEqual(inner, 2)
            XCTAssertThrowsError(try second.read { other in
                try Int.fetchOne(other, sql: "SELECT x FROM only_first")
            })

            // The outer op's marker survived the inner ops: still reentrant, still
            // its own uncommitted row.
            XCTAssertTrue(first.isReentrant)
            XCTAssertFalse(second.isReentrant)
            let mine = try first.read { reader in try Int.fetchOne(reader, sql: "SELECT x FROM only_first") }
            XCTAssertEqual(mine, 1)
        }
        XCTAssertFalse(first.isReentrant)
        let committed = try first.read { conn in try Int.fetchOne(conn, sql: "SELECT x FROM only_first") }
        XCTAssertEqual(committed, 1)
    }

    func testRunawayQueryIsEjectedWithinBudget() throws {
        let store = try BoundedDatabase(path: path, readers: 1)
        try store.write { conn in
            try conn.execute(sql: """
                CREATE TABLE big(x INTEGER);
                INSERT INTO big(x)
                  WITH RECURSIVE seq(n) AS (SELECT 1 UNION ALL SELECT n + 1 FROM seq WHERE n < 1500)
                  SELECT n FROM seq;
                """)
        }
        // ~3.4e9 nested-loop rows — must be ejected near the 200 ms deadline.
        let start = Date()
        XCTAssertThrowsError(
            try store.read(deadline: .milliseconds(200)) { conn in
                try Int.fetchOne(conn, sql: "SELECT count(*) FROM big AS a, big AS b, big AS c")
            }
        ) { error in
            guard case BoundedDatabaseError.deadlineExceeded(let lane, _) = error else {
                return XCTFail("expected deadlineExceeded, got \(error)")
            }
            XCTAssertEqual(lane, "read")
        }
        XCTAssertLessThan(Date().timeIntervalSince(start), 3, "ejected promptly, did not hang")
    }

    func testInMemoryUsesSerialQueue() throws {
        // `:memory:` → DatabaseQueue; reads and writes share the one connection.
        let store = try BoundedDatabase(path: ":memory:")
        try store.write { conn in try conn.execute(sql: "CREATE TABLE t(x INTEGER); INSERT INTO t VALUES (5)") }
        let value = try store.read { conn in try Int.fetchOne(conn, sql: "SELECT x FROM t") }
        XCTAssertEqual(value, 5)
    }

    func testStatsCountLanes() throws {
        let store = try BoundedDatabase(path: path)
        try store.write { conn in try conn.execute(sql: "CREATE TABLE t(x INTEGER)") }
        _ = try store.read { conn in try Int.fetchOne(conn, sql: "SELECT count(*) FROM t") }

        let lanes = Dictionary(uniqueKeysWithValues: store.stats.lanes.map { ($0.lane, $0) })
        XCTAssertGreaterThan(lanes["write"]?.completed ?? 0, 0)
        XCTAssertGreaterThan(lanes["read"]?.completed ?? 0, 0)
        XCTAssertEqual(lanes["read"]?.evicted, 0)
        // No op is running once the calls above returned.
        XCTAssertEqual(lanes["write"]?.inFlight, 0)
        XCTAssertEqual(lanes["read"]?.inFlight, 0)
    }

    /// A `writeWithoutTransaction` body that opens its own transaction, is ejected
    /// mid-statement, and SWALLOWS the error (as a self-managed importer's catch
    /// does) must not hand a connection with an open transaction back to the pool —
    /// otherwise the next write fails with "cannot start a transaction within a
    /// transaction" and the writer wedges. The safety net in `run` must roll it back.
    func testSwallowedEjectionInWriteWithoutTransactionDoesNotPoisonPool() throws {
        let store = try BoundedDatabase(path: path, readers: 1)
        try store.write { conn in
            try conn.execute(sql: """
                CREATE TABLE big(x INTEGER);
                INSERT INTO big(x)
                  WITH RECURSIVE seq(n) AS (SELECT 1 UNION ALL SELECT n + 1 FROM seq WHERE n < 1500)
                  SELECT n FROM seq;
                """)
        }
        XCTAssertNoThrow(
            try store.writeWithoutTransaction(deadline: .milliseconds(200)) { conn in
                try conn.execute(sql: "BEGIN")
                do {
                    // A pending write, then a runaway SELECT. Interrupting a WRITE
                    // statement makes SQLite auto-rollback the whole txn (autocommit
                    // returns to 1); interrupting a SELECT while a write is pending
                    // leaves the txn OPEN (autocommit stays 0) — the real
                    // connection-poisoning case the safety net exists to clean up.
                    try conn.execute(sql: "CREATE TABLE sink(n INTEGER)")
                    _ = try Int.fetchOne(conn, sql: "SELECT count(*) FROM big AS a, big AS b, big AS c")
                    try conn.execute(sql: "COMMIT")
                } catch {
                    // Swallow, exactly like a self-managed importer reporting the error.
                }
            }
        )
        // Without the safety net the connection returns to the pool mid-transaction,
        // so this fresh write throws "cannot start a transaction within a transaction".
        XCTAssertNoThrow(
            try store.write { conn in try conn.execute(sql: "CREATE TABLE after(x INTEGER)") }
        )
    }

    // MARK: - Busy timeout

    func testTheWriterAndAReaderHaveTheGivenBusyTimeout() throws {
        for readOnly in [false, true] {
            let store = try BoundedDatabase(path: path, busyTimeout: 1.5, readOnly: readOnly)
            let writer = try store.writer.writeWithoutTransaction { conn in
                try Int.fetchOne(conn, sql: "PRAGMA busy_timeout")
            }
            let reader = try store.read { conn in try Int.fetchOne(conn, sql: "PRAGMA busy_timeout") }
            XCTAssertEqual(writer, 1500, "the writer, readOnly: \(readOnly)")
            XCTAssertEqual(reader, 1500, "a reader, readOnly: \(readOnly)")
        }
    }

    // MARK: - Opening a locked file

    func testOpenTriesAgainWhenAnotherConnectionHoldsTheReservedLock() throws {
        let lock = try HeldWriteLock(path: path)
        defer { lock.release() }
        let opened = Counter()
        let store = try BoundedDatabase(path: path) { _ in
            // A second connection is opened only once the first has met the lock.
            if opened.increment() == 2 { lock.release() }
        }
        XCTAssertEqual(opened.value, 2)
        XCTAssertEqual(try store.read { conn in try String.fetchOne(conn, sql: "PRAGMA journal_mode") }, "wal")
    }

    func testOpenOfAFileThatStaysLockedFailsAfterTheBusyTimeout() throws {
        let lock = try HeldWriteLock(path: path)
        defer { lock.release() }
        let opened = Counter()
        let start = ContinuousClock.now
        XCTAssertThrowsError(try BoundedDatabase(path: path, busyTimeout: 0.2) { _ in opened.increment() }) {
            XCTAssertEqual(($0 as? DatabaseError)?.resultCode, .SQLITE_BUSY)
        }
        XCTAssertGreaterThanOrEqual(start.duration(to: .now), .milliseconds(200))
        XCTAssertGreaterThan(opened.value, 1)

        // SQLite keeps a closed connection's descriptor while another one in the process has a lock.
        lock.release()
        XCTAssertEqual(try openDescriptors(), 0, "a failed try left its connection open")
    }

    /// How many of this process's file descriptors are of the database file.
    private func openDescriptors() throws -> Int {
        var file = stat()
        guard stat(path, &file) == 0 else { throw CocoaError(.fileReadNoSuchFile) }
        return (0..<min(getdtablesize(), 10_240)).filter { descriptor in
            var open = stat()
            return fstat(descriptor, &open) == 0 && open.st_dev == file.st_dev && open.st_ino == file.st_ino
        }.count
    }

    // MARK: - Read-only

    /// The bytes of the main file and the WAL. The `-shm` file is left out on
    /// purpose: it is shared memory, and every WAL reader, read-only or not,
    /// records its read mark there.
    private func fileBytes() throws -> [Data] {
        try [path!, path! + "-wal"].map { try Data(contentsOf: URL(fileURLWithPath: $0)) }
    }

    /// An owner that keeps its pool open, as a running daemon does, so its
    /// committed rows are still in the WAL when the read-only pool opens.
    private func makeOwnerWithRows() throws -> BoundedDatabase {
        let owner = try BoundedDatabase(path: path)
        try owner.write { conn in
            try conn.execute(sql: "CREATE TABLE t(x INTEGER); INSERT INTO t VALUES (1), (2), (3)")
        }
        XCTAssertTrue(FileManager.default.fileExists(atPath: path + "-wal"), "the owner is in WAL mode")
        return owner
    }

    func testDefaultOpenIsReadWrite() throws {
        let store = try BoundedDatabase(path: path)
        XCTAssertFalse(store.isReadOnly)
    }

    func testReadOnlyReadsRowsFromAnExistingWALDatabase() throws {
        let owner = try makeOwnerWithRows()
        let reader = try BoundedDatabase(path: path, readOnly: true)
        XCTAssertTrue(reader.isReadOnly)

        let values = try reader.read { conn in try Int.fetchAll(conn, sql: "SELECT x FROM t ORDER BY x") }
        XCTAssertEqual(values, [1, 2, 3])

        // A row the owner commits later is visible to the next read.
        try owner.write { conn in try conn.execute(sql: "INSERT INTO t VALUES (4)") }
        let count = try reader.read { conn in try Int.fetchOne(conn, sql: "SELECT count(*) FROM t") }
        XCTAssertEqual(count, 4)
    }

    func testReadOnlyRefusesEveryWritePath() throws {
        let owner = try makeOwnerWithRows()
        let reader = try BoundedDatabase(path: path, readOnly: true)
        let refused = BoundedDatabaseError.readOnly(path: path)

        XCTAssertThrowsError(try reader.write { conn in try conn.execute(sql: "INSERT INTO t VALUES (9)") }) {
            XCTAssertEqual($0 as? BoundedDatabaseError, refused)
        }
        XCTAssertThrowsError(try reader.writeWithoutTransaction { conn in
            try conn.execute(sql: "INSERT INTO t VALUES (9)")
        }) {
            XCTAssertEqual($0 as? BoundedDatabaseError, refused)
        }
        // Nested inside a read, where a write would otherwise run inline.
        try reader.read { _ in
            XCTAssertThrowsError(try reader.write { conn in try conn.execute(sql: "INSERT INTO t VALUES (9)") }) {
                XCTAssertEqual($0 as? BoundedDatabaseError, refused)
            }
        }
        XCTAssertEqual(refused.errorDescription, "write refused: \(path!) was opened read-only")

        // The connections themselves are read-only too: SQL that writes, run
        // through the read lane or the raw GRDB writer, fails in SQLite.
        XCTAssertThrowsError(try reader.read { conn in try conn.execute(sql: "INSERT INTO t VALUES (9)") })
        XCTAssertThrowsError(try reader.writer.write { conn in try conn.execute(sql: "INSERT INTO t VALUES (9)") })

        let count = try owner.read { conn in try Int.fetchOne(conn, sql: "SELECT count(*) FROM t") }
        XCTAssertEqual(count, 3, "nothing was written")
    }

    func testReadOnlyLeavesTheFilesBytesUnchanged() throws {
        let owner = try makeOwnerWithRows()
        let before = try fileBytes()

        do {
            let reader = try BoundedDatabase(path: path, readers: 2, readOnly: true)
            for _ in 0..<5 {
                _ = try reader.read { conn in try Int.fetchAll(conn, sql: "SELECT x FROM t") }
            }
            _ = try? reader.write { conn in try conn.execute(sql: "INSERT INTO t VALUES (9)") }
        }   // the read-only pool closes here; a read-only connection never checkpoints

        XCTAssertEqual(try fileBytes(), before, "neither the database nor its WAL changed")
        withExtendedLifetime(owner) {}
    }
}

/// A connection that holds the RESERVED lock of a file that is not in WAL mode.
/// Another connection's switch to WAL fails at once while it does.
private final class HeldWriteLock: @unchecked Sendable {
    private let mutex = NSLock()
    private var connection: OpaquePointer?

    init(path: String) throws {
        guard sqlite3_open(path, &connection) == SQLITE_OK,
              sqlite3_exec(connection, "CREATE TABLE held(x); BEGIN IMMEDIATE", nil, nil, nil) == SQLITE_OK else {
            let message = String(cString: sqlite3_errmsg(connection))
            release()
            throw DatabaseError(message: message)
        }
    }

    /// Lets go of the lock and closes the connection. A second call does nothing.
    func release() {
        mutex.withLock {
            sqlite3_close(connection)
            connection = nil
        }
    }
}

/// Counts calls that may come from any thread.
private final class Counter: @unchecked Sendable {
    private let mutex = NSLock()
    private var count = 0

    var value: Int { mutex.withLock { count } }

    @discardableResult
    func increment() -> Int {
        mutex.withLock {
            count += 1
            return count
        }
    }
}
