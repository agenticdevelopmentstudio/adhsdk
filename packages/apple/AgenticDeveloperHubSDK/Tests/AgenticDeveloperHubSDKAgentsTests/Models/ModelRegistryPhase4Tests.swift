// Tests/AgenticDeveloperHubSDKAgentsTests/Models/ModelRegistryPhase4Tests.swift
//
// The registry additions of model-support Phase 4 (recipe model-registry
// 1.7.0, MR-066..MR-078): thinking budgets, the role catalog and
// `assignRole`, migration `models-v2`, stored test status with capability
// flags, hourly-throttled usage, and the reachability probe.
import Testing
import Foundation
import AIPluginKit
import AgenticDeveloperHubSDKDatabase
import GRDB
@testable import AgenticDeveloperHubSDKAgents

/// A settable clock for the usage throttle.
private final class TestClock: @unchecked Sendable {
    private let lock = NSLock()
    private var current: Date

    init(_ start: Date = Date(timeIntervalSince1970: 1_000_000)) { current = start }

    var now: Date { lock.withLock { current } }

    func advance(minutes: Double) {
        lock.withLock { current = current.addingTimeInterval(minutes * 60) }
    }
}

private func makePhase4Registry(
    database: BoundedDatabase? = nil,
    runtime: DaemonAIChat.PluginRuntime = ScriptedRuntime().runtime,
    signal: FakeSignal = FakeSignal(),
    consumer: String? = nil,
    catalog: AIModelCatalog = AIModelCatalog(schemaVersion: 1, generatedAt: nil, models: [], offerings: [:]),
    clock: TestClock = TestClock()
) throws -> ModelRegistry {
    try ModelRegistry(
        database: try database ?? BoundedDatabase(path: ":memory:"),
        secrets: FakeModelSecrets(),
        runtime: runtime,
        searchPaths: [],
        consumer: consumer,
        catalog: catalog,
        now: { clock.now },
        makeSignal: { signal })
}

private func usageRows(_ database: BoundedDatabase) throws -> [(consumer: String, lastUsedAt: Double)] {
    try database.read { conn in
        try Row.fetchAll(conn, sql: "SELECT consumer, last_used_at FROM model_usage ORDER BY consumer")
            .map { (consumer: $0["consumer"], lastUsedAt: $0["last_used_at"]) }
    }
}

private func columns(_ table: String, _ database: BoundedDatabase) throws -> [String] {
    try database.read { conn in
        try Row.fetchAll(conn, sql: "PRAGMA table_info(\(table))").map { $0["name"] as String }
    }
}

private func schema(_ database: BoundedDatabase) throws -> [String] {
    try database.read { conn in
        try String.fetchAll(conn, sql: "SELECT sql FROM sqlite_master WHERE sql IS NOT NULL ORDER BY name")
    }
}

@Suite("ModelRegistry Phase 4")
struct ModelRegistryPhase4Tests {

    // MARK: - Thinking budget

    @Test("thinkingBudgetTokens is optional on the wire (MR-066)")
    func thinkingBudgetWire() throws {
        let id = UUID()
        let minimal = #"{"configuration":{"id":"\#(id.uuidString)","name":"M","#
            + #""pluginIdentifier":"p","templateId":"t"}}"#
        #expect(try AgentsJSON.decode(ModelEntry.self, from: minimal).thinkingBudgetTokens == nil)

        var entry = makeEntry()
        #expect(!(try AgentsJSON.encodeString(entry)).contains("thinkingBudgetTokens"))
        entry.thinkingBudgetTokens = 8000
        let json = try AgentsJSON.encodeString(entry)
        #expect(json.contains(#""thinkingBudgetTokens":8000"#))
        #expect(try AgentsJSON.decode(ModelEntry.self, from: json).thinkingBudgetTokens == 8000)
    }

    @Test("a thinking budget outside 1024...64000 is refused and writes nothing (MR-067)")
    func thinkingBudgetRange() throws {
        let signal = FakeSignal()
        let registry = try makePhase4Registry(signal: signal)
        for budget in [1023, 64001] {
            var entry = makeEntry()
            entry.thinkingBudgetTokens = budget
            #expect(throws: ModelRegistryError.invalidThinkingBudget(budget)) {
                try registry.upsert(entry, secrets: ["apiKey": "sk"])
            }
            #expect(throws: ModelRegistryError.invalidThinkingBudget(budget)) {
                try registry.create(entry)
            }
            #expect(try registry.get(entry.id) == nil)
        }
        #expect(signal.posts == 0)
        #expect(ModelRegistryError.invalidThinkingBudget(1).localizedDescription
            == "A thinking budget must be between 1024 and 64000 tokens")

        for budget in [1024, 64000, nil] {
            var entry = makeEntry()
            entry.thinkingBudgetTokens = budget
            try registry.upsert(entry, secrets: nil)
            #expect(try registry.get(entry.id)?.thinkingBudgetTokens == budget)
        }
    }

    // MARK: - Roles

    @Test("the role catalog and its display names (MR-068)")
    func roleCatalog() {
        #expect(ModelRole.catalog.map(\.id) == ["smart", "fast", "local", "embedding"])
        #expect(ModelRole.catalog.map(\.displayName) == ["Default", "Fast", "Local", "Embedding"])
        #expect(ModelRole.catalog.first?.summary == "Chat and most agent work.")
        #expect(ModelRole.displayName(for: "smart") == "Default")
        #expect(ModelRole.displayName(for: "local") == "Local")
        #expect(ModelRole.displayName(for: "cheap") == "cheap")
    }

    @Test("assignRole moves a role to one entry in one write (MR-069)")
    func assignRoleMoves() async throws {
        let signal = FakeSignal()
        let registry = try makePhase4Registry(signal: signal)
        let first = makeEntry(name: "A", roles: ["fast"])
        let second = makeEntry(name: "B", roles: ["smart"])
        try registry.upsert(first, secrets: nil)
        try registry.upsert(second, secrets: nil)
        let changes = registry.changes
        let postsBefore = signal.posts

        try registry.assignRole("fast", to: second.id)
        #expect(signal.posts == postsBefore + 1)
        #expect(try registry.get(first.id)?.roles == [])
        #expect(try registry.get(second.id)?.roles == ["smart", "fast"])
        var iterator = changes.makeAsyncIterator()
        #expect(await iterator.next() != nil)

        try registry.assignRole("fast", to: nil)
        #expect(try registry.list().allSatisfy { !$0.roles.contains("fast") })
        #expect(try registry.get(second.id)?.roles == ["smart"])
    }

    @Test("assignRole to an unknown entry throws and changes nothing (MR-070)")
    func assignRoleUnknown() throws {
        let signal = FakeSignal()
        let registry = try makePhase4Registry(signal: signal)
        let holder = makeEntry(name: "A", roles: ["fast"])
        try registry.upsert(holder, secrets: nil)
        let postsBefore = signal.posts
        let unknown = UUID()

        #expect(throws: ModelRegistryError.notFound(unknown)) {
            try registry.assignRole("fast", to: unknown)
        }
        #expect(try registry.get(holder.id)?.roles == ["fast"])
        #expect(signal.posts == postsBefore)
    }

    // MARK: - Migration

    @Test("models-v2 opens over a models-v1 file and a second open alters nothing (MR-071)")
    func migratesV2() throws {
        let directory = FileManager.default.temporaryDirectory
            .appendingPathComponent("ModelRegistryPhase4-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }
        let path = directory.appendingPathComponent("models.sqlite").path

        let entries = [makeEntry(name: "One", roles: ["smart"]), makeEntry(name: "Two")]
        do {
            let legacy = try BoundedDatabase(path: path)
            var migrator = DatabaseMigrator()
            migrator.registerMigration("models-v1") { conn in
                try conn.execute(sql: """
                    CREATE TABLE model_entries (id TEXT PRIMARY KEY NOT NULL, json TEXT NOT NULL, updated_at REAL)
                    """)
            }
            try migrator.migrate(legacy.writer)
            try legacy.write { conn in
                for entry in entries {
                    try conn.execute(
                        sql: "INSERT INTO model_entries (id, json, updated_at) VALUES (?, ?, ?)",
                        arguments: [entry.id.uuidString, try AgentsJSON.encodeString(entry),
                                    entry.updatedAt.timeIntervalSince1970])
                }
            }
        }

        let database = try BoundedDatabase(path: path)
        let registry = try makePhase4Registry(database: database)
        #expect(try columns("model_status", database)
            == ["entry_id", "ok", "latency_ms", "message", "tools", "thinking", "tested_at"])
        #expect(try columns("model_usage", database) == ["entry_id", "consumer", "last_used_at"])
        #expect(try columns("model_entries", database) == ["id", "json", "updated_at"])
        #expect(try registry.list().map(\.id) == entries.map(\.id))
        #expect(try registry.list().map(\.configuration.name) == ["One", "Two"])

        let before = try schema(database)
        let reopened = try makePhase4Registry(database: try BoundedDatabase(path: path))
        #expect(try schema(database) == before)
        #expect(try reopened.list().count == 2)
    }

    // MARK: - Status

    @Test("test stores its result with capability flags and posts nothing (MR-072)")
    func testWritesStatus() async throws {
        let script = ScriptedRuntime(rounds: [
            [.textDelta("OK"), .end(stopReason: "end_turn")],
            [.end(stopReason: "end_turn")]
        ])
        let catalog = AIModelCatalog(
            schemaVersion: 1, generatedAt: nil,
            models: [AIModelCatalog.Model(id: FakePluginConstants.nativeModel, capabilities: ["tools"])],
            offerings: [:])
        let signal = FakeSignal()
        let clock = TestClock()
        let registry = try makePhase4Registry(
            runtime: script.runtime, signal: signal, catalog: catalog, clock: clock)
        let entry = makeEntry()
        let untested = makeEntry(name: "Untested")
        try registry.upsert(entry, secrets: nil)
        try registry.upsert(untested, secrets: nil)
        let postsBefore = signal.posts

        let passed = await registry.test(entry.id)
        #expect(passed.isOK)
        #expect(passed.tools == true)
        #expect(passed.thinking == false)
        #expect(try registry.status(for: entry.id) == ModelStatus(passed, testedAt: clock.now))

        clock.advance(minutes: 1)
        let failed = await registry.test(entry.id)
        #expect(!failed.isOK)
        let status = try #require(try registry.status(for: entry.id))
        #expect(!status.isOK)
        #expect(status.message == "Empty reply from the model")
        #expect(status.testedAt == clock.now)
        #expect(try registry.statuses().keys.sorted { $0.uuidString < $1.uuidString } == [entry.id])
        #expect(try registry.status(for: untested.id) == nil)
        #expect(signal.posts == postsBefore)

        let unknown = UUID()
        _ = await registry.test(unknown)
        #expect(try registry.status(for: unknown) == nil)
    }

    @Test("a test that answers after its entry was removed stores no status row")
    func statusOfARemovedEntryIsNotStored() throws {
        let database = try BoundedDatabase(path: ":memory:")
        let registry = try makePhase4Registry(database: database)
        let entry = makeEntry()
        try registry.upsert(entry, secrets: nil)
        try registry.remove(entry.id)

        // What `test` does once its probe returns.
        registry.writeStatus(ModelTestResult(isOK: true, latencyMs: 5, message: "OK"), for: entry.id)
        #expect(try registry.status(for: entry.id) == nil)
        let rows = try database.read { conn in try Int.fetchOne(conn, sql: "SELECT COUNT(*) FROM model_status") }
        #expect(rows == 0)

        let kept = makeEntry(name: "Kept")
        try registry.upsert(kept, secrets: nil)
        registry.writeStatus(ModelTestResult(isOK: true, latencyMs: 5, message: "OK"), for: kept.id)
        #expect(try registry.status(for: kept.id)?.isOK == true)
    }

    @Test("an unknown model leaves the flags out and sends one request (MR-073)")
    func unknownCapabilities() async throws {
        let script = ScriptedRuntime(rounds: [[.textDelta("OK"), .end(stopReason: "end_turn")]])
        let registry = try makePhase4Registry(runtime: script.runtime)
        let entry = makeEntry(model: "unlisted-model")
        try registry.upsert(entry, secrets: nil)

        let result = await registry.test(entry.id)
        #expect(result.isOK)
        #expect(result.tools == nil)
        #expect(result.thinking == nil)
        let json = try AgentsJSON.encodeString(result)
        #expect(!json.contains("tools"))
        #expect(!json.contains("thinking"))
        #expect(script.plugin.builtContexts.count == 1)

        let decoded = try AgentsJSON.decode(ModelTestResult.self, from: #"{"ok":true,"latencyMs":3,"message":"OK"}"#)
        #expect(decoded.tools == nil && decoded.thinking == nil)
        let flagged = ModelTestResult(isOK: true, latencyMs: 3, message: "OK", tools: true, thinking: false)
        #expect(try AgentsJSON.decode(ModelTestResult.self, from: AgentsJSON.encodeString(flagged)) == flagged)
    }

    // MARK: - Usage

    @Test("usage is stamped at most once an hour (MR-074)")
    func usageThrottled() throws {
        let database = try BoundedDatabase(path: ":memory:")
        let clock = TestClock()
        let signal = FakeSignal()
        let registry = try makePhase4Registry(
            database: database, signal: signal, consumer: "Rooster", clock: clock)
        try registry.upsert(makeEntry(roles: ["smart"]), secrets: nil)
        let postsBefore = signal.posts
        let first = clock.now.timeIntervalSince1970

        _ = try registry.resolve(role: "smart")
        #expect(try usageRows(database).map(\.lastUsedAt) == [first])

        clock.advance(minutes: 1)
        _ = try registry.resolve(.role("smart"))
        #expect(try usageRows(database).map(\.lastUsedAt) == [first])

        clock.advance(minutes: 60)
        _ = try registry.resolve(role: "smart")
        let rows = try usageRows(database)
        #expect(rows.count == 1)
        #expect(rows.first?.consumer == "Rooster")
        #expect(rows.first?.lastUsedAt == first + 61 * 60)
        #expect(signal.posts == postsBefore)
    }

    @Test("no consumer, or no entry resolved, records nothing (MR-075)")
    func usageNotRecorded() throws {
        let anonymousDatabase = try BoundedDatabase(path: ":memory:")
        let anonymous = try makePhase4Registry(database: anonymousDatabase)
        try anonymous.upsert(makeEntry(roles: ["smart"]), secrets: nil)
        #expect(try anonymous.resolve(role: "smart") != nil)
        #expect(try usageRows(anonymousDatabase).isEmpty)

        let namedDatabase = try BoundedDatabase(path: ":memory:")
        let named = try makePhase4Registry(database: namedDatabase, consumer: "Rooster")
        try named.upsert(makeEntry(roles: ["smart"]), secrets: nil)
        #expect(try named.resolve(role: "fast") == nil)
        #expect(try named.resolve(.config(id: UUID(), model: nil)) == nil)
        #expect(try usageRows(namedDatabase).isEmpty)
    }

    @Test("consumers lists the newest first (MR-076)")
    func consumersNewestFirst() throws {
        let database = try BoundedDatabase(path: ":memory:")
        let clock = TestClock()
        let stenographer = try makePhase4Registry(database: database, consumer: "Stenographer", clock: clock)
        let rooster = try makePhase4Registry(database: database, consumer: "Rooster", clock: clock)
        let entry = makeEntry(roles: ["smart"])
        let idle = makeEntry(name: "Idle")
        try stenographer.upsert(entry, secrets: nil)
        try stenographer.upsert(idle, secrets: nil)

        _ = try stenographer.resolve(.config(id: entry.id, model: nil))
        clock.advance(minutes: 60)
        _ = try rooster.resolve(role: "smart")

        #expect(try rooster.consumers(of: entry.id) == ["Rooster", "Stenographer"])
        #expect(try rooster.consumers(of: idle.id) == [])
        #expect(try rooster.consumers(of: UUID()) == [])
    }

    @Test("remove deletes the entry's status and usage rows only (MR-077)")
    func removeClearsStatusAndUsage() async throws {
        let database = try BoundedDatabase(path: ":memory:")
        let clock = TestClock()
        let script = ScriptedRuntime(rounds: [
            [.textDelta("OK"), .end(stopReason: "end_turn")],
            [.textDelta("OK"), .end(stopReason: "end_turn")]
        ])
        let rooster = try makePhase4Registry(
            database: database, runtime: script.runtime, consumer: "Rooster", clock: clock)
        let other = try makePhase4Registry(database: database, consumer: "Other", clock: clock)
        let removed = makeEntry(name: "Removed")
        let kept = makeEntry(name: "Kept")
        try rooster.upsert(removed, secrets: nil)
        try rooster.upsert(kept, secrets: nil)
        _ = await rooster.test(removed.id)
        _ = await rooster.test(kept.id)
        for registry in [rooster, other] {
            _ = try registry.resolve(.config(id: removed.id, model: nil))
        }
        _ = try rooster.resolve(.config(id: kept.id, model: nil))

        try rooster.remove(removed.id)
        #expect(try rooster.status(for: removed.id) == nil)
        #expect(try rooster.consumers(of: removed.id) == [])
        #expect(try rooster.status(for: kept.id) != nil)
        #expect(try rooster.consumers(of: kept.id) == ["Rooster"])

        // An id with no entry leaves both tables alone, even rows it names.
        let orphan = UUID()
        try database.write { conn in
            try conn.execute(
                sql: "INSERT INTO model_usage (entry_id, consumer, last_used_at) VALUES (?, 'X', 0)",
                arguments: [orphan.uuidString])
        }
        try rooster.remove(orphan)
        #expect(try rooster.consumers(of: orphan) == ["X"])
    }

    // MARK: - Reachability

    @Test("reachability lists models and writes nothing (MR-078)")
    func reachability() async throws {
        let script = ScriptedRuntime()
        let signal = FakeSignal()
        let database = try BoundedDatabase(path: ":memory:")
        let registry = try makePhase4Registry(
            database: database, runtime: script.runtime, signal: signal, consumer: "Rooster")
        let reachable = makeEntry()
        let missing = ModelEntry(configuration: AIProviderConfiguration(
            name: "Missing", pluginIdentifier: "com.test.missing", templateId: "t"))
        try registry.upsert(reachable, secrets: nil)
        try registry.upsert(missing, secrets: nil)
        let postsBefore = signal.posts

        #expect(await registry.reachability(reachable.id) == .reachable)
        #expect(await registry.reachability(missing.id)
            == .unreachable(ModelRegistryError.pluginNotInstalled("com.test.missing").localizedDescription))
        #expect(script.roundsStarted == 0)
        #expect(try registry.statuses().isEmpty)
        #expect(try usageRows(database).isEmpty)
        #expect(signal.posts == postsBefore)
    }
}
