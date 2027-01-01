import AgenticDeveloperHubSDKDatabase
import AgenticDeveloperHubSDKSemanticSearch
import AgenticDeveloperHubSDKSemanticSearchStore
import Foundation
import GRDB

/// `status`: what the database holds and, with `--model`, whether the model
/// loads and how many passages still wait for its vector. With `--ids`, every
/// held document follows.
enum StatusOperation {
    static func run(
        _ arguments: SearchArguments, output: (String) -> Void, makeEmbedder: SearchCommand.EmbedderFactory
    ) async throws(SearchCommandFailure) {
        let database: BoundedDatabase
        do {
            database = try BoundedDatabase(path: arguments.database)
        } catch {
            throw SearchCommandFailure(.database, "cannot open the database at \(arguments.database): \(error)")
        }

        // A model that does not load is part of the answer, not a failure.
        var embedder: (any TextEmbedder)?
        var model = "no --model given"
        if let directory = arguments.model {
            do {
                embedder = try await makeEmbedder(URL(fileURLWithPath: directory))
                model = "ok"
            } catch {
                model = String(describing: error)
            }
        }

        do {
            let status = try read(database, embedder: embedder, model: model)
            let held = arguments.ids ? try heldDocuments(database) : []
            // All encoded before the first is printed: a failed run prints no answer.
            let lines = try [JSONLine.encode(status)] + held.map { try JSONLine.encode($0) }
            lines.forEach(output)
        } catch {
            throw SearchCommandFailure(.database, "cannot read the database at \(arguments.database): \(error)")
        }
    }

    private static func read(
        _ database: BoundedDatabase, embedder: (any TextEmbedder)?, model: String
    ) throws -> StatusLine {
        let store = try SemanticSearchStore(database: database, embedder: embedder)
        let (documents, passages) = try database.read { conn in
            (try Int.fetchOne(conn, sql: "SELECT count(*) FROM semantic_documents") ?? 0,
             try Int.fetchOne(conn, sql: "SELECT count(*) FROM semantic_passages") ?? 0)
        }
        return StatusLine(
            documents: documents, passages: passages, pending: embedder == nil ? nil : try store.pendingCount(),
            stamp: embedder?.stamp, model: model)
    }

    private static func heldDocuments(_ database: BoundedDatabase) throws -> [HeldDocument] {
        try database.read { conn in
            let rows = try Row.fetchAll(
                conn, sql: "SELECT document_id, title FROM semantic_documents ORDER BY document_id")
            return try rows.map { row in
                let id: String = row["document_id"]
                return HeldDocument(
                    id: id, title: row["title"], entries: try EntriesTable.entries(conn, documentID: id))
            }
        }
    }
}
