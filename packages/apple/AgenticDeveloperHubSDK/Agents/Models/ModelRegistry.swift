import Foundation
import AgenticDeveloperHubSDKCore
import AgenticDeveloperHubSDKDatabase
import AIPluginKit
import GRDB
import os

/// The suite's shared list of model configurations: one SQLite file every app
/// and daemon on the Mac opens, secrets in the shared Keychain group, and a
/// Darwin notification after every write so each process re-reads.
public final class ModelRegistry: Sendable {

    /// The Darwin notification every write posts.
    public static let changeNotificationName = "com.agenticdevelopmentstudio.models.changed"

    /// `~/Library/Application Support/com.agenticdevelopmentstudio.models/models.sqlite`
    public static var defaultStoreURL: URL {
        FileManager.default.homeDirectoryForCurrentUser
            .appendingPathComponent("Library/Application Support", isDirectory: true)
            .appendingPathComponent("com.agenticdevelopmentstudio.models", isDirectory: true)
            .appendingPathComponent("models.sqlite")
    }

    let database: BoundedDatabase
    private let secrets: any ModelSecretStore
    private let runtime: DaemonAIChat.PluginRuntime
    /// Where plugins are looked for; the agent host loads from the same places.
    let searchPaths: [URL]
    /// The name the host app shows for itself ("Rooster"); a resolve records
    /// it in `model_usage`. nil records nothing.
    let consumer: String?
    /// Where a tested model's capabilities are looked up.
    let catalog: AIModelCatalog
    /// The clock usage stamps, test times and role assignments read.
    let now: @Sendable () -> Date
    private let signal: any CrossProcessSignal
    private let makeSignal: @Sendable () -> any CrossProcessSignal

    /// Opens (creating when absent) the registry at `storeURL`.
    public convenience init(
        storeURL: URL = ModelRegistry.defaultStoreURL,
        secrets: any ModelSecretStore = SharedGroupModelSecrets(),
        runtime: DaemonAIChat.PluginRuntime = .live,
        consumer: String? = nil
    ) throws {
        try FileManager.default.createDirectory(
            at: storeURL.deletingLastPathComponent(), withIntermediateDirectories: true)
        try self.init(
            database: BoundedDatabase(path: storeURL.path), secrets: secrets, runtime: runtime,
            consumer: consumer)
    }

    /// The registry on an open database (a test passes `:memory:`).
    /// - Parameters:
    ///   - searchPaths: where plugins are looked for; the daemon's defaults.
    ///   - consumer: the host app's display name, recorded in `model_usage`
    ///     by every resolve that returns an entry (at most hourly); nil records nothing.
    ///   - catalog: where `test` looks up the tested model's capabilities.
    ///   - now: the clock for usage stamps, test times and role assignments.
    ///   - makeSignal: the change signal; one instance posts, and each
    ///     `changes` stream observes its own.
    public init(
        database: BoundedDatabase,
        secrets: any ModelSecretStore,
        runtime: DaemonAIChat.PluginRuntime = .live,
        searchPaths: [URL] = DaemonAIChat.pluginSearchPaths(),
        consumer: String? = nil,
        catalog: AIModelCatalog = .shared,
        now: @escaping @Sendable () -> Date = { Date() },
        makeSignal: @escaping @Sendable () -> any CrossProcessSignal = {
            DarwinNotificationSignal(name: ModelRegistry.changeNotificationName)
        }
    ) throws {
        self.database = database
        self.secrets = secrets
        self.runtime = runtime
        self.searchPaths = searchPaths
        self.consumer = consumer
        self.catalog = catalog
        self.now = now
        self.makeSignal = makeSignal
        self.signal = makeSignal()
        try Self.migrator().migrate(database.writer)
        migrateLegacySecrets()
    }

    // MARK: - Entries

    /// Every entry, by name (case-insensitive), then id. A row that fails to
    /// decode is skipped and logged with its id, so one corrupt row never hides
    /// the others.
    public func list() throws -> [ModelEntry] {
        let rows = try database.read { conn in
            try Row.fetchAll(conn, sql: "SELECT id, json FROM model_entries")
        }
        return rows.compactMap { row -> ModelEntry? in
            let id: String = row["id"]
            let json: String = row["json"]
            do {
                return try AgentsJSON.decode(ModelEntry.self, from: json)
            } catch {
                logger.error("""
                    Skipping model entry \(id, privacy: .public): \(error.localizedDescription, privacy: .public)
                    """)
                return nil
            }
        }.sorted(by: Self.byName)
    }

    public func get(_ id: UUID) throws -> ModelEntry? {
        let row = try database.read { conn in
            try String.fetchOne(conn, sql: "SELECT json FROM model_entries WHERE id = ?", arguments: [id.uuidString])
        }
        return try row.map { try AgentsJSON.decode(ModelEntry.self, from: $0) }
    }

    /// Inserts or replaces `entry`. `secrets` nil leaves the stored secrets
    /// (and `secretFields`) as they are; a dictionary replaces them, an empty
    /// value or a field left out removing that secret. `createdAt` is kept from
    /// the stored entry, and `updatedAt` is now. The stored row is read and
    /// written in one transaction, so concurrent upserts of one id are
    /// last-writer-wins and never lose `createdAt`. A secret that cannot be
    /// removed stays listed in `secretFields`, and the call throws after the
    /// row is written. A failed secret write or row write puts every secret
    /// the call touched back as it was, then throws.
    public func upsert(_ entry: ModelEntry, secrets newSecrets: [String: String]?) throws {
        try Self.validate(entry)
        var entry = entry
        entry.updatedAt = Date()
        var failedRemoval: Error?
        var newFields: [String]?
        var journal = ModelSecretJournal(store: secrets, entry: entry.id, logger: logger)
        do {
            if let newSecrets {
                let kept = newSecrets.filter { !$0.value.isEmpty }
                for field in kept.keys.sorted() {
                    try journal.set(kept[field] ?? "", field: field)
                }
                var fields = Set(kept.keys)
                let stale = Set(try get(entry.id)?.secretFields ?? []).subtracting(kept.keys)
                for field in stale.sorted() {
                    do {
                        try journal.remove(field: field)
                    } catch {
                        fields.insert(field)
                        failedRemoval = failedRemoval ?? error
                    }
                }
                newFields = fields.sorted()
            }
            try database.write { conn in
                let row = try String.fetchOne(
                    conn, sql: "SELECT json FROM model_entries WHERE id = ?", arguments: [entry.id.uuidString])
                let existing = try row.map { try AgentsJSON.decode(ModelEntry.self, from: $0) }
                entry.createdAt = existing?.createdAt ?? entry.createdAt
                entry.secretFields = newFields ?? existing?.secretFields ?? entry.secretFields
                try conn.execute(
                    sql: """
                        INSERT INTO model_entries (id, json, updated_at) VALUES (?, ?, ?)
                        ON CONFLICT(id) DO UPDATE SET json = excluded.json, updated_at = excluded.updated_at
                        """,
                    arguments: [entry.id.uuidString, try AgentsJSON.encodeString(entry),
                                entry.updatedAt.timeIntervalSince1970])
            }
        } catch {
            journal.rollback()
            throw error
        }
        signal.post()
        if let failedRemoval { throw failedRemoval }
    }

    /// Inserts `entry` only when no entry has its id, else throws
    /// `ModelRegistryError.duplicate`. The check and the insert are one
    /// `IMMEDIATE` transaction, so concurrent creates of one id, in this
    /// process or another, store one row. A duplicate is found before any
    /// secret is written; `secrets` nil keeps the entry's own `secretFields`,
    /// a dictionary's non-empty values are stored and named. A failed secret
    /// write, insert or commit puts the touched secrets back and throws.
    @discardableResult
    public func create(_ entry: ModelEntry, secrets newSecrets: [String: String]? = nil) throws -> ModelEntry {
        try Self.validate(entry)
        var entry = entry
        entry.updatedAt = Date()
        var journal = ModelSecretJournal(store: secrets, entry: entry.id, logger: logger)
        do {
            try database.writeWithoutTransaction { conn in
                try conn.inTransaction(.immediate) {
                    let exists = try Bool.fetchOne(
                        conn, sql: "SELECT EXISTS(SELECT 1 FROM model_entries WHERE id = ?)",
                        arguments: [entry.id.uuidString]) ?? false
                    if exists { throw ModelRegistryError.duplicate(entry.id) }
                    if let newSecrets {
                        let kept = newSecrets.filter { !$0.value.isEmpty }
                        for field in kept.keys.sorted() {
                            try journal.set(kept[field] ?? "", field: field)
                        }
                        entry.secretFields = kept.keys.sorted()
                    }
                    try conn.execute(
                        sql: "INSERT INTO model_entries (id, json, updated_at) VALUES (?, ?, ?)",
                        arguments: [entry.id.uuidString, try AgentsJSON.encodeString(entry),
                                    entry.updatedAt.timeIntervalSince1970])
                    return .commit
                }
            }
        } catch {
            journal.rollback()
            throw error
        }
        signal.post()
        return entry
    }

    /// Removes the entry, its secrets and its `model_status` and
    /// `model_usage` rows. Removing an absent id is not an error and leaves
    /// those tables alone. The secrets go first: one that cannot be removed
    /// throws and leaves the entry stored, so the removal can be retried.
    public func remove(_ id: UUID) throws {
        let existing = try get(id)
        for field in existing?.secretFields ?? [] {
            try secrets.remove(for: id, field: field)
        }
        try database.write { conn in
            let key = id.uuidString
            let exists = try Bool.fetchOne(
                conn, sql: "SELECT EXISTS(SELECT 1 FROM model_entries WHERE id = ?)", arguments: [key]) ?? false
            guard exists else { return }
            try conn.execute(sql: "DELETE FROM model_status WHERE entry_id = ?", arguments: [key])
            try conn.execute(sql: "DELETE FROM model_usage WHERE entry_id = ?", arguments: [key])
            try conn.execute(sql: "DELETE FROM model_entries WHERE id = ?", arguments: [key])
        }
        signal.post()
    }

    // MARK: - Roles

    /// Makes `role` exclusive to `entryId`: in one write transaction, removes
    /// it from every entry that holds it, then adds it to `entryId` when one
    /// is given. Only changed rows are rewritten (with `updatedAt` now), and
    /// the change signal posts once after the commit. Throws `notFound`, and
    /// changes nothing, when `entryId` names no entry. A row that does not
    /// decode is left as it is.
    public func assignRole(_ role: String, to entryId: UUID?) throws {
        let stamp = now()
        try database.write { conn in
            let rows = try Row.fetchAll(conn, sql: "SELECT json FROM model_entries")
            let entries = rows.compactMap { row -> ModelEntry? in
                let json: String = row["json"]
                return try? AgentsJSON.decode(ModelEntry.self, from: json)
            }
            if let entryId, !entries.contains(where: { $0.id == entryId }) {
                throw ModelRegistryError.notFound(entryId)
            }
            for var entry in entries {
                var roles = entry.roles.filter { $0 != role }
                if entry.id == entryId { roles.append(role) }
                guard roles != entry.roles else { continue }
                entry.roles = roles
                entry.updatedAt = stamp
                try conn.execute(
                    sql: "UPDATE model_entries SET json = ?, updated_at = ? WHERE id = ?",
                    arguments: [try AgentsJSON.encodeString(entry), stamp.timeIntervalSince1970,
                                entry.id.uuidString])
            }
        }
        signal.post()
    }

    // MARK: - Legacy secrets

    /// What `migrateLegacySecrets` did, by entry id. No secret values.
    public struct LegacySecretMigration: Sendable, Equatable {
        /// Entries that had at least one secret copied into the registry's namespace.
        public var migrated: [UUID] = []
        /// Entries with a copy that failed; the next open retries them.
        public var failed: [UUID] = []

        public init(migrated: [UUID] = [], failed: [UUID] = []) {
            self.migrated = migrated
            self.failed = failed
        }
    }

    /// Copies the secrets of entries stored before registry secrets had a
    /// Keychain namespace of their own: for each entry with secret fields none
    /// of which has a value in the registry's namespace, each field's value in
    /// the app's provider account (`ModelSecretStore.legacyValue`) is copied
    /// in. The provider accounts are only read, never changed or removed.
    ///
    /// It runs on every open, because every process (app, daemon, CLI) opens a
    /// registry before it can read a secret through it. An entry already
    /// copied is skipped, so a second run changes nothing, and two processes
    /// running it at once write the same values. A field is re-checked just
    /// before its write, so a value set since the entry was checked is kept.
    /// A failure is logged (ids and field names only) and retried at the next
    /// open; it never stops the registry opening.
    @discardableResult
    func migrateLegacySecrets() -> LegacySecretMigration {
        var result = LegacySecretMigration()
        let entries: [ModelEntry]
        do {
            entries = try list()
        } catch {
            logger.error("""
                Legacy secret migration could not list entries: \(error.localizedDescription, privacy: .public)
                """)
            return result
        }
        for entry in entries where !entry.secretFields.isEmpty {
            if entry.secretFields.contains(where: { secrets.value(for: entry.id, field: $0) != nil }) { continue }
            var copied = false
            var failed = false
            for field in entry.secretFields {
                guard let legacy = secrets.legacyValue(for: entry.id, field: field), !legacy.isEmpty,
                      secrets.value(for: entry.id, field: field) == nil else { continue }
                do {
                    try secrets.set(legacy, for: entry.id, field: field)
                    copied = true
                } catch {
                    failed = true
                    logger.error("""
                        Could not copy legacy secret '\(field, privacy: .public)' of model entry \
                        \(entry.id.uuidString, privacy: .public): \(error.localizedDescription, privacy: .public)
                        """)
                }
            }
            if copied { result.migrated.append(entry.id) }
            if failed { result.failed.append(entry.id) }
        }
        if !result.migrated.isEmpty || !result.failed.isEmpty {
            logger.info("""
                Legacy secret migration: \(result.migrated.count, privacy: .public) entries copied, \
                \(result.failed.count, privacy: .public) failed
                """)
        }
        return result
    }

    // MARK: - Resolution

    /// The first enabled entry holding `role`, by name.
    /// With a `consumer`, the entry returned is recorded in `model_usage`.
    public func resolve(role: String) throws -> ModelEntry? {
        let entry = try firstEntry(holding: role)
        if let entry { recordUsage(of: entry.id) }
        return entry
    }

    private func firstEntry(holding role: String) throws -> ModelEntry? {
        try list().first { $0.enabled && $0.roles.contains(role) }
    }

    /// The entry, model and secrets a selector names, or nil when no enabled
    /// entry matches. A `.config` selector naming a disabled entry resolves to
    /// nil too: disabling an entry takes it out of service everywhere. With a
    /// `consumer`, the entry returned is recorded in `model_usage`.
    public func resolve(_ selector: ModelSelector) throws -> ResolvedModel? {
        let entry: ModelEntry?
        let model: String?
        switch selector {
        case .role(let role):
            entry = try firstEntry(holding: role)
            model = entry?.effectiveModel
        case let .config(id, override):
            entry = try get(id).flatMap { $0.enabled ? $0 : nil }
            model = override.flatMap { $0.isEmpty ? nil : $0 } ?? entry?.effectiveModel
        }
        guard let entry else { return nil }
        recordUsage(of: entry.id)
        return ResolvedModel(entry: entry, model: model, secrets: secretValues(of: entry))
    }

    // MARK: - Plugins

    /// The installed plugins, read from their descriptors (no code is loaded),
    /// with each plugin the host refused (an AIPluginKit ABI mismatch) listed
    /// with its `loadError` and no templates — unless a loadable copy of it was
    /// found too, which is the one the host uses, so each plugin is listed once.
    public func plugins() async -> [PluginSummary] {
        let accepted = await runtime.discover(searchPaths).map(PluginSummary.init)
        let acceptedIds = Set(accepted.map(\.identifier))
        let refused = await runtime.refused(searchPaths)
            .filter { !acceptedIds.contains($0.identifier) }
            .map(PluginSummary.init(refused:))
        return (accepted + refused)
            .sorted { $0.displayName.localizedCaseInsensitiveCompare($1.displayName) == .orderedAscending }
    }

    /// The models the entry's provider offers now: its live list when the
    /// provider has one and answers, else the template's static list.
    public func listModels(_ id: UUID) async throws -> [String] {
        guard let entry = try get(id) else { throw ModelRegistryError.notFound(id) }
        let descriptor = try await descriptor(for: entry)
        let config = entry.configuration
        guard let template = descriptor.template(id: config.templateId) else {
            throw ModelRegistryError.unknownTemplate(plugin: config.pluginIdentifier, template: config.templateId)
        }
        let apiKey = secretValues(of: entry)["apiKey"]
        let baseURL = entry.fields["baseURL"]
        // The managers are main-actor objects; only the source they pick is
        // needed, and loading it runs off the main actor.
        let source = await MainActor.run {
            ProviderModels.manager(
                pluginIdentifier: config.pluginIdentifier, template: template, baseURL: baseURL, apiKey: apiKey
            ).source
        }
        if let loaded = await source?.load() {
            return loaded.list.allIDs
        }
        return template.models
    }

    /// A one-line round trip to the entry's default model, with the tested
    /// model's `tools` and `thinking` from the plugin's capabilities (no
    /// extra call). The result is stored in `model_status` whenever the entry
    /// exists, success or failure, without posting the change signal.
    public func test(_ id: UUID) async -> ModelTestResult {
        let clock = ContinuousClock()
        let start = clock.now
        func milliseconds() -> Int {
            let elapsed = start.duration(to: clock.now).components
            return Int(elapsed.seconds) * 1000 + Int(elapsed.attoseconds / 1_000_000_000_000_000)
        }
        let entry: ModelEntry
        do {
            guard let found = try get(id) else { throw ModelRegistryError.notFound(id) }
            entry = found
        } catch {
            return ModelTestResult(isOK: false, latencyMs: milliseconds(), message: error.localizedDescription)
        }
        var flags: (tools: Bool?, thinking: Bool?) = (nil, nil)
        var result: ModelTestResult
        do {
            let resolved = ResolvedModel(entry: entry, model: entry.effectiveModel, secrets: secretValues(of: entry))
            try await throwIfRefused(entry.configuration.pluginIdentifier)
            let (plugin, descriptor) = try await runtime.load(entry.configuration.pluginIdentifier, searchPaths)
            let request = resolved.request(descriptor: descriptor)
            flags = capabilityFlags(
                model: request.model, template: descriptor.template(id: entry.configuration.templateId))
            let reply = try await roundTrip(plugin: plugin, model: request.model, config: request.config)
            result = reply.isEmpty
                ? ModelTestResult(isOK: false, latencyMs: milliseconds(), message: "Empty reply from the model")
                : ModelTestResult(isOK: true, latencyMs: milliseconds(), message: reply)
        } catch {
            result = ModelTestResult(isOK: false, latencyMs: milliseconds(), message: error.localizedDescription)
        }
        result.tools = flags.tools
        result.thinking = flags.thinking
        writeStatus(result, for: id)
        return result
    }

    /// Sends the test prompt and returns the reply, trimmed.
    private func roundTrip(plugin: any AIPlugin, model: String, config: AIPluginConfig) async throws -> String {
        let context = AIChatContext(
            messages: [AIChatMessage(role: .user, content: "Reply with the single word OK.")],
            model: model,
            systemPrompt: nil,
            maxTokens: 64,
            config: config)
        let spec = try plugin.buildRequest(context)
        var reply = ""
        streamLoop: for try await event in runtime.run(spec, plugin) {
            switch event {
            case .textDelta(let text): reply += text
            case .end: break streamLoop
            case .thinkingDelta, .toolUse, .usage: continue
            }
        }
        return reply.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    // MARK: - Changes

    /// Yields once for every write by any process, this one included. Each
    /// stream observes its own signal, released when the stream ends.
    public var changes: AsyncStream<Void> {
        let (stream, continuation) = AsyncStream<Void>.makeStream(bufferingPolicy: .bufferingNewest(1))
        let observer = makeSignal()
        observer.observe { continuation.yield(()) }
        // Holding the observer in the termination handler keeps it alive for
        // exactly as long as the stream.
        continuation.onTermination = { _ in _ = observer }
        return stream
    }

    // MARK: - Loading a plugin

    /// The descriptor of the entry's plugin, from discovery (no code loaded).
    func descriptor(for entry: ModelEntry) async throws -> AIPluginDescriptor {
        let pluginId = entry.configuration.pluginIdentifier
        guard let descriptor = await runtime.discover(searchPaths).first(where: { $0.identifier == pluginId }) else {
            try await throwIfRefused(pluginId)
            throw ModelRegistryError.pluginNotInstalled(pluginId)
        }
        return descriptor
    }

    /// Throws `pluginIncompatible` when discovery refused the plugin and found no
    /// loadable copy of it. The first loadable copy wins, so a stale copy later in
    /// the search paths (an old `~/.agenticplugins` bundle behind the host's own
    /// `PlugIns`) never shadows a good one.
    func throwIfRefused(_ pluginId: String) async throws {
        guard await !runtime.discover(searchPaths).contains(where: { $0.identifier == pluginId }) else { return }
        if let failure = await runtime.refused(searchPaths).first(where: { $0.identifier == pluginId }) {
            throw ModelRegistryError.pluginIncompatible(plugin: pluginId, message: failure.message)
        }
    }

    // MARK: - Helpers

    func secretValues(of entry: ModelEntry) -> [String: String] {
        var values: [String: String] = [:]
        for field in entry.secretFields {
            values[field] = secrets.value(for: entry.id, field: field)
        }
        return values
    }

    private static func validate(_ entry: ModelEntry) throws {
        if let budget = entry.thinkingBudgetTokens, !ModelEntry.thinkingBudgetRange.contains(budget) {
            throw ModelRegistryError.invalidThinkingBudget(budget)
        }
        let config = entry.configuration
        if config.name.trimmingCharacters(in: .whitespaces).isEmpty {
            throw ModelRegistryError.invalidEntry("A model entry needs a name")
        }
        if config.pluginIdentifier.isEmpty {
            throw ModelRegistryError.invalidEntry("A model entry needs a plugin identifier")
        }
        if config.templateId.isEmpty {
            throw ModelRegistryError.invalidEntry("A model entry needs a template id")
        }
    }

    private static func byName(_ lhs: ModelEntry, _ rhs: ModelEntry) -> Bool {
        switch lhs.configuration.name.localizedCaseInsensitiveCompare(rhs.configuration.name) {
        case .orderedAscending: return true
        case .orderedDescending: return false
        case .orderedSame: return lhs.id.uuidString < rhs.id.uuidString
        }
    }

    static func migrator() -> DatabaseMigrator {
        var migrator = DatabaseMigrator()
        migrator.registerMigration("models-v1") { conn in
            try conn.execute(sql: """
                CREATE TABLE model_entries (
                    id TEXT PRIMARY KEY NOT NULL,
                    json TEXT NOT NULL,
                    updated_at REAL
                )
                """)
        }
        // Status and usage change without the user editing an entry, so they
        // live beside `model_entries`, which a `models-v1` reader still reads as is.
        migrator.registerMigration("models-v2") { conn in
            try conn.execute(sql: """
                CREATE TABLE model_status (
                    entry_id TEXT PRIMARY KEY NOT NULL,
                    ok INTEGER NOT NULL,
                    latency_ms INTEGER NOT NULL,
                    message TEXT NOT NULL,
                    tools INTEGER,
                    thinking INTEGER,
                    tested_at REAL NOT NULL
                )
                """)
            try conn.execute(sql: """
                CREATE TABLE model_usage (
                    entry_id TEXT NOT NULL,
                    consumer TEXT NOT NULL,
                    last_used_at REAL NOT NULL,
                    PRIMARY KEY (entry_id, consumer)
                )
                """)
        }
        return migrator
    }
}

extension ModelRegistry: Loggable {
    public static nonisolated let logger = makeLogger()
}

extension ResolvedModel {

    /// The model id and value bag a request to this entry uses: the template's
    /// default values under the entry's fields, its secrets, then the model
    /// (the resolved one, else the template's default).
    public func request(descriptor: AIPluginDescriptor) -> (model: String, config: AIPluginConfig) {
        let templateId = entry.configuration.templateId
        let model = descriptor.effectiveModel(stored: model, templateId: templateId)
        var fields = descriptor.template(id: templateId)?.defaultValues ?? [:]
        fields.merge(entry.fields) { _, stored in stored }
        let values = descriptor.requestValues(templateId: templateId, fields: fields, secrets: secrets, model: model)
        return (model, AIPluginConfig(values))
    }
}
