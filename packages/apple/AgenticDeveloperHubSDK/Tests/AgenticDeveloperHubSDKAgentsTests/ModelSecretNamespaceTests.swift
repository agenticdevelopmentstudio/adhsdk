// Tests/AgenticDeveloperHubSDKAgentsTests/ModelSecretNamespaceTests.swift
//
// Registry secrets live in their own Keychain accounts (`model-registry.` +
// the provider account), apart from the app's own provider secrets, and the
// registry copies an entry stored before that from the provider accounts once,
// never touching them.
import Testing
import Foundation
import AIPluginKit
import AgenticDeveloperHubSDKDatabase
@testable import AgenticDeveloperHubSDKAgents

@Suite("Model secret namespace")
struct ModelSecretNamespaceTests {

    private static let origin = "com.example.app"

    private func providerAccount(_ id: UUID, _ field: String = "apiKey") -> String {
        AIProviderConfigKeys.fieldKey(config: id, field: field)
    }

    private func registryAccount(_ id: UUID, _ field: String = "apiKey") -> String {
        SharedGroupModelSecrets.account(entry: id, field: field)
    }

    private func store(_ keychain: FakeAIProviderSecretKeychain) -> SharedGroupModelSecrets {
        SharedGroupModelSecrets(keychain: keychain, changeNotificationName: nil)
    }

    /// A database holding `entries`, each listing `fields` as its secret fields
    /// and with no value in `keychain`: entries as an earlier build stored them.
    private func legacyDatabase(_ entries: [ModelEntry], fields: [String] = ["apiKey"]) throws -> BoundedDatabase {
        let database = try BoundedDatabase(path: ":memory:")
        let seeding = try makeRegistry(secrets: FakeModelSecrets(), database: database)
        for entry in entries {
            try seeding.upsert(entry, secrets: Dictionary(uniqueKeysWithValues: fields.map { ($0, "seed") }))
        }
        return database
    }

    @Test("the registry account is the provider account behind its own prefix")
    func accountShape() {
        let id = UUID()
        #expect(registryAccount(id) == "model-registry.aiplugin.config.\(id.uuidString).field.apiKey")
        #expect(registryAccount(id) != providerAccount(id))
    }

    @Test("removing an imported entry leaves the app's own provider secret")
    func removeKeepsProviderSecret() throws {
        let id = UUID()
        let keychain = FakeAIProviderSecretKeychain(items: [providerAccount(id): "sk-app"])
        let registry = try makeRegistry(secrets: store(keychain))
        try registry.upsert(makeEntry(id: id), secrets: ["apiKey": "sk-app"])
        #expect(keychain.item(registryAccount(id)) == "sk-app")

        try registry.remove(id)

        #expect(keychain.item(registryAccount(id)) == nil)
        #expect(keychain.item(providerAccount(id)) == "sk-app")
    }

    @Test("upserting an imported entry never overwrites the app's own provider secret")
    func upsertKeepsProviderSecret() throws {
        let id = UUID()
        let keychain = FakeAIProviderSecretKeychain(items: [providerAccount(id): "sk-app"])
        let registry = try makeRegistry(secrets: store(keychain))
        try registry.upsert(makeEntry(id: id), secrets: ["apiKey": "sk-app"])

        try registry.upsert(makeEntry(id: id), secrets: ["apiKey": "sk-edited"])
        #expect(keychain.item(registryAccount(id)) == "sk-edited")
        #expect(keychain.item(providerAccount(id)) == "sk-app")

        try registry.upsert(makeEntry(id: id), secrets: [:])
        #expect(keychain.item(registryAccount(id)) == nil)
        #expect(keychain.item(providerAccount(id)) == "sk-app")
    }

    @Test("an import copies the secrets into the registry's namespace")
    func importCopies() throws {
        let id = UUID()
        let keychain = FakeAIProviderSecretKeychain(items: [providerAccount(id): "sk-app"])
        let registry = try makeRegistry(secrets: store(keychain))
        let source = ModelRegistryImport.Source(
            configuration: AIProviderConfiguration(
                id: id, name: "Mine", pluginIdentifier: FakePluginConstants.identifier,
                templateId: FakePluginConstants.templateId),
            secrets: ["apiKey": "sk-app"])

        let outcome = ModelRegistryImport.run([source], into: registry, origin: Self.origin)

        #expect(outcome.imported == [id])
        #expect(keychain.item(registryAccount(id)) == "sk-app")
        #expect(keychain.item(providerAccount(id)) == "sk-app")
        let resolved = try #require(try registry.resolve(.config(id: id, model: nil)))
        #expect(resolved.secrets == ["apiKey": "sk-app"])
    }

    @Test("opening the registry copies an earlier entry's provider secrets once, leaving them")
    func migrationCopiesOnce() throws {
        let entry = makeEntry()
        let database = try legacyDatabase([entry], fields: ["apiKey", "orgId"])
        let keychain = FakeAIProviderSecretKeychain(items: [
            providerAccount(entry.id): "sk-app", providerAccount(entry.id, "orgId"): "org-app"
        ])

        let registry = try makeRegistry(secrets: store(keychain), database: database)

        #expect(keychain.item(registryAccount(entry.id)) == "sk-app")
        #expect(keychain.item(registryAccount(entry.id, "orgId")) == "org-app")
        #expect(keychain.item(providerAccount(entry.id)) == "sk-app")
        #expect(keychain.item(providerAccount(entry.id, "orgId")) == "org-app")

        // A second run, here or by another process opening the same store, finds nothing to copy.
        #expect(registry.migrateLegacySecrets() == ModelRegistry.LegacySecretMigration())
        let other = try makeRegistry(secrets: store(keychain), database: database)
        #expect(other.migrateLegacySecrets() == ModelRegistry.LegacySecretMigration())
        #expect(keychain.item(registryAccount(entry.id)) == "sk-app")
    }

    @Test("the migration never changes or removes a provider account")
    func migrationLeavesProviderAccounts() throws {
        let entry = makeEntry()
        let database = try legacyDatabase([entry])
        let keychain = FakeAIProviderSecretKeychain(items: [providerAccount(entry.id): "sk-app"])
        let registry = try makeRegistry(secrets: store(keychain), database: database)

        try registry.upsert(entry, secrets: ["apiKey": "sk-registry"])
        #expect(keychain.item(providerAccount(entry.id)) == "sk-app")
        try registry.remove(entry.id)
        #expect(keychain.item(providerAccount(entry.id)) == "sk-app")
        #expect(keychain.item(registryAccount(entry.id)) == nil)
    }

    @Test("an entry that already has a secret in the registry's namespace is skipped")
    func migrationSkipsMigrated() throws {
        let entry = makeEntry()
        let database = try legacyDatabase([entry], fields: ["apiKey", "orgId"])
        let keychain = FakeAIProviderSecretKeychain(items: [
            providerAccount(entry.id): "sk-app", providerAccount(entry.id, "orgId"): "org-app",
            registryAccount(entry.id): "sk-registry"
        ])

        let registry = try makeRegistry(secrets: store(keychain), database: database)

        #expect(keychain.item(registryAccount(entry.id)) == "sk-registry")
        #expect(keychain.item(registryAccount(entry.id, "orgId")) == nil)
        #expect(registry.migrateLegacySecrets() == ModelRegistry.LegacySecretMigration())
    }

    @Test("an entry with no provider secrets is left without secrets, and no error")
    func migrationWithoutProviderSecrets() throws {
        let bare = makeEntry(name: "Bare")
        let held = makeEntry(name: "Held")
        let database = try legacyDatabase([bare, held])
        let keychain = FakeAIProviderSecretKeychain(items: [providerAccount(held.id): "sk-held"])

        let registry = try makeRegistry(secrets: store(keychain), database: database)

        #expect(keychain.item(registryAccount(bare.id)) == nil)
        #expect(keychain.item(registryAccount(held.id)) == "sk-held")
        #expect(registry.migrateLegacySecrets() == ModelRegistry.LegacySecretMigration())
        let resolved = try #require(try registry.resolve(.config(id: bare.id, model: nil)))
        #expect(resolved.secrets.isEmpty)
    }
}
