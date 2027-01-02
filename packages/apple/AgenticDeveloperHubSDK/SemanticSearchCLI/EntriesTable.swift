import AgenticDeveloperHubSDKSemanticSearchStore
import Foundation
import GRDB

/// The command's own table: the metadata entries of each held document, one
/// row per entry. The fields are JSON because their names are the caller's.
enum EntriesTable {
    private static let name = "semantic_search_entries"

    /// Creates the table when it is missing. Removing a document from the
    /// engine's table removes its entries.
    static func create(_ conn: Database) throws {
        try conn.execute(sql: """
            CREATE TABLE IF NOT EXISTS \(name) (
                document_id TEXT NOT NULL
                    REFERENCES semantic_documents(document_id) ON DELETE CASCADE,
                position INTEGER NOT NULL,
                fields TEXT NOT NULL,
                PRIMARY KEY (document_id, position)
            )
            """)
    }

    /// Makes `entries` the whole list of a held document.
    static func replace(_ conn: Database, documentID: String, entries: [MetadataEntry]) throws {
        try conn.execute(sql: "DELETE FROM \(name) WHERE document_id = ?", arguments: [documentID])
        for (position, entry) in entries.enumerated() {
            try conn.execute(
                sql: "INSERT INTO \(name) (document_id, position, fields) VALUES (?, ?, ?)",
                arguments: [documentID, position, try JSONLine.encode(entry)])
        }
    }

    /// How many entries each document that has one holds, by the bytes of its id.
    static func counts(_ conn: Database) throws -> [Data: Int] {
        var counts: [Data: Int] = [:]
        let rows = try Row.fetchCursor(conn, sql: "SELECT document_id, count(*) AS entries FROM \(name) GROUP BY 1")
        while let row = try rows.next() { counts[Data((row["document_id"] as String).utf8)] = row["entries"] }
        return counts
    }

    /// Whether the table is there. It is missing in a database `index` never ran on.
    static func exists(_ conn: Database) throws -> Bool {
        try conn.tableExists(name)
    }

    /// Keeps the documents that have an entry passing `conditions`. The table
    /// must exist.
    static func filter(_ conditions: EntryConditions) -> SemanticSearchFilter {
        SemanticSearchFilter(
            documentIDsSQL: "SELECT document_id FROM \(name) WHERE \(conditions.sql)", arguments: conditions.arguments)
    }

    /// A document's entries that pass `conditions`, or all of them when it is
    /// nil, in the order they were indexed. None where the table is missing.
    static func entries(
        _ conn: Database, documentID: String, passing conditions: EntryConditions? = nil
    ) throws -> [MetadataEntry] {
        guard try exists(conn) else { return [] }
        let statement = try conn.cachedStatement(
            sql: "SELECT fields FROM \(name) WHERE document_id = ? AND \(conditions?.sql ?? "TRUE") ORDER BY position")
        let arguments = StatementArguments([documentID]) + (conditions?.arguments ?? StatementArguments())
        return try String.fetchAll(statement, arguments: arguments).map {
            try JSONDecoder().decode(MetadataEntry.self, from: Data($0.utf8))
        }
    }
}
