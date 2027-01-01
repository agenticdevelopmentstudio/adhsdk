import AgenticDeveloperHubSDKDatabase
import AgenticDeveloperHubSDKSemanticSearch
import AgenticDeveloperHubSDKSemanticSearchStore
import Foundation
import GRDB

/// `index`: makes the database hold the documents on stdin and no others, then
/// embeds the passages that have no vector.
enum IndexOperation {
    /// Documents changed in one transaction. A write has a deadline, which one
    /// transaction for a large input would pass.
    private static let documentsPerWrite = 32
    /// Passages embedded between two progress events.
    private static let passagesPerPass = 64

    static func run(
        _ arguments: SearchArguments, input: some Sequence<String>, output: (String) -> Void,
        errorOutput: (String) -> Void, makeEmbedder: SearchCommand.EmbedderFactory
    ) async throws(SearchCommandFailure) {
        guard let model = arguments.model else {
            throw SearchCommandFailure(.badInput, "index needs --model PATH")
        }
        let lines = try IndexInput.read(input, database: arguments.database)

        let embedder: CheckedEmbedder
        do {
            embedder = CheckedEmbedder(model: try await makeEmbedder(URL(fileURLWithPath: model)))
        } catch {
            throw SearchCommandFailure(.model, "cannot load the model at \(model): \(error)")
        }

        do {
            let started = ContinuousClock.now
            let store = try SemanticSearchStore(
                database: BoundedDatabase(path: arguments.database), embedder: embedder)
            try store.database.write { conn in try EntriesTable.create(conn) }
            let removed = try removeDocuments(notIn: lines, from: store)
            let added = try stage(lines, in: store)
            let embedded = try await embedPending(in: store, errorOutput: errorOutput)
            output(try JSONLine.encode(IndexSummary(
                added: added, removed: removed, unchanged: lines.count - added, embedded: embedded,
                pending: try store.pendingCount(), seconds: started.duration(to: .now) / .seconds(1))))
        } catch let failure as SearchCommandFailure {
            throw failure
        } catch let failure as ModelFailure {
            throw SearchCommandFailure(.model, "the model at \(model) failed while embedding: \(failure.reason)")
        } catch {
            throw SearchCommandFailure(.database, "cannot index into the database at \(arguments.database): \(error)")
        }
    }

    /// Removes every held document that no line names; how many.
    private static func removeDocuments(notIn lines: [IndexLine], from store: SemanticSearchStore) throws -> Int {
        // Compared as bytes, as the database compares them.
        let given = Set(lines.map { Data($0.id.utf8) })
        let absent = try store.database.read { conn in
            try String.fetchAll(conn, sql: "SELECT document_id FROM semantic_documents")
        }.filter { !given.contains(Data($0.utf8)) }
        for ids in absent.chunks(of: documentsPerWrite) {
            try store.database.write { conn in
                // The entries go with their document: EntriesTable.
                for id in ids { try store.removeDocument(in: conn, documentID: id) }
            }
        }
        return absent.count
    }

    /// Stages each document whose text is not the held one and gives every
    /// document its line's entries; how many were staged.
    private static func stage(_ lines: [IndexLine], in store: SemanticSearchStore) throws -> Int {
        var staged = 0
        for chunk in lines.chunks(of: documentsPerWrite) {
            staged += try store.database.write { conn in
                var changed = 0
                for line in chunk {
                    if let content = line.content, try !isHeld(line, content: content, in: conn, of: store) {
                        try store.stageDocument(in: conn, documentID: line.id, title: line.title, content: content)
                        changed += 1
                    }
                    try EntriesTable.replace(conn, documentID: line.id, entries: line.entries)
                }
                return changed
            }
        }
        return staged
    }

    private static func isHeld(
        _ line: IndexLine, content: String, in conn: Database, of store: SemanticSearchStore
    ) throws -> Bool {
        // The hash joins title and content, so text moved from one to the
        // other can keep it: the title is compared too.
        let held = try Bool.fetchOne(
            conn, sql: """
                SELECT EXISTS (SELECT 1 FROM semantic_documents
                               WHERE document_id = ? AND title = ? AND source_hash = ?)
                """,
            arguments: [line.id, line.title, PassageSourceHash.of(title: line.title, content: content)]) ?? false
        guard held else { return false }
        // A blank text has no passage, and `isCurrent` is false for a document without one.
        return try store.isCurrent(in: conn, documentID: line.id, title: line.title, content: content)
            || store.chunker.chunk(content).isEmpty
    }

    /// Embeds every passage that waits for a vector, with a progress event
    /// after each pass; how many there were.
    private static func embedPending(
        in store: SemanticSearchStore, errorOutput: (String) -> Void
    ) async throws -> Int {
        let total = try store.pendingCount()
        var pending = total
        while pending > 0 {
            try await store.embedPending(limit: passagesPerPass)
            let left = try store.pendingCount()
            errorOutput(try JSONLine.encode(EmbeddedEvent(done: total - left, pending: left)))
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

extension Array {
    /// The elements in order, in slices of at most `size`.
    fileprivate func chunks(of size: Int) -> [ArraySlice<Element>] {
        stride(from: 0, to: count, by: size).map { self[$0..<Swift.min($0 + size, count)] }
    }
}
