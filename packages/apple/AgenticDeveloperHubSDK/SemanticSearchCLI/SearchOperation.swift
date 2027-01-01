import AgenticDeveloperHubSDKDatabase
import AgenticDeveloperHubSDKSemanticSearch
import AgenticDeveloperHubSDKSemanticSearchStore
import Foundation
import GRDB

/// `search`: answers each query on stdin with one line.
enum SearchOperation {
    /// The least a list is read to before lists are fused: the engine's
    /// reciprocal rank fusion refuses one of `shortListLimit` or less.
    private static let shortestFusedList = 2 * SearchFusion.shortListLimit

    static func run(
        _ arguments: SearchArguments, input: some Sequence<Data>, output: (String) -> Void,
        makeEmbedder: SearchCommand.EmbedderFactory
    ) async throws(SearchCommandFailure) {
        let queries = try QueryInput.read(input)
        let embedder = try await embedder(for: queries, arguments, makeEmbedder)
        do {
            let results = try await answer(
                queries, in: BoundedDatabase(path: arguments.database), embedder: embedder)
            // All encoded before the first is printed: a failed run prints no answer.
            try results.map { try JSONLine.encode($0) }.forEach(output)
        } catch let failure as ModelFailure {
            throw SearchCommandFailure(
                .model, "the model at \(arguments.model ?? "") failed on a query: \(failure.reason)")
        } catch {
            throw SearchCommandFailure(.database, "cannot search the database at \(arguments.database): \(error)")
        }
    }

    /// The model, or nil when every query is a keyword query.
    private static func embedder(
        for queries: [CheckedQuery], _ arguments: SearchArguments, _ makeEmbedder: SearchCommand.EmbedderFactory
    ) async throws(SearchCommandFailure) -> CheckedEmbedder? {
        guard let query = queries.first(where: { $0.mode != .keyword }) else { return nil }
        guard let model = arguments.model else {
            throw SearchCommandFailure(
                .badInput, "the query '\(query.id)' is \(query.mode.rawValue), which needs --model PATH")
        }
        return try await CheckedEmbedder.load(model, with: makeEmbedder)
    }

    private static func answer(
        _ queries: [CheckedQuery], in database: BoundedDatabase, embedder: CheckedEmbedder?
    ) async throws -> [SearchResultLine] {
        let (hasDocuments, hasEntries) = try database.read { conn in
            (try conn.tableExists("semantic_documents"), try EntriesTable.exists(conn))
        }
        // The store would create the engine's tables in a database without them.
        guard hasDocuments else { return queries.map { SearchResultLine(id: $0.id, hits: []) } }

        let store = try SemanticSearchStore(database: database, embedder: embedder)
        var results: [SearchResultLine] = []
        for query in queries {
            // Without the entries table no document passes a condition.
            let found = query.conditions != nil && !hasEntries ? [] : try await hits(for: query, in: store)
            results.append(SearchResultLine(id: query.id, hits: try lines(for: found, of: query, in: database)))
        }
        return results
    }

    private static func hits(
        for query: CheckedQuery, in store: SemanticSearchStore
    ) async throws -> [SemanticSearchHit] {
        let filter = query.conditions.map(EntriesTable.filter)
        guard query.mode == .combined else {
            return try await store.search(query.text, mode: query.mode, limit: query.limit, filter: filter)
        }
        let length = max(query.limit, shortestFusedList)
        var lists = [try await store.search(query.text, mode: .semantic, limit: length, filter: filter)]
        for text in [query.text] + query.terms {
            lists.append(try await store.search(text, mode: .keyword, limit: length, filter: filter))
        }
        // Keyed by the id's bytes: as Swift strings, two ids that differ only
        // in Unicode normalization would be one document.
        let fused = try SearchFusion.reciprocalRankFusion(lists, limit: length) {
            Data($0.documentID.utf8).base64EncodedString()
        }
        return Array(fused.prefix(query.limit))
    }

    private static func lines(
        for hits: [SemanticSearchHit], of query: CheckedQuery, in database: BoundedDatabase
    ) throws -> [SearchHitLine] {
        try database.read { conn in
            try hits.map { hit in
                SearchHitLine(
                    documentID: hit.documentID, chunk: hit.chunkIndex, similarity: hit.similarity,
                    content: hit.content,
                    entries: try EntriesTable.entries(conn, documentID: hit.documentID, passing: query.conditions))
            }
        }
    }
}
