import AgenticDeveloperHubSDKDatabase
import AgenticDeveloperHubSDKSemanticSearch
import AgenticDeveloperHubSDKSemanticSearchStore
import Foundation
import GRDB

/// `status`: what the database holds and, with `--model`, whether the model
/// loads and how many passages still wait for its vector.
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
            output(try JSONLine.encode(try read(database, embedder: embedder, model: model)))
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
}
