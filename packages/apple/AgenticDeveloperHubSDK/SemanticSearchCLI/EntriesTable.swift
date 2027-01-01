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

    /// A document's entries in the order they were indexed. None where the
    /// table is missing, as in a database `index` never ran on.
    static func entries(_ conn: Database, documentID: String) throws -> [MetadataEntry] {
        guard try conn.tableExists(name) else { return [] }
        let statement = try conn.cachedStatement(
            sql: "SELECT fields FROM \(name) WHERE document_id = ? ORDER BY position")
        return try String.fetchAll(statement, arguments: [documentID]).map {
            try JSONDecoder().decode(MetadataEntry.self, from: Data($0.utf8))
        }
    }
}
