import Foundation
import GRDB

/// The conditions of one query, as the SQL that says whether an entry passes
/// all of them. The documents a search finds and the entries a hit carries are
/// both chosen by this text, in two reads: what `index` commits between them is
/// in the second alone.
struct EntryConditions {
    /// A condition on `fields`, the JSON object that holds an entry.
    let sql: String
    let arguments: StatementArguments

    /// The first and the last value a field may have; an empty one is no bound.
    struct Bounds {
        let first: String
        let last: String
    }

    /// Nil when nothing in `lists` or `ranges` narrows. `lists` gives the
    /// values each field may have.
    init?(lists: [String: [String]], ranges: [String: Bounds]) throws {
        var parts: [String] = []
        var arguments = StatementArguments()
        for (field, values) in lists where !values.isEmpty {
            // One argument whatever the number of values, which SQLite limits.
            parts.append("""
                EXISTS (SELECT 1 FROM json_each(fields)
                        WHERE key = ? AND value IN (SELECT value FROM json_each(?)))
                """)
            arguments += [field, try JSONLine.encode(values)]
        }
        for (field, bounds) in ranges {
            for (bound, outside) in [(bounds.first, "<"), (bounds.last, ">")] where !bound.isEmpty {
                // As blobs: SQLite's length of a text stops at U+0000.
                parts.append("""
                    NOT EXISTS (SELECT 1 FROM json_each(fields)
                                WHERE key = ? AND value != ''
                                AND substr(CAST(value AS BLOB), 1, length(?)) \(outside) ?)
                    """)
                arguments += [field, Data(bound.utf8), Data(bound.utf8)]
            }
        }
        guard !parts.isEmpty else { return nil }
        sql = "(\(parts.joined(separator: " AND ")))"
        self.arguments = arguments
    }
}
