import AgenticDeveloperHubSDKDatabase
import AgenticDeveloperHubSDKSemanticSearchCLI
import AgenticDeveloperHubSDKSemanticSearchStore
import Foundation
import GRDB
import Testing

private struct BrokenModel: Error {
    let detail: String
}

struct StatusTests {
    private let scratch: ScratchDirectory
    private let database: String

    init() throws {
        scratch = try ScratchDirectory()
        database = scratch.path("search.db")
    }

    @Test func aNewDatabaseWithNoModel() async throws {
        let run = await CommandRun(["status", "--db", database])
        #expect(run.status == .success)
        #expect(run.errorOutput.isEmpty)
        let answer = try run.answer()
        #expect(answer.keys.sorted() == ["documents", "model", "passages", "pending", "stamp"])
        #expect(answer["documents"] as? Int == 0)
        #expect(answer["passages"] as? Int == 0)
        #expect(answer["pending"] is NSNull)
        #expect(answer["stamp"] is NSNull)
        #expect(answer["model"] as? String == "no --model given")
    }

    @Test func aModelThatLoadsGivesItsStampAndAPendingCount() async throws {
        let model = scratch.path("model")
        let run = await CommandRun(["status", "--model", model, "--db", database], makeEmbedder: { directory in
            #expect(directory.path == model)
            return FakeEmbedder(stamp: "the-fake-stamp")
        })
        #expect(run.status == .success)
        let answer = try run.answer()
        #expect(answer["pending"] as? Int == 0)
        #expect(answer["stamp"] as? String == "the-fake-stamp")
        #expect(answer["model"] as? String == "ok")
    }

    @Test func aModelThatDoesNotLoadIsPartOfTheAnswer() async throws {
        try stage(["a": "one text"])
        let run = await CommandRun(["status", "--db", database, "--model", "m"], makeEmbedder: { _ in
            throw BrokenModel(detail: "no weights")
        })
        #expect(run.status == .success)
        #expect(run.errorOutput.isEmpty)
        let answer = try run.answer()
        #expect(answer["documents"] as? Int == 1)
        #expect(answer["pending"] is NSNull)
        #expect(answer["stamp"] is NSNull)
        #expect(try #require(answer["model"] as? String).contains("no weights"))
    }

    @Test func aFilledDatabaseIsCountedAndNotEmbedded() async throws {
        try stage(["a": "one text", "b": "another text"])
        let embedder = FakeEmbedder()
        for _ in 1...2 {
            let run = await CommandRun(["status", "--db", database, "--model", "m"], makeEmbedder: { _ in embedder })
            let answer = try run.answer()
            #expect(answer["documents"] as? Int == 2)
            #expect(answer["passages"] as? Int == 2)
            #expect(answer["pending"] as? Int == 2)
        }
        #expect(embedder.embedCount == 0)
    }

    @Test func aDatabaseThatCannotBeOpenedExits4() async throws {
        let run = await CommandRun(["status", "--db", scratch.path("missing/search.db")])
        #expect(run.status == .database)
        _ = try run.onlyErrorReason()
    }

    @Test func aFileThatIsNotADatabaseExits4() async throws {
        try String(repeating: "not a database ", count: 400).write(toFile: database, atomically: true, encoding: .utf8)
        let run = await CommandRun(["status", "--db", database])
        #expect(run.status == .database)
        _ = try run.onlyErrorReason()
    }

    @Test func stdinIsNotRead() async {
        let input = AnyIterator<String> {
            Issue.record("a line of stdin was read")
            return nil
        }
        let run = await CommandRun(["status", "--db", database], input: input)
        #expect(run.status == .success)
    }

    @Test func anotherToolsTableIsLeftAsItWasAndOnlyTheEnginesAreAdded() async throws {
        let enginesOnly = scratch.path("engine.db")
        _ = try SemanticSearchStore(database: BoundedDatabase(path: enginesOnly), embedder: nil)
        try BoundedDatabase(path: database).write { conn in
            try conn.execute(sql: "CREATE TABLE search_records (ref TEXT); INSERT INTO search_records VALUES ('kept')")
        }

        let run = await CommandRun(["status", "--db", database])

        #expect(run.status == .success)
        #expect(try tables(database) == (try tables(enginesOnly)).union(["search_records"]))
        let rows = try BoundedDatabase(path: database).read { conn in
            try String.fetchAll(conn, sql: "SELECT ref FROM search_records")
        }
        #expect(rows == ["kept"])
    }

    /// Puts documents in the database without embedding them.
    private func stage(_ documents: [String: String]) throws {
        let store = try SemanticSearchStore(database: BoundedDatabase(path: database), embedder: nil)
        try store.database.write { conn in
            for (id, content) in documents {
                try store.stageDocument(in: conn, documentID: id, title: id, content: content)
            }
        }
    }

    private func tables(_ path: String) throws -> Set<String> {
        try BoundedDatabase(path: path).read { conn in
            try String.fetchSet(conn, sql: "SELECT name FROM sqlite_master WHERE type = 'table'")
        }
    }
}
