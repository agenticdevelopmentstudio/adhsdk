import AgenticDeveloperHubSDKDatabase
import Foundation
import GRDB

/// Reads and checks the whole of `index`'s stdin, before anything is changed.
enum IndexInput {
    /// The documents on `input`, or a failure that names the first line that
    /// cannot be used. `database` is read only when a line gives no content.
    static func read(
        _ input: some Sequence<Data>, database: String
    ) throws(SearchCommandFailure) -> [IndexLine] {
        let decoder = JSONDecoder()
        var lines: [IndexLine] = []
        var ids = Set<Data>()
        var heldTitles: [Data: Data]?
        for (offset, json) in input.enumerated() {
            func refused(_ reason: String) -> SearchCommandFailure {
                SearchCommandFailure(.badInput, "line \(offset + 1): \(reason)")
            }
            // The decoder would also read UTF-16 and UTF-32, which hold zero bytes here.
            guard String(validating: json, as: UTF8.self) != nil, !json.contains(0) else {
                throw refused("not JSON in UTF-8")
            }
            let line: IndexLine
            let repeatedKey: String?
            do {
                line = try decoder.decode(IndexLine.self, from: json)
                repeatedKey = try RepeatedKey.first(in: json)
            } catch {
                throw refused("not a document: \(error)")
            }
            if let repeatedKey { throw refused("one object gives the key '\(repeatedKey)' twice") }
            if line.id.isEmpty { throw refused("the id is empty") }
            if line.entries.contains(where: { $0.keys.contains("") }) { throw refused("a field name is empty") }
            if !ids.insert(Data(line.id.utf8)).inserted { throw refused("the id '\(line.id)' was already given") }
            if line.content == nil {
                if heldTitles == nil { heldTitles = try Self.heldTitles(in: database) }
                guard let held = heldTitles?[Data(line.id.utf8)] else {
                    throw refused("no content, and no document '\(line.id)' is held")
                }
                guard held == Data(line.title.utf8) else {
                    throw refused("no content, and '\(line.id)' is held under another title")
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
            // Not `readOnly`: SQLite refuses to open a database in WAL mode that
            // way when no other process has it open.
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
