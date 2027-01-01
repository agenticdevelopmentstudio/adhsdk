import AgenticDeveloperHubSDKDatabase
import AgenticDeveloperHubSDKSemanticSearchCLI
import AgenticDeveloperHubSDKSemanticSearchStore
import Foundation
import GRDB
import Testing

/// `search` on a database `index` never ran on.
struct SearchWithoutEntriesTests {
    private let database: SearchDatabase

    init() throws {
        database = try SearchDatabase()
    }

    @Test(arguments: ["keyword", "semantic", "combined"])
    func hitsHaveEmptyEntriesAndNothingChanges(mode: String) async throws {
        try await fill()
        let before = try schemaAndRows()
        for more in [[:], ["where": ["team": [String]()]], ["where": [String: Any](), "range": [String: Any]()]] {
            let result = try await database.result(query("alpha", ["mode": mode].merging(more) { $1 }))
            #expect(result.documents.sorted() == ["a", "b"])
            #expect(result.hits.allSatisfy { $0.entries.isEmpty })
        }
        #expect(try schemaAndRows() == before)
    }

    @Test(arguments: ["keyword", "semantic", "combined"])
    func aConditionHasNoHitAndNothingChanges(mode: String) async throws {
        try await fill()
        let before = try schemaAndRows()
        for more in [["where": ["project": ["p"]]], ["range": ["day": ["from": "2026"]]]] as [[String: Any]] {
            #expect(try await database.result(query("alpha", ["mode": mode].merging(more) { $1 })).hits.isEmpty)
        }
        #expect(try schemaAndRows() == before)
    }

    @Test(arguments: ["keyword", "semantic"])
    func aNewDatabaseAnswersWithNoHitsAndGetsNoTable(mode: String) async throws {
        for more in [[:], ["where": ["team": ["a"]]]] as [[String: Any]] {
            let run = await database.search([query("alpha", ["mode": mode].merging(more) { $1 })])
            #expect(run.status == .success)
            #expect(run.output == [#"{"hits":[],"id":"q"}"#])
            #expect(try schemaAndRows().isEmpty)
        }
    }

    @Test func aDocumentWithNoRowInTheEntriesTable() async throws {
        try await database.indexed([line("a", "", "alpha", entries: [["n": "1"]])])
        try await fill()
        let result = try await database.result(query("alpha", ["mode": "keyword"]))
        #expect(Dictionary(uniqueKeysWithValues: result.hits.map { ($0.document, $0.entries) })
            == ["a": [["n": "1"]], "b": []])
    }

    /// Two embedded documents, stored by the engine alone, beside a table of
    /// another tool.
    private func fill() async throws {
        let store = try SemanticSearchStore(database: BoundedDatabase(path: database.path), embedder: FakeEmbedder())
        try store.database.write { conn in
            for id in ["a", "b"] {
                _ = try store.stageDocument(in: conn, documentID: id, title: "", content: "alpha")
            }
            try conn.execute(sql: """
                CREATE TABLE IF NOT EXISTS search_records (document_id TEXT, project TEXT);
                INSERT INTO search_records VALUES ('a', 'p');
                """)
        }
        try await store.embedPending()
    }

    /// Everything in the schema, and the rows of each ordinary table.
    private func schemaAndRows() throws -> [[Row]] {
        try database.read { conn in
            let schema = try Row.fetchAll(conn, sql: "SELECT * FROM sqlite_master ORDER BY name")
            let tables = try String.fetchAll(
                conn, sql: "SELECT name FROM sqlite_master WHERE sql LIKE 'CREATE TABLE %' ORDER BY name")
            return try (schema.isEmpty ? [] : [schema])
                + tables.map { try Row.fetchAll(conn, sql: "SELECT * FROM \"\($0)\"") }
        }
    }
}
