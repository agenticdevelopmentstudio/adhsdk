import AgenticDeveloperHubSDKDatabase
import AgenticDeveloperHubSDKSemanticSearch
import AgenticDeveloperHubSDKSemanticSearchStore
import Foundation

/// `index`: makes the database hold the documents on stdin and no others, then
/// embeds the passages that have no vector. It returns the summary's line, and
/// hands each progress event to `report`.
enum IndexOperation {
    /// Passages embedded between two progress events.
    private static let passagesPerPass = 64

    static func run(
        _ arguments: SearchArguments, input: () throws -> Data?, report: (String) -> Void,
        makeEmbedder: SearchCommand.EmbedderFactory
    ) async throws(SearchCommandFailure) -> String {
        guard let model = arguments.model else {
            throw SearchCommandFailure(.badInput, "index needs --model PATH")
        }
        let lines = try IndexInput.read(input, database: arguments.database)
        let embedder = try await CheckedEmbedder.load(model, with: makeEmbedder)

        do {
            let started = ContinuousClock.now
            let store = try SemanticSearchStore(
                database: BoundedDatabase(path: arguments.database), embedder: embedder)
            try store.database.write { conn in try EntriesTable.create(conn) }
            let (added, removed) = try IndexWriter(store: store).write(lines)
            let embedded = try await embedPending(in: store, report: report)
            return try JSONLine.encode(IndexSummary(
                added: added, removed: removed, unchanged: lines.count - added, embedded: embedded,
                pending: try store.pendingCount(), seconds: started.duration(to: .now) / .seconds(1)))
        } catch let failure as SearchCommandFailure {
            throw failure
        } catch let failure as ModelFailure {
            throw SearchCommandFailure(.model, "the model at \(model) failed while embedding: \(failure.reason)")
        } catch {
            throw SearchCommandFailure(.database, "cannot index into the database at \(arguments.database): \(error)")
        }
    }

    /// Embeds every passage that waits for a vector, with a progress event
    /// after each pass; how many there were.
    private static func embedPending(
        in store: SemanticSearchStore, report: (String) -> Void
    ) async throws -> Int {
        let total = try store.pendingCount()
        var pending = total
        while pending > 0 {
            try await store.embedPending(limit: passagesPerPass)
            let left = try store.pendingCount()
            report(try JSONLine.encode(EmbeddedEvent(done: total - left, pending: left)))
            guard left < pending else {
                throw SearchCommandFailure(
                    .database, "embedding stopped: a pass did not lower the number of waiting passages (\(left))")
            }
            pending = left
        }
        return total
    }
}

/// What `index` prints.
private struct IndexSummary: Encodable {
    let added: Int
    let removed: Int
    let unchanged: Int
    let embedded: Int
    let pending: Int
    let seconds: Double
}

/// The stderr line after an embedding pass.
private struct EmbeddedEvent: Encodable {
    let event = "embedded"
    let done: Int
    let pending: Int
}
