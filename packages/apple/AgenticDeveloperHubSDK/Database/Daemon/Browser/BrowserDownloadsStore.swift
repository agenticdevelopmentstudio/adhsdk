#if canImport(AgenticDeveloperHubSDKCore)
//
//  BrowserDownloadsStore.swift
//  AgenticDeveloperHubSDK
//

import Darwin
import Foundation
import GRDB

/// Where a download stands. A download is `running` from the moment the
/// browser adopts it until it ends one of the other three ways.
public enum BrowserDownloadState: String, Sendable, CaseIterable, Equatable {
    case running
    case finished
    case canceled
    case failed

    /// Whether the download has ended, one way or another.
    public var hasEnded: Bool { self != .running }
}

/// One download the browser made: the history entry the Downloads window
/// lists and the manager keeps up to date while it runs.
public struct BrowserDownloadEntry: Equatable, Sendable, Identifiable {
    /// The download's id, the same one the download manager knows it by, so
    /// a live download and its history entry are one thing to every reader.
    public let id: UUID
    /// The file's name: the name the server suggested until a destination is
    /// chosen, then the destination's own last component.
    public var fileName: String
    /// Where the file is (or was being) written; `nil` until the browser has
    /// chosen a destination, and for a download refused before it had one.
    public var destinationPath: String?
    /// The address the download came from.
    public var sourceURL: URL?
    public var startedAt: Date
    /// When it finished, was canceled or failed; `nil` while it runs.
    public var endedAt: Date?
    public var state: BrowserDownloadState
    /// Bytes written so far (all of them, once finished).
    public var receivedBytes: Int64
    /// The size the server announced; `nil` when it announced none.
    public var expectedBytes: Int64?

    public init(
        id: UUID = UUID(),
        fileName: String,
        destinationPath: String? = nil,
        sourceURL: URL?,
        startedAt: Date = Date(),
        endedAt: Date? = nil,
        state: BrowserDownloadState = .running,
        receivedBytes: Int64 = 0,
        expectedBytes: Int64? = nil
    ) {
        self.id = id
        self.fileName = fileName
        self.destinationPath = destinationPath
        self.sourceURL = sourceURL
        self.startedAt = startedAt
        self.endedAt = endedAt
        self.state = state
        self.receivedBytes = receivedBytes
        self.expectedBytes = expectedBytes
    }
}

/// The browser's download history: one row per download, as tables in the
/// app's one database (`ADWeb.db` in ADWeb), with its own GRDB migration.
///
/// The store only ever deletes rows. Removing an entry, or clearing the
/// ended ones, never touches the file it names: the files are the user's.
///
/// A row is written `running` with the process that owns it. When the store
/// opens, a `running` row whose process is gone (a crash, a forced quit), is
/// this very process (which owns nothing yet: its pid was reused), or is some
/// other program that now has the pid, is marked `failed`, since nothing will
/// ever finish it; a row another live copy of the app owns is left to that
/// copy (Debug builds run several copies over one file).
///
/// Every method here runs on the caller's thread and returns when the file
/// has answered; callers on the main actor go through
/// ``BrowserDownloadsStoring``, whose async methods run off it.
public final class BrowserDownloadsStore: @unchecked Sendable {

    /// Posted, with the store as its object, after every committed write.
    public static let didChangeNotification = Notification.Name.browserDownloadsDidChange

    /// The store's migration, named for the store: GRDB's `grdb_migrations`
    /// is one ledger for every GRDB store in the shared file.
    static let firstMigrationID = "browser-downloads-v1"

    /// The one table's name.
    public static let tableName = "browser_download"

    public let databasePath: String
    private let database: BoundedDatabase
    /// The process the store writes as the owner of each running row.
    private let ownerPID: Int32
    /// How many stale `running` rows the open marked `failed`. For tests and
    /// the launch log.
    public private(set) var staleEntriesFailedAtOpen = 0

    /// Opens the store as tables in the app's one database, whose pool
    /// `database` is, migrating its own table and leaving the rest of the
    /// file alone, then fails the stale running rows.
    ///
    /// - Parameters:
    ///   - ownerPID: The process recorded as each new row's owner; this
    ///     process by default. A test passes another to stand in for a
    ///     second copy of the app.
    ///   - isLiveAppCopy: Whether a pid names a running copy of this app.
    ///     ``isLiveAppCopy(_:)`` by default; a test injects its own.
    ///   - now: The time a stale row is marked as having ended.
    public init(
        database: BoundedDatabase,
        ownerPID: Int32 = ProcessInfo.processInfo.processIdentifier,
        isLiveAppCopy: (Int32) -> Bool = BrowserDownloadsStore.isLiveAppCopy,
        now: Date = Date()
    ) throws {
        self.databasePath = database.path
        self.database = database
        self.ownerPID = ownerPID
        try Self.migrator().migrate(database.writer)
        staleEntriesFailedAtOpen = try database.write { connection in
            let owners = try Row.fetchAll(connection, sql: """
                SELECT id, owner_pid FROM \(Self.tableName) WHERE state = ?
            """, arguments: [BrowserDownloadState.running.rawValue])
            var failed = 0
            for row in owners {
                let pid: Int32? = row["owner_pid"]
                if let pid, pid != ownerPID, isLiveAppCopy(pid) { continue }
                try connection.execute(sql: """
                    UPDATE \(Self.tableName) SET state = ?, ended_at = ? WHERE id = ?
                """, arguments: [BrowserDownloadState.failed.rawValue, now.timeIntervalSince1970, row["id"] as String])
                failed += 1
            }
            return failed
        }
        if staleEntriesFailedAtOpen > 0 { changed() }
    }

    /// Opens the store in a file of its own at `path`, for tests and tools.
    public convenience init(path: String) throws {
        let directory = (path as NSString).deletingLastPathComponent
        if !directory.isEmpty {
            try FileManager.default.createDirectory(atPath: directory, withIntermediateDirectories: true)
        }
        try self.init(database: BoundedDatabase(path: path))
    }

    /// Whether `pid` names a live process: `kill(pid, 0)` succeeds, or
    /// refuses only for permission, which still means the process exists.
    public static func isProcessAlive(_ pid: Int32) -> Bool {
        guard pid > 0 else { return false }
        return kill(pid, 0) == 0 || errno == EPERM
    }

    /// Whether `pid` names a running copy of this app, not merely a live
    /// process: a pid outlives its process and is handed to the next one, so
    /// a row whose owner crashed would otherwise stay `running` for as long
    /// as some unrelated program held the number. The process's executable
    /// (`proc_pidpath`) must be this app's: the same bundle identifier when
    /// both are app bundles, else the same executable name.
    public static func isLiveAppCopy(_ pid: Int32) -> Bool {
        guard isProcessAlive(pid), let path = executablePath(of: pid),
              let own = executablePath(of: getpid()) else { return false }
        return appIdentity(ofExecutable: path) == appIdentity(ofExecutable: own)
    }

    /// The executable a process runs, or `nil` when it cannot be read (gone,
    /// or not ours to inspect).
    static func executablePath(of pid: Int32) -> String? {
        guard pid > 0 else { return nil }
        var buffer = [CChar](repeating: 0, count: 4 * Int(MAXPATHLEN))
        let length = proc_pidpath(pid, &buffer, UInt32(buffer.count))
        guard length > 0 else { return nil }
        return String(bytes: buffer.prefix(Int(length)).map { UInt8(bitPattern: $0) }, encoding: .utf8)
    }

    /// What makes two executables the same app: the bundle identifier of the
    /// `.app` whose `Contents/MacOS` holds it (so every Debug copy of the app,
    /// from whichever worktree, is one app), else its file name (a test
    /// runner, a tool).
    static func appIdentity(ofExecutable path: String) -> String {
        let executable = URL(fileURLWithPath: path)
        let macOS = executable.deletingLastPathComponent()
        let contents = macOS.deletingLastPathComponent()
        let bundle = contents.deletingLastPathComponent()
        if macOS.lastPathComponent == "MacOS", contents.lastPathComponent == "Contents",
           bundle.pathExtension == "app", let identifier = Bundle(url: bundle)?.bundleIdentifier {
            return "bundle:\(identifier)"
        }
        return "executable:\(executable.lastPathComponent)"
    }

    private static func migrator() -> DatabaseMigrator {
        var migrator = DatabaseMigrator()
        migrator.registerMigration(firstMigrationID) { connection in
            try connection.execute(sql: """
                CREATE TABLE \(tableName) (
                    id TEXT PRIMARY KEY NOT NULL,
                    file_name TEXT NOT NULL,
                    destination_path TEXT,
                    source_url TEXT,
                    started_at REAL NOT NULL,
                    ended_at REAL,
                    state TEXT NOT NULL,
                    received_bytes INTEGER NOT NULL DEFAULT 0,
                    expected_bytes INTEGER,
                    owner_pid INTEGER
                )
            """)
            try connection.execute(
                sql: "CREATE INDEX \(tableName)_started_at ON \(tableName) (started_at DESC)")
        }
        return migrator
    }

    private func changed() {
        NotificationCenter.default.post(name: Self.didChangeNotification, object: self)
    }

    /// Runs `work` against the store off the caller's thread, for a caller on
    /// the main actor: a WAL commit waits on the disk.
    public func perform<T: Sendable>(
        _ work: @escaping @Sendable (BrowserDownloadsStore) throws -> T
    ) async throws -> T {
        let store = self
        return try await Task.detached(priority: .utility) { try work(store) }.value
    }

    // MARK: - Writing

    /// Records a new download, or replaces the row with its id: the manager
    /// writes the whole entry each time it changes (a destination chosen,
    /// progress, the end), so a write that lands late never leaves a row
    /// half-updated. A running row is owned by this process.
    public func save(_ entry: BrowserDownloadEntry) throws {
        try database.write { connection in
            try connection.execute(sql: """
                INSERT INTO \(Self.tableName)
                    (id, file_name, destination_path, source_url, started_at, ended_at, state,
                     received_bytes, expected_bytes, owner_pid)
                VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?)
                ON CONFLICT(id) DO UPDATE SET
                    file_name = excluded.file_name,
                    destination_path = excluded.destination_path,
                    source_url = excluded.source_url,
                    started_at = excluded.started_at,
                    ended_at = excluded.ended_at,
                    state = excluded.state,
                    received_bytes = excluded.received_bytes,
                    expected_bytes = excluded.expected_bytes,
                    owner_pid = excluded.owner_pid
            """, arguments: [
                entry.id.uuidString, entry.fileName, entry.destinationPath, entry.sourceURL?.absoluteString,
                entry.startedAt.timeIntervalSince1970, entry.endedAt?.timeIntervalSince1970,
                entry.state.rawValue, entry.receivedBytes, entry.expectedBytes,
                entry.state == .running ? Int64(ownerPID) : nil
            ])
        }
        changed()
    }

    /// Drops one entry. The file it names stays on disk.
    public func remove(id: UUID) throws {
        try database.write { connection in
            try connection.execute(sql: "DELETE FROM \(Self.tableName) WHERE id = ?", arguments: [id.uuidString])
        }
        changed()
    }

    /// Drops every entry that has ended (`Clear all`), leaving the running
    /// ones. The files stay on disk.
    public func removeEnded() throws {
        try database.write { connection in
            try connection.execute(
                sql: "DELETE FROM \(Self.tableName) WHERE state != ?",
                arguments: [BrowserDownloadState.running.rawValue])
        }
        changed()
    }

    // MARK: - Reading

    public func entry(id: UUID) throws -> BrowserDownloadEntry? {
        try database.read { connection in
            try Row.fetchOne(
                connection, sql: "SELECT * FROM \(Self.tableName) WHERE id = ?", arguments: [id.uuidString]
            ).flatMap(Self.entry(from:))
        }
    }

    /// The latest entries, newest first.
    public func recent(limit: Int = 500) throws -> [BrowserDownloadEntry] {
        try database.read { connection in
            try Row.fetchAll(connection, sql: """
                SELECT * FROM \(Self.tableName) ORDER BY started_at DESC, rowid DESC LIMIT ?
            """, arguments: [limit]).compactMap(Self.entry(from:))
        }
    }

    /// Entries whose file name or source address contains `text`, ignoring
    /// case (Unicode case, not only ASCII as SQL's `LIKE` would), newest
    /// first. An empty `text` matches every entry.
    public func search(_ text: String, limit: Int = 500) throws -> [BrowserDownloadEntry] {
        let needle = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !needle.isEmpty else { return try recent(limit: limit) }
        let all = try database.read { connection in
            try Row.fetchAll(connection, sql: """
                SELECT * FROM \(Self.tableName) ORDER BY started_at DESC, rowid DESC
            """).compactMap(Self.entry(from:))
        }
        return Array(all.lazy.filter { Self.matches($0, needle) }.prefix(limit))
    }

    static func matches(_ entry: BrowserDownloadEntry, _ needle: String) -> Bool {
        let options: String.CompareOptions = [.caseInsensitive]
        if entry.fileName.range(of: needle, options: options) != nil { return true }
        if let url = entry.sourceURL?.absoluteString, url.range(of: needle, options: options) != nil { return true }
        return false
    }

    /// The owner of each `running` row that names one, by entry id: what a
    /// reader needs to tell a download another live copy of the app is
    /// running from one nothing will finish.
    public func runningOwners() throws -> [UUID: Int32] {
        try database.read { connection in
            let rows = try Row.fetchAll(connection, sql: """
                SELECT id, owner_pid FROM \(Self.tableName) WHERE state = ? AND owner_pid IS NOT NULL
            """, arguments: [BrowserDownloadState.running.rawValue])
            var owners: [UUID: Int32] = [:]
            for row in rows {
                guard let id = UUID(uuidString: row["id"]), let pid: Int32 = row["owner_pid"] else { continue }
                owners[id] = pid
            }
            return owners
        }
    }

    public func count() throws -> Int {
        try database.read { connection in
            try Int.fetchOne(connection, sql: "SELECT COUNT(*) FROM \(Self.tableName)") ?? 0
        }
    }

    /// A row whose id or state no longer parses is skipped, not fatal.
    private static func entry(from row: Row) -> BrowserDownloadEntry? {
        guard let id = UUID(uuidString: row["id"]),
              let state = BrowserDownloadState(rawValue: row["state"]) else { return nil }
        let source: String? = row["source_url"]
        let ended: Double? = row["ended_at"]
        return BrowserDownloadEntry(
            id: id,
            fileName: row["file_name"],
            destinationPath: row["destination_path"],
            sourceURL: source.flatMap { URL(string: $0) },
            startedAt: Date(timeIntervalSince1970: row["started_at"]),
            endedAt: ended.map { Date(timeIntervalSince1970: $0) },
            state: state,
            receivedBytes: row["received_bytes"],
            expectedBytes: row["expected_bytes"]
        )
    }
}

extension BrowserDownloadsStore: BrowserDownloadsStoring {
    public func save(_ entry: BrowserDownloadEntry) async throws {
        try await perform { try $0.save(entry) }
    }

    public func remove(id: UUID) async throws {
        try await perform { try $0.remove(id: id) }
    }

    public func removeEnded() async throws {
        try await perform { try $0.removeEnded() }
    }

    public func entry(id: UUID) async throws -> BrowserDownloadEntry? {
        try await perform { try $0.entry(id: id) }
    }

    public func recent(limit: Int) async throws -> [BrowserDownloadEntry] {
        try await perform { try $0.recent(limit: limit) }
    }

    public func search(_ text: String, limit: Int) async throws -> [BrowserDownloadEntry] {
        try await perform { try $0.search(text, limit: limit) }
    }

    public func runningOwners() async throws -> [UUID: Int32] {
        try await perform { try $0.runningOwners() }
    }
}
#endif
