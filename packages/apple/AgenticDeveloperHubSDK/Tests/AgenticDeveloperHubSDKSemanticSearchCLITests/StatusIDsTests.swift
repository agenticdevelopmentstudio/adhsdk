import AgenticDeveloperHubSDKDatabase
import AgenticDeveloperHubSDKSemanticSearchCLI
import AgenticDeveloperHubSDKSemanticSearchStore
import Foundation
import GRDB
import Testing

/// `status --ids`.
struct StatusIDsTests {
    private let database: SearchDatabase

    init() throws {
        database = try SearchDatabase()
    }

    @Test func eachHeldDocumentFollowsTheStatusLineWithItsEntriesInOrder() async throws {
        try await database.indexed([
            line("b", "Bee", "one text", entries: [["ref": "z"], ["ref": "a", "team": "red"], ["ref": "m"]]),
            line("a", "", "another text", entries: [["other": "1"]])
        ])
        let run = await CommandRun(["status", "--db", database.path, "--ids", "--model", "m"])
        #expect(run.status == .success)
        #expect(run.output == [
            #"{"documents":2,"model":"ok","passages":2,"pending":0,"stamp":"fake:000000000000:000000000000:64"}"#,
            #"{"entries":[{"other":"1"}],"id":"a","title":""}"#,
            #"{"entries":[{"ref":"z"},{"ref":"a","team":"red"},{"ref":"m"}],"id":"b","title":"Bee"}"#
        ])
    }

    @Test func moreThanTenEntriesKeepTheirOrder() async throws {
        let entries = (1...12).map { ["n": "\($0)"] }
        try await database.indexed([line("a", "A", "one text", entries: entries)])
        #expect(try await database.held().map(\.entries) == [entries])
    }

    @Test func aDocumentWithNoEntriesHasAnEmptyList() async throws {
        try await database.indexed([line("a", "A", "one text")])
        let run = await CommandRun(["status", "--db", database.path, "--ids"])
        #expect(run.output.last == #"{"entries":[],"id":"a","title":"A"}"#)
    }

    @Test func aNewDatabaseHasNoDocumentLine() async throws {
        let run = await CommandRun(["status", "--db", database.path, "--ids"])
        #expect(run.status == .success)
        #expect(try run.answer()["documents"] as? Int == 0)
    }

    @Test func documentsIndexNeverSawHaveEmptyEntriesAndNoTableIsMade() async throws {
        let store = try SemanticSearchStore(database: BoundedDatabase(path: database.path), embedder: nil)
        try store.database.write { conn in
            _ = try store.stageDocument(in: conn, documentID: "a", title: "A", content: "one text")
        }
        #expect(try await database.held() == [HeldDocument(id: "a", title: "A", entries: [])])
        #expect(try !database.read { conn in try conn.tableExists("semantic_search_entries") })
    }

    @Test func statusDoesNotWaitForAnotherWriter() async throws {
        try await database.indexed([line("a", "A", "one text")])
        let run = try await database.whileAnotherConnectionWrites {
            await CommandRun(["status", "--db", database.path, "--ids", "--model", "m"])
        }
        #expect(run.status == .success, "\(run.errorOutput)")
        #expect(run.output.count == 2)
    }

    @Test func withoutIDsNoDocumentIsListed() async throws {
        try await database.indexed([line("a", "A", "one text")])
        #expect(await CommandRun(["status", "--db", database.path]).output.count == 1)
    }

    @Test func anyTextIsOneLineOfJSON() async throws {
        let id = "an \"id\"\nof two lines \u{2603}"
        let title = "t\u{ED}tulo\r\n\\ \u{2028}"
        try await database.indexed([line(id, title, "one text")])
        let run = await CommandRun(["status", "--db", database.path, "--ids"])
        #expect(run.output.count == 2)
        #expect(!run.output[1].contains("\n"))
        #expect(try await database.held() == [HeldDocument(id: id, title: title, entries: [])])
    }
}
