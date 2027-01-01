import AgenticDeveloperHubSDKDatabase
import AgenticDeveloperHubSDKSemanticSearchCLI
import AgenticDeveloperHubSDKSemanticSearchStore
import Foundation
import GRDB
import Testing

/// `index` on a database another tool filled: the engine's tables with two
/// embedded documents, that tool's own `search_records`, and no entries table.
struct SharedDatabaseTests {
    private let database: SearchDatabase
    private let lines = [
        line("a", "A", nil, entries: [["record_id": "r1", "project": "p"], ["record_id": "r2"]]),
        line("b", "B", nil, entries: [["record_id": "r3"]])
    ]

    init() async throws {
        database = try SearchDatabase()
        let store = try SemanticSearchStore(database: BoundedDatabase(path: database.path), embedder: FakeEmbedder())
        try store.database.write { conn in
            _ = try store.stageDocument(in: conn, documentID: "a", title: "A", content: "# One\n\n1\n\n# Two\n\n2")
            _ = try store.stageDocument(in: conn, documentID: "b", title: "B", content: "another text")
            try conn.execute(sql: """
                CREATE TABLE search_records (
                    document_id TEXT NOT NULL, record_id TEXT NOT NULL, project TEXT NOT NULL,
                    kind TEXT NOT NULL, ref TEXT NOT NULL, occurred_at TEXT NOT NULL);
                CREATE INDEX search_records_document ON search_records (document_id);
                INSERT INTO search_records VALUES
                    ('a', 'r1', 'p', 'commit', 'c1', '2026-01-01'), ('b', 'r3', 'p', 'doc', 'd', ''),
                    ('gone', 'r9', 'p', 'doc', 'e', '');
                """)
        }
        try await store.embedPending()
    }

    @Test func entriesAreStoredAndNothingIsEmbedded() async throws {
        let engine = try database.engineTables()
        #expect(engine[2].count == 3)
        for _ in 1...2 {
            let embedder = FakeEmbedder()
            let counts = try await database.indexed(lines, makeEmbedder: { _ in embedder })
            #expect(counts == IndexCounts(added: 0, removed: 0, unchanged: 2, embedded: 0, pending: 0))
            #expect(embedder.embedCount == 0)
            #expect(try database.engineTables() == engine)
        }
        #expect(try await database.held().map(\.entries)
            == [[["record_id": "r1", "project": "p"], ["record_id": "r2"]], [["record_id": "r3"]]])
    }

    @Test func theOtherTableIsLeftAsItWas() async throws {
        let before = try otherTable()
        #expect(before.rows.count == 3)
        try await database.indexed(lines)
        #expect(try otherTable() == before)
    }

    @Test func removingDocumentsLeavesTheOtherTableToo() async throws {
        let before = try otherTable()
        #expect(try await database.indexed([lines[0]]).removed == 1)
        #expect(try await database.held().map(\.id) == ["a"])
        #expect(try await database.indexed([]).removed == 1)
        #expect(try otherTable() == before)
    }

    @Test func onlyTheEntriesTableIsAdded() async throws {
        let before = try tables()
        try await database.indexed(lines)
        #expect(try tables().subtracting(before) == ["semantic_search_entries"])
    }

    private struct OtherTable: Equatable {
        let rows: [Row]
        let definition: [Row]
    }

    private func otherTable() throws -> OtherTable {
        OtherTable(
            rows: try database.rows("search_records"),
            definition: try database.read { conn in
                try Row.fetchAll(
                    conn, sql: "SELECT * FROM sqlite_master WHERE tbl_name = 'search_records' ORDER BY name")
            })
    }

    private func tables() throws -> Set<String> {
        try database.read { conn in
            try String.fetchSet(conn, sql: "SELECT name FROM sqlite_master WHERE type = 'table'")
        }
    }
}
