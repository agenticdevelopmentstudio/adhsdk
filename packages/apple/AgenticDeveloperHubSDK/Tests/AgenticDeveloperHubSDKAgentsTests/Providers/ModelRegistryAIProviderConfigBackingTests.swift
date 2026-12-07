// Tests/AgenticDeveloperHubSDKAgentsTests/Providers/ModelRegistryAIProviderConfigBackingTests.swift
//
// The LLM Providers panel's registry backing (recipe ai-providers-panel
// 1.1.0, providers-backing-*, vectors 023–026): configurations, field and
// secret values, model, the per-app selection and the change mapping, on an
// in-memory registry. The real registry is never opened.
import Testing
import Foundation
import Combine
import AIPluginKit
import AgenticDeveloperHubSDKDatabase
@testable import AgenticDeveloperHubSDKAgents

/// `FakeModelSecrets`, with fields whose read fails (answers nil) on demand.
private final class FlakySecrets: ModelSecretStore, @unchecked Sendable {
    private let lock = NSLock()
    private let store = FakeModelSecrets()
    private var failing: Set<String> = []

    var unreadable: Set<String> {
        get { lock.withLock { failing } }
        set { lock.withLock { failing = newValue } }
    }

    func value(for entry: UUID, field: String) -> String? {
        if unreadable.contains(field) { return nil }
        return store.value(for: entry, field: field)
    }

    func set(_ value: String, for entry: UUID, field: String) throws {
        try store.set(value, for: entry, field: field)
    }

    func remove(for entry: UUID, field: String) throws {
        try store.remove(for: entry, field: field)
    }
}

/// A registry, a second one on the same database standing for another
/// process, and a backing over the first with defaults of its own.
@MainActor
private struct Fixture {
    let database: BoundedDatabase
    let secrets = FlakySecrets()
    let signal = FakeSignal()
    let registry: ModelRegistry
    let other: ModelRegistry
    let suiteName = "test.model-registry-backing.\(UUID().uuidString)"
    let defaults: UserDefaults

    static let origin = "com.example.host"

    init() throws {
        database = try BoundedDatabase(path: ":memory:")
        registry = try makeRegistry(secrets: secrets, signal: signal, database: database)
        other = try makeRegistry(secrets: secrets, signal: signal, database: database)
        defaults = try #require(UserDefaults(suiteName: suiteName))
    }

    func backing(defaults: UserDefaults? = nil) -> ModelRegistryAIProviderConfigBacking {
        ModelRegistryAIProviderConfigBacking(
            registry: registry, origin: Self.origin, defaults: defaults ?? self.defaults)
    }

    func tearDown() {
        defaults.removePersistentDomain(forName: suiteName)
    }
}

private let baseURLField = AIPluginDescriptor.Field(key: "baseURL", label: "Base URL", kind: .text)
private let apiKeyField = AIPluginDescriptor.Field(key: "apiKey", label: "API key", kind: .secret)

private func configuration(_ name: String, id: UUID = UUID()) -> AIProviderConfiguration {
    AIProviderConfiguration(
        id: id, name: name, pluginIdentifier: FakePluginConstants.identifier,
        templateId: FakePluginConstants.templateId)
}

@MainActor
@Suite("ModelRegistryAIProviderConfigBacking")
struct RegistryProviderBackingTests {

    // MARK: - providers-backing-configurations (023)

    @Test("configurations follow list() order; add, rename and remove reach the registry (023)")
    func configurationsRoundTrip() throws {
        let fixture = try Fixture()
        defer { fixture.tearDown() }
        let entryB = makeEntry(name: "B")
        let entryA = makeEntry(name: "A")
        try fixture.registry.upsert(entryB, secrets: nil)
        try fixture.registry.upsert(entryA, secrets: nil)
        let backing = fixture.backing()
        #expect(backing.configurations.map(\.name) == ["A", "B"])

        let added = configuration("C")
        var renamedA = entryA.configuration
        renamedA.name = "A2"
        backing.configurations = [renamedA, entryB.configuration, added]
        #expect(backing.configurations.map(\.name) == ["A2", "B", "C"])
        let created = try #require(try fixture.registry.get(added.id))
        #expect(created.enabled)
        #expect(created.origin == Fixture.origin)
        #expect(try fixture.registry.get(entryA.id)?.configuration.name == "A2")

        backing.configurations = [renamedA, added]
        #expect(try fixture.registry.get(entryB.id) == nil)
        #expect(backing.configurations.map(\.name) == ["A2", "C"])
    }

    @Test("values seeded before a configuration is added are stored with its entry")
    func seededValuesFollowTheNewEntry() throws {
        let fixture = try Fixture()
        defer { fixture.tearDown() }
        let backing = fixture.backing()
        let config = configuration("New")
        backing.setFieldValue("https://seeded.invalid", config: config.id, field: "baseURL", secure: false)
        backing.setFieldValue("seeded-key", config: config.id, field: "apiKey", secure: true)
        backing.setModel(FakePluginConstants.promptedModel, config: config.id)
        #expect(backing.model(config: config.id) == FakePluginConstants.promptedModel)
        #expect(try fixture.registry.get(config.id) == nil)

        backing.configurations = [config]
        let entry = try #require(try fixture.registry.get(config.id))
        #expect(entry.fields["baseURL"] == "https://seeded.invalid")
        #expect(entry.model == FakePluginConstants.promptedModel)
        #expect(entry.secretFields == ["apiKey"])
        #expect(backing.fieldValue(config: config.id, field: "apiKey", secure: true) == "seeded-key")
    }

    // MARK: - providers-backing-fields (024)

    @Test("fields read from fields, secrets from the secret set; clearing drops the key (024)")
    func fieldsAndSecrets() throws {
        let fixture = try Fixture()
        defer { fixture.tearDown() }
        var entry = makeEntry(name: "Keyed")
        entry.fields = ["baseURL": "https://example.invalid/v1"]
        try fixture.registry.upsert(entry, secrets: ["apiKey": "secret-1", "token": "secret-2"])
        let backing = fixture.backing()

        #expect(backing.fieldValue(config: entry.id, field: "baseURL", secure: false) == "https://example.invalid/v1")
        #expect(backing.fieldValue(config: entry.id, field: "apiKey", secure: true) == "secret-1")
        #expect(backing.hasStoredSecret(config: entry.id, field: "apiKey"))
        #expect(!backing.secretIsUnreadable(config: entry.id, field: "apiKey"))

        backing.setFieldValue("https://other.invalid", config: entry.id, field: "baseURL", secure: false)
        #expect(try fixture.registry.get(entry.id)?.fields["baseURL"] == "https://other.invalid")

        backing.clearSecret(config: entry.id, field: "apiKey")
        #expect(!backing.hasStoredSecret(config: entry.id, field: "apiKey"))
        let stored = try #require(try fixture.registry.get(entry.id))
        #expect(stored.secretFields == ["token"])
        #expect(fixture.registry.secretValues(of: stored) == ["token": "secret-2"])

        backing.setFieldValue("secret-3", config: entry.id, field: "apiKey", secure: true)
        #expect(backing.fieldValue(config: entry.id, field: "apiKey", secure: true) == "secret-3")
        #expect(backing.fieldValue(config: entry.id, field: "token", secure: true) == "secret-2")
    }

    @Test("a secret whose read fails is unreadable, and a write that would drop it is skipped (024)")
    func unreadableSecret() throws {
        let fixture = try Fixture()
        defer { fixture.tearDown() }
        let entry = makeEntry(name: "Locked")
        try fixture.registry.upsert(entry, secrets: ["apiKey": "secret-1", "token": "secret-2"])
        let backing = fixture.backing()
        fixture.secrets.unreadable = ["token"]

        #expect(backing.secretIsUnreadable(config: entry.id, field: "token"))
        #expect(!backing.secretIsUnreadable(config: entry.id, field: "apiKey"))
        #expect(!backing.secretIsUnreadable(config: entry.id, field: "missing"))
        #expect(backing.fieldValue(config: entry.id, field: "token", secure: true) == "")

        backing.setFieldValue("secret-3", config: entry.id, field: "apiKey", secure: true)
        fixture.secrets.unreadable = []
        let stored = try #require(try fixture.registry.get(entry.id))
        #expect(fixture.registry.secretValues(of: stored) == ["apiKey": "secret-1", "token": "secret-2"])
    }

    @Test("the model is the entry's model; clear empties fields, secrets and model")
    func modelAndClear() throws {
        let fixture = try Fixture()
        defer { fixture.tearDown() }
        var entry = makeEntry(name: "Modelled", model: FakePluginConstants.nativeModel)
        entry.fields = ["baseURL": "https://example.invalid", "authMode": "key"]
        try fixture.registry.upsert(entry, secrets: ["apiKey": "secret-1"])
        let backing = fixture.backing()

        #expect(backing.model(config: entry.id) == FakePluginConstants.nativeModel)
        backing.setModel(FakePluginConstants.promptedModel, config: entry.id)
        #expect(try fixture.registry.get(entry.id)?.model == FakePluginConstants.promptedModel)
        backing.setModel("", config: entry.id)
        #expect(try fixture.registry.get(entry.id)?.model == nil)

        backing.clear(config: entry.id, fields: [baseURLField, apiKeyField])
        let stored = try #require(try fixture.registry.get(entry.id))
        #expect(stored.fields == ["authMode": "key"])
        #expect(stored.secretFields.isEmpty)
        #expect(stored.model == nil)
    }

    @Test("a write starts from the stored row, so another writer's role and thinking budget survive it")
    func writesKeepAnotherWritersChanges() throws {
        let fixture = try Fixture()
        defer { fixture.tearDown() }
        let entry = makeEntry(name: "Shared")
        try fixture.registry.upsert(entry, secrets: nil)
        let backing = fixture.backing()

        // Another writer changes the row; the backing has not seen its signal yet.
        try fixture.other.assignRole("smart", to: entry.id)
        var budgeted = try #require(try fixture.other.get(entry.id))
        budgeted.thinkingBudgetTokens = 2048
        try fixture.other.upsert(budgeted, secrets: nil)

        backing.setFieldValue("https://example.invalid", config: entry.id, field: "baseURL", secure: false)
        backing.setModel(FakePluginConstants.promptedModel, config: entry.id)
        var renamed = entry.configuration
        renamed.name = "Shared 2"
        backing.configurations = [renamed]

        let stored = try #require(try fixture.registry.get(entry.id))
        #expect(stored.roles == ["smart"])
        #expect(stored.thinkingBudgetTokens == 2048)
        #expect(stored.fields["baseURL"] == "https://example.invalid")
        #expect(stored.model == FakePluginConstants.promptedModel)
        #expect(stored.configuration.name == "Shared 2")
    }

    @Test("clear skips the whole write when a secret it must keep cannot be read")
    func clearWithAnUnreadableKeptSecretChangesNothing() throws {
        let fixture = try Fixture()
        defer { fixture.tearDown() }
        var entry = makeEntry(name: "Locked", model: FakePluginConstants.nativeModel)
        entry.fields = ["baseURL": "https://example.invalid"]
        try fixture.registry.upsert(entry, secrets: ["apiKey": "secret-1", "token": "secret-2"])
        let backing = fixture.backing()
        fixture.secrets.unreadable = ["token"]

        backing.clear(config: entry.id, fields: [baseURLField, apiKeyField])
        fixture.secrets.unreadable = []
        let stored = try #require(try fixture.registry.get(entry.id))
        #expect(stored.fields == ["baseURL": "https://example.invalid"])
        #expect(stored.model == FakePluginConstants.nativeModel)
        #expect(fixture.registry.secretValues(of: stored) == ["apiKey": "secret-1", "token": "secret-2"])
    }

    @Test("listModels asks the registry for the entry's models, nil for an unknown configuration")
    func listsModelsThroughTheRegistry() async throws {
        let fixture = try Fixture()
        defer { fixture.tearDown() }
        let entry = makeEntry(name: "Listed")
        try fixture.registry.upsert(entry, secrets: nil)
        let backing = fixture.backing()
        let list = try #require(try await backing.listModels(config: entry.id))
        #expect(Set(list.allIDs) == [FakePluginConstants.nativeModel, FakePluginConstants.promptedModel])
        #expect(try await backing.listModels(config: UUID()) == nil)
    }

    // MARK: - providers-backing-selection, providers-backing-changes (025)

    @Test("each app keeps its own selection under models_panel_selected_id (025)")
    func selectionIsPerApp() throws {
        let fixture = try Fixture()
        defer { fixture.tearDown() }
        let entryA = makeEntry(name: "A")
        let entryB = makeEntry(name: "B")
        try fixture.registry.upsert(entryA, secrets: nil)
        try fixture.registry.upsert(entryB, secrets: nil)
        let otherSuite = "test.model-registry-backing.other.\(UUID().uuidString)"
        let otherDefaults = try #require(UserDefaults(suiteName: otherSuite))
        defer { otherDefaults.removePersistentDomain(forName: otherSuite) }

        let first = fixture.backing()
        let second = fixture.backing(defaults: otherDefaults)
        var changes: [AIProviderConfigChange] = []
        let subscription = first.detailedChanges.sink { changes.append($0) }
        defer { subscription.cancel() }
        first.selectedConfigurationId = entryA.id.uuidString
        second.selectedConfigurationId = entryB.id.uuidString

        #expect(first.selectedConfigurationId == entryA.id.uuidString)
        #expect(second.selectedConfigurationId == entryB.id.uuidString)
        #expect(fixture.defaults.string(forKey: ModelRegistryAIProviderConfigBacking.selectionKey)
                == entryA.id.uuidString)
        #expect(changes == [.selection])
    }

    @Test("a model change, an added entry and another process's change map to values, configurations, unknown (025)")
    func changeMapping() throws {
        let fixture = try Fixture()
        defer { fixture.tearDown() }
        let entryA = makeEntry(name: "A", roles: ["smart"])
        let entryB = makeEntry(name: "B")
        try fixture.registry.upsert(entryA, secrets: nil)
        try fixture.registry.upsert(entryB, secrets: nil)
        let backing = fixture.backing()
        var changes: [AIProviderConfigChange] = []
        let subscription = backing.detailedChanges.sink { changes.append($0) }
        defer { subscription.cancel() }

        backing.setModel(FakePluginConstants.promptedModel, config: entryA.id)
        backing.registryDidChange()   // the write's own signal: already announced
        backing.configurations += [configuration("C")]
        backing.registryDidChange()
        // Another process moves a role between two entries in one write.
        try fixture.other.assignRole("smart", to: entryB.id)
        backing.registryDidChange()
        #expect(changes == [.values(entryA.id), .configurations, .unknown])
    }

    @Test("another process's write is diffed: one entry is values(id), a list change configurations, none unknown")
    func externalChangesAreDiffed() throws {
        let fixture = try Fixture()
        defer { fixture.tearDown() }
        var entry = makeEntry(name: "A")
        try fixture.registry.upsert(entry, secrets: nil)
        let backing = fixture.backing()
        var changes: [AIProviderConfigChange] = []
        let subscription = backing.detailedChanges.sink { changes.append($0) }
        defer { subscription.cancel() }

        entry.model = FakePluginConstants.nativeModel
        try fixture.other.upsert(entry, secrets: nil)
        backing.registryDidChange()
        try fixture.other.upsert(makeEntry(name: "Z"), secrets: nil)
        backing.registryDidChange()
        backing.registryDidChange()   // a signal that changed nothing the snapshot holds
        #expect(changes == [.values(entry.id), .configurations, .unknown])
        #expect(backing.model(config: entry.id) == FakePluginConstants.nativeModel)
        #expect(backing.configurations.map(\.name) == ["A", "Z"])
    }

    @Test("the snapshot diff names the list, one entry, several, or nothing")
    func snapshotDiff() {
        let entryA = makeEntry(name: "A")
        let entryB = makeEntry(name: "B")
        var changedA = entryA
        changedA.fields = ["baseURL": "x"]
        var changedB = entryB
        changedB.enabled = false
        var renamedA = entryA
        renamedA.configuration.name = "A2"
        let change = ModelRegistryAIProviderConfigBacking.change
        #expect(change([entryA, entryB], [entryA, entryB]) == nil)
        #expect(change([entryA, entryB], [changedA, entryB]) == .values(entryA.id))
        #expect(change([entryA, entryB], [changedA, changedB]) == .unknown)
        #expect(change([entryA, entryB], [entryA]) == .configurations)
        #expect(change([entryA, entryB], [renamedA, entryB]) == .configurations)
    }

    @Test("a write from another process reaches detailedChanges through registry.changes")
    func registryChangesStream() async throws {
        let fixture = try Fixture()
        defer { fixture.tearDown() }
        let backing = fixture.backing()
        var changes: [AIProviderConfigChange] = []
        let subscription = backing.detailedChanges.sink { changes.append($0) }
        defer { subscription.cancel() }
        // Let the observation start before the write.
        await Task.yield()
        try fixture.other.upsert(makeEntry(name: "Remote"), secrets: nil)
        for _ in 0..<200 where changes.isEmpty {
            try await Task.sleep(for: .milliseconds(10))
        }
        #expect(changes == [.configurations])
        #expect(backing.configurations.map(\.name) == ["Remote"])
    }

    // MARK: - providers-backing-install-order (026)

    @Test("a backing installed after the import lists the imported entries on first read (026)")
    func installAfterImport() throws {
        let fixture = try Fixture()
        defer { fixture.tearDown() }
        let older = configuration("Older")
        let outcome = ModelRegistryImport.run(
            [ModelRegistryImport.Source(configuration: older, secrets: ["apiKey": "old-key"])],
            into: fixture.registry, origin: Fixture.origin)
        #expect(outcome.imported == [older.id])
        let backing = fixture.backing()
        #expect(backing.configurations == [older])
        #expect(backing.hasStoredSecret(config: older.id, field: "apiKey"))
    }
}
