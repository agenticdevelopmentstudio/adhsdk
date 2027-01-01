import AgenticDeveloperHubSDKDatabase
import AgenticDeveloperHubSDKSemanticSearch
import AgenticDeveloperHubSDKSemanticSearchCLI
import Foundation
import GRDB
import Testing

private struct ModelGone: Error {}

/// Says it makes longer vectors than it does.
private struct ShortVectorEmbedder: TextEmbedder {
    let stamp = "short"
    let dimensions = 64

    func tokenCount(_ text: String, task: EmbeddingTask) throws -> Int { 1 }
    func embed(_ text: String, task: EmbeddingTask) async throws -> [Float] { [1, 0] }
}

/// The progress `index` reports, and how a failing run ends.
struct IndexFailureTests {
    private let database: SearchDatabase
    /// Seventy documents of one passage: more than one embedding pass.
    private let seventy = (1...70).map { line("d\($0)", "D", "text number \($0)") }

    init() throws {
        database = try SearchDatabase()
    }

    // MARK: - Progress

    @Test func eachPassWritesOneEvent() async throws {
        let run = await database.index(seventy)
        #expect(run.status == .success)
        #expect(run.errorOutput == [
            #"{"done":64,"event":"embedded","pending":6}"#, #"{"done":70,"event":"embedded","pending":0}"#
        ])
    }

    @Test func aRunWithNothingToEmbedWritesNoEvent() async throws {
        try await database.indexed([line("a", "A", "one text")])
        let run = await database.index([line("a", "A", nil)])
        #expect(run.status == .success)
        #expect(run.errorOutput.isEmpty)
    }

    // MARK: - The model

    @Test func aModelThatDoesNotLoadExits3AndChangesNothing() async throws {
        try await database.indexed([line("a", "A", "one text")])
        let run = await database.index([], makeEmbedder: { _ in throw ModelGone() })
        #expect(run.status == .model)
        let reason = try run.onlyErrorReason()
        #expect(reason.contains("/the/model"))
        #expect(reason.contains("ModelGone"))
        #expect(try await database.held().map(\.id) == ["a"])
    }

    @Test func aModelThatDoesNotLoadMakesNoDatabase() async throws {
        let run = await database.index([line("a", "A", "one text")], makeEmbedder: { _ in throw ModelGone() })
        #expect(run.status == .model)
        #expect(!FileManager.default.fileExists(atPath: database.path))
    }

    @Test func aModelThatThrowsWhileEmbeddingExits3() async throws {
        let run = await database.index([line("a", "A", "one text")], makeEmbedder: { _ in
            HookedEmbedder { _ in throw ModelGone() }
        })
        #expect(run.status == .model)
        #expect(try run.onlyErrorReason().contains("ModelGone"))
    }

    @Test func aDatabaseErrorTheModelThrowsIsStillTheModels() async throws {
        let run = await database.index([line("a", "A", "one text")], makeEmbedder: { _ in
            HookedEmbedder { _ in throw DatabaseError(resultCode: .SQLITE_IOERR, message: "the model's own") }
        })
        #expect(run.status == .model)
    }

    @Test func aVectorOfTheWrongLengthExits3AndIsNotStored() async throws {
        let run = await database.index([line("a", "A", "one text")], makeEmbedder: { _ in ShortVectorEmbedder() })
        #expect(run.status == .model)
        #expect(try database.rows("semantic_vectors").isEmpty)
    }

    @Test func anInterruptedRunIsFinishedByTheNext() async throws {
        // The first pass is whole; the second stops after two of its six.
        let first = await database.index(seventy, makeEmbedder: { _ in
            HookedEmbedder { number in if number > 66 { throw ModelGone() } }
        })
        #expect(first.status == .model)
        #expect(first.output.isEmpty)
        #expect(try first.events().map { $0["event"] as? String } == ["embedded", "error"])
        #expect(try database.rows("semantic_vectors").count == 66)

        let embedder = FakeEmbedder()
        let counts = try await database.indexed(seventy, makeEmbedder: { _ in embedder })
        #expect(counts == IndexCounts(added: 0, removed: 0, unchanged: 70, embedded: 4, pending: 0))
        #expect(embedder.embedCount == 4)
    }

    // MARK: - The database

    @Test func aDatabaseThatFailsWhileEmbeddingExits4() async throws {
        let path = database.path
        let run = await database.index([line("a", "A", "one text")], makeEmbedder: { _ in
            HookedEmbedder { _ in
                try BoundedDatabase(path: path).write { conn in try conn.execute(sql: "DROP TABLE semantic_vectors") }
            }
        })
        #expect(run.status == .database)
        #expect(try run.onlyErrorReason().contains("semantic_vectors"))
    }

    @Test func aDatabaseThatFailsWhileDocumentsAreWrittenExits4AndTheNextRunFinishes() async throws {
        try await database.indexed([])
        try database.execute("""
            CREATE TRIGGER refuse BEFORE INSERT ON semantic_documents WHEN NEW.document_id = 'd40'
            BEGIN SELECT RAISE(ABORT, 'refused by the test'); END
            """)
        let run = await database.index(seventy)
        #expect(run.status == .database)
        #expect(try run.onlyErrorReason().contains("refused by the test"))
        #expect(try await database.held().count == 32)

        try database.execute("DROP TRIGGER refuse")
        let counts = try await database.indexed(seventy)
        #expect(counts == IndexCounts(added: 38, removed: 0, unchanged: 32, embedded: 70, pending: 0))
    }

    @Test func aDatabaseThatCannotBeOpenedExits4() async throws {
        let run = await CommandRun(
            ["index", "--db", database.path + "/missing/search.db", "--model", "m"],
            input: [line("a", "A", "one text")])
        #expect(run.status == .database)
        #expect(try run.onlyErrorReason().contains("missing"))
    }

    @Test(arguments: ["one text", nil])
    func aFileThatIsNotADatabaseExits4(content: String?) async throws {
        try String(repeating: "not a database ", count: 400)
            .write(toFile: database.path, atomically: true, encoding: .utf8)
        let run = await database.index([line("a", "A", content)])
        #expect(run.status == .database)
        _ = try run.onlyErrorReason()
    }

    @Test func aPassThatEmbedsNothingExits4InsteadOfLooping() async throws {
        try await database.indexed([])
        try database.execute("""
            CREATE TRIGGER lose AFTER INSERT ON semantic_vectors
            BEGIN DELETE FROM semantic_vectors WHERE passage_id = NEW.passage_id; END
            """)
        let embedder = FakeEmbedder()
        let run = await database.index(
            [line("a", "A", "one text"), line("b", "B", "another text")], makeEmbedder: { _ in embedder })
        #expect(run.status == .database)
        #expect(run.output.isEmpty)
        #expect(embedder.embedCount == 2)
        let events = try run.events()
        try #require(events.count == 2)
        #expect(events[0]["done"] as? Int == 0)
        #expect(events[0]["pending"] as? Int == 2)
        #expect(try #require(events[1]["reason"] as? String).contains("(2)"))
    }
}
