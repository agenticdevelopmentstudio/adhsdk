import AgenticDeveloperHubSDKDatabase
import AgenticDeveloperHubSDKSemanticSearch
import AgenticDeveloperHubSDKSemanticSearchStore
import Foundation
import GRDB

/// Makes the held documents those of `index`'s input. Each text is split
/// between two transactions, and what one transaction takes is bounded, so
/// that a run over large documents commits as it goes, and the next run has
/// less to do.
struct IndexWriter {
    /// A transaction takes no further document once it has this many...
    private static let documentsPerWrite = 32
    /// ...or once it deletes and adds this many passages and entries.
    private static let rowsPerWrite = 1_000

    let store: SemanticSearchStore

    /// Removes each held document that no line names, then stages each line's
    /// document whose text is not the held one and gives every document its
    /// line's entries; how many were staged and how many removed.
    func write(_ lines: [IndexLine]) throws -> (staged: Int, removed: Int) {
        let held = try heldDocuments()
        // Compared as bytes, as the database compares them.
        let given = Set(lines.map { Data($0.id.utf8) })
        let absent = held.filter { !given.contains($0.key) }.map(\.value).sorted { $0.id < $1.id }
        try commit(absent.lazy.map(removal))

        var staged = 0
        // Lazy, so that a text is split when its turn comes and not before.
        try commit(lines.lazy.map { line in
            let document = held[Data(line.id.utf8)]
            guard let content = line.content, !isHeld(line, content: content, by: document) else {
                return newEntries(of: line, for: document)
            }
            staged += 1
            return staging(of: line, content: content, over: document)
        })
        return (staged, absent.count)
    }

    /// Runs `changes` in their order, in as many transactions as the bounds
    /// make of them.
    private func commit(_ changes: some Sequence<Change>) throws {
        var batch: [Change] = []
        var rows = 0
        func commitBatch() throws {
            guard !batch.isEmpty else { return }
            // One document can have any number of rows, so the deadline grows with them.
            try store.database.write(deadline: .seconds(60) + .milliseconds(10) * rows) { conn in
                for change in batch { try change.apply(conn) }
            }
            batch = []
            rows = 0
        }
        for change in changes {
            batch.append(change)
            rows += change.rows
            if batch.count >= Self.documentsPerWrite || rows >= Self.rowsPerWrite { try commitBatch() }
        }
        try commitBatch()
    }

    // MARK: - Changes

    private func removal(of document: Held) -> Change {
        // The entries go with their document: EntriesTable.
        Change(rows: document.passages + document.entries) { conn in
            try store.removeDocument(in: conn, documentID: document.id)
        }
    }

    private func staging(of line: IndexLine, content: String, over document: Held?) -> Change {
        let passages = store.passages(title: line.title, content: content)
        let replaced = document.map { $0.passages + $0.entries } ?? 0
        return Change(rows: replaced + passages.count + line.entries.count) { conn in
            try store.stageDocument(
                in: conn, documentID: line.id, title: line.title, content: content, passages: passages)
            try EntriesTable.replace(conn, documentID: line.id, entries: line.entries)
        }
    }

    /// The entries of a document whose text stays. Another process may have
    /// written since the document was read, and a text and its entries belong
    /// together, so the text is looked at again.
    private func newEntries(of line: IndexLine, for document: Held?) -> Change {
        Change(rows: (document?.entries ?? 0) + line.entries.count) { conn in
            let isSame = try Bool.fetchOne(
                conn, sql: """
                    SELECT EXISTS (SELECT 1 FROM semantic_documents
                                   WHERE document_id = ? AND title = ? AND source_hash = ?)
                    """, arguments: [line.id, line.title, document?.sourceHash]) ?? false
            guard isSame else {
                throw SearchCommandFailure(.database, "another process changed '\(line.id)' during the run")
            }
            try EntriesTable.replace(conn, documentID: line.id, entries: line.entries)
        }
    }

    // MARK: - What is held

    private func heldDocuments() throws -> [Data: Held] {
        try store.database.read { conn in
            let entries = try EntriesTable.counts(conn)
            var documents: [Data: Held] = [:]
            let rows = try Row.fetchCursor(conn, sql: """
                SELECT document_id, title, source_hash,
                       (SELECT count(*) FROM semantic_passages p WHERE p.document_id = d.document_id) AS passages
                FROM semantic_documents d
                """)
            while let row = try rows.next() {
                let id: String = row["document_id"]
                let key = Data(id.utf8)
                documents[key] = Held(
                    id: id, title: Data((row["title"] as String).utf8), sourceHash: row["source_hash"],
                    passages: row["passages"], entries: entries[key] ?? 0)
            }
            return documents
        }
    }

    private func isHeld(_ line: IndexLine, content: String, by document: Held?) -> Bool {
        // The hash joins title and content, so text moved from one to the
        // other can keep it: the title is compared too.
        guard let document, document.title == Data(line.title.utf8),
              document.sourceHash == PassageSourceHash.of(title: line.title, content: content) else { return false }
        // Only a blank text is held with no passage.
        return document.passages > 0 || store.chunker.chunk(content).isEmpty
    }
}

extension IndexWriter {
    /// One document's part of a transaction.
    private struct Change {
        /// The passages and entries it deletes and adds.
        let rows: Int
        let apply: (Database) throws -> Void
    }

    /// A document as the database held it when the writing began.
    private struct Held {
        let id: String
        let title: Data
        let sourceHash: String
        let passages: Int
        let entries: Int
    }
}
