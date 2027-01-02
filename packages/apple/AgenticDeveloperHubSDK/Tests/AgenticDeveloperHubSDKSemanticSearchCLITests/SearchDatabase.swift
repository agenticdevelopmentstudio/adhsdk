import AgenticDeveloperHubSDKDatabase
import AgenticDeveloperHubSDKSemanticSearch
import AgenticDeveloperHubSDKSemanticSearchCLI
import Foundation
import GRDB
import Testing

/// One document line of `status --ids`.
struct HeldDocument: Decodable, Equatable {
    let id: String
    let title: String
    let entries: [[String: String]]
}

/// One line of `search`'s stdout.
struct SearchResult: Decodable, Equatable {
    struct Hit: Decodable, Equatable {
        let document: String
        let chunk: Int
        let similarity: Double?
        let content: String
        let entries: [[String: String]]

        private enum CodingKeys: String, CodingKey {
            case document = "document_id"
            case chunk, similarity, content, entries
        }
    }

    let id: String
    let hits: [Hit]

    /// The ids of the documents hit, best first.
    var documents: [String] { hits.map(\.document) }
}

/// What `index` counted; its `seconds` are left out, so two can be compared.
struct IndexCounts: Decodable, Equatable {
    let added: Int
    let removed: Int
    let unchanged: Int
    let embedded: Int
    let pending: Int
}

/// A database file of one test's own, changed through the command and read
/// around it.
final class SearchDatabase {
    private let scratch: ScratchDirectory
    let path: String

    init() throws {
        scratch = try ScratchDirectory()
        path = scratch.path("search.db")
    }

    /// Runs `index` with `lines` as stdin.
    func index(
        _ lines: [String], makeEmbedder: @escaping SearchCommand.EmbedderFactory = { _ in FakeEmbedder() }
    ) async -> CommandRun {
        await CommandRun(["index", "--db", path, "--model", "/the/model"], input: lines, makeEmbedder: makeEmbedder)
    }

    /// Runs `index`, checks that it succeeded with one stdout line, and
    /// returns what it counted.
    @discardableResult
    func indexed(
        _ lines: [String], makeEmbedder: @escaping SearchCommand.EmbedderFactory = { _ in FakeEmbedder() }
    ) async throws -> IndexCounts {
        let run = await index(lines, makeEmbedder: makeEmbedder)
        #expect(run.status == .success, "\(run.errorOutput)")
        try #require(run.output.count == 1)
        return try JSONDecoder().decode(IndexCounts.self, from: Data(run.output[0].utf8))
    }

    /// The document lines of `status --ids`.
    func held() async throws -> [HeldDocument] {
        let run = await CommandRun(["status", "--db", path, "--ids"])
        #expect(run.status == .success, "\(run.errorOutput)")
        return try run.output.dropFirst().map { try JSONDecoder().decode(HeldDocument.self, from: Data($0.utf8)) }
    }

    /// Runs `search` with `lines` as stdin, and with `--model` unless told not to.
    func search(
        _ lines: [String], model: Bool = true,
        makeEmbedder: @escaping SearchCommand.EmbedderFactory = { _ in FakeEmbedder() }
    ) async -> CommandRun {
        await CommandRun(
            ["search", "--db", path] + (model ? ["--model", "/the/model"] : []), input: lines,
            makeEmbedder: makeEmbedder)
    }

    /// Runs `search`, checks that it succeeded, and returns its answers.
    func results(
        _ lines: [String], model: Bool = true,
        makeEmbedder: @escaping SearchCommand.EmbedderFactory = { _ in FakeEmbedder() }
    ) async throws -> [SearchResult] {
        let run = await search(lines, model: model, makeEmbedder: makeEmbedder)
        #expect(run.status == .success, "\(run.errorOutput)")
        #expect(run.errorOutput.isEmpty)
        return try run.output.map { try JSONDecoder().decode(SearchResult.self, from: Data($0.utf8)) }
    }

    /// The answer to the one query `line`.
    func result(_ line: String, model: Bool = true) async throws -> SearchResult {
        let results = try await results([line], model: model)
        try #require(results.count == 1)
        return results[0]
    }

    func read<T>(_ body: (Database) throws -> T) throws -> T {
        try BoundedDatabase(path: path).read(body)
    }

    func execute(_ sql: String) throws {
        try BoundedDatabase(path: path).write { conn in try conn.execute(sql: sql) }
    }

    /// Runs `body` while another connection holds a write transaction, as
    /// `index` in another process does.
    func whileAnotherConnectionWrites<T>(_ body: () async throws -> T) async throws -> T {
        var configuration = Configuration()
        configuration.allowsUnsafeTransactions = true
        let other = try DatabasePool(path: path, configuration: configuration)
        try await other.writeWithoutTransaction { conn in try conn.execute(sql: "BEGIN IMMEDIATE") }
        let result = try await body()
        try await other.writeWithoutTransaction { conn in try conn.execute(sql: "ROLLBACK") }
        return result
    }

    /// Every row of `table`, in the order it was written.
    func rows(_ table: String) throws -> [Row] {
        try read { conn in try Row.fetchAll(conn, sql: "SELECT * FROM \(table) ORDER BY rowid") }
    }

    /// The rows of the engine's three tables and their definitions.
    func engineTables() throws -> [[Row]] {
        try ["semantic_documents", "semantic_passages", "semantic_vectors"].map(rows)
            + [read { conn in
                try Row.fetchAll(conn, sql: "SELECT * FROM sqlite_master WHERE name LIKE 'semantic\\_%' ESCAPE '\\' "
                    + "AND tbl_name != 'semantic_search_entries' ORDER BY name")
            }]
    }

    /// Everything `index` may change: the engine's tables and the entries.
    func state() throws -> [[Row]] {
        try engineTables() + [rows("semantic_search_entries")]
    }

    /// How many entries the command's table holds, whatever their document.
    func entryCount() throws -> Int {
        try rows("semantic_search_entries").count
    }
}

/// The names of the tables in the database at `path`.
func tableNames(at path: String) throws -> Set<String> {
    try BoundedDatabase(path: path).read { conn in
        try String.fetchSet(conn, sql: "SELECT name FROM sqlite_master WHERE type = 'table'")
    }
}

/// One line of `index`'s stdin. A nil `content` or `entries` is left out.
func line(_ id: String, _ title: String, _ content: String?, entries: [[String: String]]? = nil) -> String {
    var object: [String: Any] = ["id": id, "title": title]
    object["content"] = content
    object["entries"] = entries
    return json(object)
}

/// One line of `search`'s stdin. `more` holds the keys besides `id` and `text`.
func query(_ text: String, id: String = "q", _ more: [String: Any] = [:]) -> String {
    json(["id": id, "text": text].merging(more) { _, new in new })
}

/// Counts calls that may come from any thread.
final class CallCounter: @unchecked Sendable {
    private let lock = NSLock()
    private var count = 0

    var calls: Int { lock.withLock { count } }

    func add() { lock.withLock { count += 1 } }
}

/// Counts how often the model is loaded.
struct LoadCounter {
    private let counter = CallCounter()

    var loads: Int { counter.calls }

    var makeEmbedder: SearchCommand.EmbedderFactory {
        { [counter] _ in
            counter.add()
            return FakeEmbedder()
        }
    }
}

/// `object` as one line of JSON.
func json(_ object: [String: Any]) -> String {
    // swiftlint:disable:next force_try
    String(bytes: try! JSONSerialization.data(withJSONObject: object, options: .sortedKeys), encoding: .utf8) ?? ""
}

/// Embeds like `FakeEmbedder`, after calling `beforeEmbed` with the number of
/// the embedding, from 1. What it throws is the model's failure. `beforeCount`
/// is called before each count of a text's tokens.
final class HookedEmbedder: TextEmbedder, @unchecked Sendable {
    private let inner = FakeEmbedder()
    private let beforeEmbed: @Sendable (Int) throws -> Void
    private let beforeCount: @Sendable () -> Void

    init(beforeCount: @escaping @Sendable () -> Void = {}, beforeEmbed: @escaping @Sendable (Int) throws -> Void) {
        self.beforeCount = beforeCount
        self.beforeEmbed = beforeEmbed
    }

    var stamp: String { inner.stamp }
    var dimensions: Int { inner.dimensions }
    /// How many texts were embedded.
    var embedCount: Int { inner.embedCount }

    func tokenCount(_ text: String, task: EmbeddingTask) throws -> Int {
        beforeCount()
        return try inner.tokenCount(text, task: task)
    }

    func embed(_ text: String, task: EmbeddingTask) async throws -> [Float] {
        // One embedding at a time: the store awaits each before the next.
        try beforeEmbed(inner.embedCount + 1)
        return try await inner.embed(text, task: task)
    }
}
