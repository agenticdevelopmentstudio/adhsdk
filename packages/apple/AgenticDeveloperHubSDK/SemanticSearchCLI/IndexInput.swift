import AgenticDeveloperHubSDKDatabase
import Foundation
import GRDB

/// Reads and checks the whole of `index`'s stdin, before anything is changed.
enum IndexInput {
    /// The documents on `input`, or a failure that names the first line that
    /// cannot be used. `database` is read only when a line gives no content.
    static func read(
        _ input: () throws -> Data?, database: String
    ) throws(SearchCommandFailure) -> [IndexLine] {
        var lines: [IndexLine] = []
        var ids = GivenIDs()
        var heldTitles: [Data: Data]?
        try InputLine.forEach(of: input) { inputLine throws(SearchCommandFailure) in
            let line = try inputLine.decode(IndexLine.self, as: "a document")
            try ids.add(line.id, of: inputLine)
            if line.entries.contains(where: { $0.keys.contains("") }) {
                throw inputLine.refused("a field name is empty")
            }
            if line.content == nil {
                if heldTitles == nil { heldTitles = try Self.heldTitles(in: database) }
                guard let held = heldTitles?[Data(line.id.utf8)] else {
                    throw inputLine.refused("no content, and no document '\(line.id)' is held")
                }
                guard held == Data(line.title.utf8) else {
                    throw inputLine.refused("no content, and '\(line.id)' is held under another title")
                }
            }
            lines.append(line)
        }
        return lines
    }

    /// Each held document's title by its id. Both are bytes, because Swift
    /// takes two strings that differ only in Unicode normalization for equal
    /// and the database does not.
    private static func heldTitles(in path: String) throws(SearchCommandFailure) -> [Data: Data] {
        guard FileManager.default.fileExists(atPath: path) else { return [:] }
        do {
            // Not `readOnly`: a read-only open of a database in WAL mode fails
            // when its `-wal` and `-shm` files are missing, as they are beside a
            // copy of the database file alone.
            return try BoundedDatabase(path: path).read { conn in
                guard try conn.tableExists("semantic_documents") else { return [:] }
                var titles: [Data: Data] = [:]
                let rows = try Row.fetchCursor(conn, sql: "SELECT document_id, title FROM semantic_documents")
                while let row = try rows.next() {
                    titles[Data((row["document_id"] as String).utf8)] = Data((row["title"] as String).utf8)
                }
                return titles
            }
        } catch {
            throw SearchCommandFailure(.database, "cannot read the database at \(path): \(error)")
        }
    }
}
