import Foundation
import SQLite3

public enum SchemaHistoryError: Error, Equatable, LocalizedError {
    /// A statement on the history table failed; the detail is SQLite's.
    case statementFailed(table: String, detail: String)

    public var errorDescription: String? {
        switch self {
        case let .statementFailed(table, detail):
            "the schema history in \(table) could not be read or written: \(detail)"
        }
    }
}

/// The schema-version ledger of one raw-sqlite store, kept in a table named
/// for that store so several stores can keep their tables in one file.
///
/// Every raw-sqlite store here (`ProjectDatabase`, `NotationsStore`,
/// `PartnerStore`) used to record its migrations in a table called
/// `schema_migrations` and read its version as `MAX(version)`. That was safe
/// only while each store had a file of its own: in an app's one database
/// (`AppDatabase`) the second store to open would read the first one's
/// version as its own and skip every migration it never ran. So each store
/// now names its own ledger — `projects_schema_migrations`,
/// `notations_schema_migrations`, `partner_schema_migrations` — with the same
/// two columns.
///
/// **Carrying an old ledger over.** A store's own legacy file
/// (`Projects.db`, `Notations.db`, `Partner.db`) still holds its history in
/// `schema_migrations`. ``prepare(on:)`` copies those rows into the store's
/// table the first time this build opens the file, under one rule: the store's
/// table does not exist yet, `schema_migrations` does, **and at least one of
/// the store's own tables (``ownedTables``) is already in the file**. The last
/// condition is what makes the copy safe in a shared file: there a
/// `schema_migrations` table could be another store's ledger, and a store
/// whose own tables are absent has never run a migration here, so nothing in
/// the file can be its history. (A file whose tables were copied in without
/// their ledger is the one case the rule cannot tell apart; the import that
/// builds an app's database moves each ledger into its namespaced table, so
/// it never leaves that shape.)
///
/// The old table is left where it is, never dropped: an older build opening
/// its own legacy file reads its version from it, and dropping it would send
/// that build back through every migration over tables that already exist.
///
/// **Keeping the old ledger current.** While a store owns its file (its own
/// `Projects.db`, `Notations.db` or `Partner.db`, never the app's shared
/// database), it passes `mirroringLegacy: true`: ``prepare(on:mirroringLegacy:)``
/// creates `schema_migrations` if the file has none and copies in any version
/// only the store's table holds, and ``record(_:on:mirroringLegacy:)`` writes
/// each new version to both. An older build reads `MAX(version)` from
/// `schema_migrations` and refuses a file newer than it knows; without the
/// mirror, a file this build created or migrated would read as older than it
/// is — or as empty — and that build would migrate over it. In a shared file
/// the mirror is off: there `schema_migrations` could be any store's, and no
/// older build opens that file.
public struct SchemaHistory: Sendable, Equatable {

    /// The ledger every raw-sqlite store shared before it had its own.
    public static let legacyTable = "schema_migrations"

    /// This store's ledger, e.g. `projects_schema_migrations`.
    public let table: String

    /// Tables only this store creates, from its first migration. Their
    /// presence beside a legacy `schema_migrations` is what says that ledger
    /// is this store's (see the type's documentation).
    public let ownedTables: [String]

    public init(table: String, ownedTables: [String]) {
        precondition(table != Self.legacyTable, "a store's history needs a table of its own")
        precondition(!ownedTables.isEmpty, "the carry-over rule needs at least one table to recognise the store by")
        self.table = table
        self.ownedTables = ownedTables
    }

    /// Creates the ledger and, the first time, carries the legacy one over.
    /// With `mirroringLegacy` (the store owns its file), also makes sure
    /// `schema_migrations` exists and holds every version the store's table
    /// does (see the type's documentation). Run inside the store's migration
    /// transaction, so a failure leaves the file as it was.
    public func prepare(on connection: OpaquePointer?, mirroringLegacy: Bool = false) throws {
        let isNew = try !tableExists(table, on: connection)
        try execute(Self.createLedger(named: table), on: connection)
        // Decided before the mirror creates `schema_migrations`, so a fresh
        // file's new, empty legacy table is never mistaken for a history.
        if isNew, try shouldCarryOverLegacy(on: connection) {
            try execute("""
                INSERT OR IGNORE INTO \(table) (version, applied_at)
                SELECT version, applied_at FROM \(Self.legacyTable)
                """, on: connection)
        }
        guard mirroringLegacy else { return }
        try execute(Self.createLedger(named: Self.legacyTable), on: connection)
        try execute("""
            INSERT OR IGNORE INTO \(Self.legacyTable) (version, applied_at)
            SELECT version, applied_at FROM \(table)
            """, on: connection)
    }

    /// Both ledgers have this shape: the store's own, and the legacy one
    /// every raw-sqlite store created before it had its own.
    private static func createLedger(named name: String) -> String {
        """
        CREATE TABLE IF NOT EXISTS \(name) (
            version INTEGER PRIMARY KEY,
            applied_at TEXT NOT NULL DEFAULT (datetime('now'))
        )
        """
    }

    /// Whether ``prepare(on:)`` would copy the legacy ledger: the rule in the
    /// type's documentation, minus "the store's table does not exist yet",
    /// which `prepare` checks itself.
    func shouldCarryOverLegacy(on connection: OpaquePointer?) throws -> Bool {
        guard try tableExists(Self.legacyTable, on: connection) else { return false }
        for owned in ownedTables where try tableExists(owned, on: connection) {
            return true
        }
        return false
    }

    /// The newest version recorded, 0 for none.
    public func version(on connection: OpaquePointer?) throws -> Int {
        Int(try integer("SELECT COALESCE(MAX(version), 0) FROM \(table)", on: connection))
    }

    /// Records `version` as applied; with `mirroringLegacy` (the store owns
    /// its file), in `schema_migrations` too, so an older build sees it.
    /// `OR IGNORE` there because a migration re-run after its own row went
    /// missing finds the legacy row still in place.
    public func record(_ version: Int, on connection: OpaquePointer?, mirroringLegacy: Bool = false) throws {
        try execute("INSERT INTO \(table) (version) VALUES (\(version))", on: connection)
        guard mirroringLegacy else { return }
        try execute("INSERT OR IGNORE INTO \(Self.legacyTable) (version) VALUES (\(version))", on: connection)
    }

    // MARK: - SQLite

    private func tableExists(_ name: String, on connection: OpaquePointer?) throws -> Bool {
        var statement: OpaquePointer?
        defer { sqlite3_finalize(statement) }
        let sql = "SELECT COUNT(*) FROM sqlite_master WHERE type = 'table' AND name = ?"
        guard sqlite3_prepare_v2(connection, sql, -1, &statement, nil) == SQLITE_OK else {
            throw failure(connection)
        }
        sqlite3_bind_text(statement, 1, name, -1, unsafeBitCast(-1, to: sqlite3_destructor_type.self))
        guard sqlite3_step(statement) == SQLITE_ROW else { throw failure(connection) }
        return sqlite3_column_int64(statement, 0) > 0
    }

    private func integer(_ sql: String, on connection: OpaquePointer?) throws -> Int64 {
        var statement: OpaquePointer?
        defer { sqlite3_finalize(statement) }
        guard sqlite3_prepare_v2(connection, sql, -1, &statement, nil) == SQLITE_OK else {
            throw failure(connection)
        }
        // Not "no row means 0": a read that failed rather than found nothing
        // would report a fresh store and re-run every migration over a
        // populated one.
        guard sqlite3_step(statement) == SQLITE_ROW else { throw failure(connection) }
        return sqlite3_column_int64(statement, 0)
    }

    private func execute(_ sql: String, on connection: OpaquePointer?) throws {
        var message: UnsafeMutablePointer<CChar>?
        guard sqlite3_exec(connection, sql, nil, nil, &message) == SQLITE_OK else {
            let detail = message.map { String(cString: $0) } ?? "unknown error"
            sqlite3_free(message)
            throw SchemaHistoryError.statementFailed(table: table, detail: detail)
        }
    }

    private func failure(_ connection: OpaquePointer?) -> SchemaHistoryError {
        .statementFailed(table: table, detail: String(cString: sqlite3_errmsg(connection)))
    }
}
