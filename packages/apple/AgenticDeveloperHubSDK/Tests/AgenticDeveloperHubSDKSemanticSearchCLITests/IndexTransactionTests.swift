import AgenticDeveloperHubSDKDatabase
import AgenticDeveloperHubSDKSemanticSearchCLI
import AgenticDeveloperHubSDKSemanticSearchStore
import Foundation
import GRDB
import Testing

/// What one transaction of `index` holds, and what happens outside of it.
struct IndexTransactionTests {
    private let database: SearchDatabase
    private let manyEntries = (1...1_000).map { ["n": "\($0)"] }

    init() throws {
        database = try SearchDatabase()
    }

    @Test func aTextIsSplitWhileAnotherProcessMayWrite() async throws {
        try await database.indexed([line("a", "A", "one text")])
        let path = database.path
        let counter = CallCounter()
        let lines = [line("a", "A", "a new text"), line("b", "B", "another text"), line("c", "C", "a third text")]
        let counts = try await database.indexed(lines, makeEmbedder: { _ in
            HookedEmbedder(beforeCount: {
                counter.add()
                do {
                    // It gives up at once when `index` holds the write lock.
                    try BoundedDatabase(path: path, busyTimeout: 0).write { _ in }
                } catch {
                    Issue.record("the write lock was held while a text was split: \(error)")
                }
            }, beforeEmbed: { _ in })
        })
        #expect(counts.added == 3)
        #expect(counter.calls >= 3)
    }

    @Test func aDocumentOfManyPassagesIsCommittedBeforeTheNextIsTaken() async throws {
        try await refuse("INSERT", of: "small")
        let large = (1...1_200).map { "# Part \($0)\n\ntext" }.joined(separator: "\n\n")
        let run = await database.index([line("large", "L", large), line("small", "S", "text")])
        #expect(run.status == .database)
        #expect(try run.onlyErrorReason().contains("refused by the test"))
        #expect(try await database.held().map(\.id) == ["large"])
        #expect(try database.rows("semantic_passages").count == 1_200)
    }

    @Test func aDocumentOfManyEntriesIsCommittedBeforeTheNextIsTaken() async throws {
        try await database.indexed([line("large", "L", "one text")])
        try await refuse("INSERT", of: "small")
        let run = await database.index([
            line("large", "L", "one text", entries: manyEntries), line("small", "S", "text")
        ])
        #expect(run.status == .database)
        #expect(try await database.held().map(\.entries) == [manyEntries])
    }

    @Test func aRemovedDocumentOfManyRowsIsCommittedBeforeTheNextIsTaken() async throws {
        try await database.indexed(["a", "b"].map { line($0, "T", "one text", entries: manyEntries) })
        try await refuse("DELETE", of: "b")
        #expect(await database.index([]).status == .database)
        #expect(try await database.held().map(\.id) == ["b"])
    }

    @Test func theRowsADocumentLosesAreCountedToo() async throws {
        try await database.indexed([line("large", "L", "one text", entries: manyEntries)])
        try await refuse("INSERT", of: "small")
        #expect(await database.index([line("large", "L", "new text"), line("small", "S", "text")]).status == .database)
        #expect(try await database.held() == [HeldDocument(id: "large", title: "L", entries: [])])
    }

    @Test func aTextAnotherProcessChangedDoesNotGetThisRunsEntries() async throws {
        try await database.indexed([line("a", "A", "one text", entries: [["n": "1"]])])
        let path = database.path
        let run = await database.index([
            line("new", "N", "a new text"), line("a", "A", "one text", entries: [["n": "2"]])
        ], makeEmbedder: { _ in
            HookedEmbedder(beforeCount: {
                do {
                    let store = try SemanticSearchStore(database: BoundedDatabase(path: path), embedder: nil)
                    try store.database.write { conn in
                        _ = try store.stageDocument(in: conn, documentID: "a", title: "A", content: "theirs")
                    }
                } catch {
                    Issue.record(error)
                }
            }, beforeEmbed: { _ in })
        })
        #expect(run.status == .database)
        #expect(try run.onlyErrorReason().contains("'a'"))
        #expect(try await database.held() == [HeldDocument(id: "a", title: "A", entries: [["n": "1"]])])
    }

    /// Makes the database refuse one kind of change to the document `id`.
    private func refuse(_ change: String, of id: String) async throws {
        if !FileManager.default.fileExists(atPath: database.path) { try await database.indexed([]) }
        try database.execute("""
            CREATE TRIGGER refuse BEFORE \(change) ON semantic_documents
            WHEN \(change == "DELETE" ? "OLD" : "NEW").document_id = '\(id)'
            BEGIN SELECT RAISE(ABORT, 'refused by the test'); END
            """)
    }
}
