import AgenticDeveloperHubSDKSemanticSearch
import Foundation

/// A query that passed every check.
struct CheckedQuery {
    let id: String
    let text: String
    let terms: [String]
    let mode: SearchMode
    let limit: Int
    /// Nil when nothing narrows the query.
    let conditions: EntryConditions?
}

/// Reads and checks the whole of `search`'s stdin, before any query is answered.
enum QueryInput {
    private static let limits = 1...200

    /// The queries on `input`, or a failure that names the first line that
    /// cannot be used.
    static func read(_ input: some Sequence<Data>) throws(SearchCommandFailure) -> [CheckedQuery] {
        var queries: [CheckedQuery] = []
        var ids = GivenIDs()
        for (offset, json) in input.enumerated() {
            let inputLine = InputLine(number: offset + 1, json: json)
            let line = try inputLine.decode(QueryLine.self, as: "a query")
            try ids.add(line.id, of: inputLine)
            queries.append(try checked(line, of: inputLine))
        }
        return queries
    }

    private static func checked(
        _ line: QueryLine, of inputLine: InputLine
    ) throws(SearchCommandFailure) -> CheckedQuery {
        let text = searchable(line.text)
        if text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty { throw inputLine.refused("the text is blank") }
        guard let mode = SearchMode(rawValue: line.mode) else {
            throw inputLine.refused("the mode '\(line.mode)' is not keyword, semantic or combined")
        }
        guard limits.contains(line.limit) else {
            throw inputLine.refused("the limit \(line.limit) is not from \(limits.lowerBound) to \(limits.upperBound)")
        }
        if line.lists.keys.contains("") || line.ranges.keys.contains("") {
            throw inputLine.refused("a field name is empty")
        }
        let conditions: EntryConditions?
        do {
            conditions = try EntryConditions(lists: line.lists, ranges: line.ranges)
        } catch {
            throw inputLine.refused("its conditions cannot be used: \(error)")
        }
        return CheckedQuery(
            id: line.id, text: text, terms: line.terms.map(searchable), mode: mode, limit: line.limit,
            conditions: conditions)
    }

    /// `text` with a space for each U+0000, at which SQLite ends a full-text query.
    private static func searchable(_ text: String) -> String {
        text.replacingOccurrences(of: "\0", with: " ")
    }
}
