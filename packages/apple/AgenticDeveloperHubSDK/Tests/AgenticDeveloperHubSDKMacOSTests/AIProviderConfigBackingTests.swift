import Foundation
import Combine
import Testing
@testable import AIPluginKit
@testable import AgenticDeveloperHubSDKCore
@testable import AgenticDeveloperHubSDKAgents
@testable import AgenticDeveloperHubSDKMacOS

/// A backing that keeps everything in memory and records each write, in order.
@MainActor
final class RecordingAIProviderConfigBacking: AIProviderConfigBacking {

    enum Write: Equatable {
        case configurations([AIProviderConfiguration])
        case selected(String)
        case field(UUID, String, String, secure: Bool)
        case model(UUID, String)
        case clear(UUID, [String])
    }

    private(set) var writes: [Write] = []
    private var storedConfigurations: [AIProviderConfiguration] = []
    private var storedSelection = ""
    private var fields: [String: String] = [:]
    private var models: [UUID: String] = [:]
    private let subject = PassthroughSubject<Void, Never>()
    /// `"<uuid>.<field key>"` of each secret `secretIsUnreadable` reports.
    var unreadableSecrets: Set<String> = []

    var configurations: [AIProviderConfiguration] {
        get { storedConfigurations }
        set {
            storedConfigurations = newValue
            writes.append(.configurations(newValue))
            subject.send()
        }
    }

    var selectedConfigurationId: String {
        get { storedSelection }
        set {
            storedSelection = newValue
            writes.append(.selected(newValue))
            subject.send()
        }
    }

    func fieldValue(config id: UUID, field key: String, secure: Bool) -> String {
        fields["\(id.uuidString).\(key)"] ?? ""
    }

    func secretIsUnreadable(config id: UUID, field key: String) -> Bool {
        unreadableSecrets.contains("\(id.uuidString).\(key)")
    }

    func setFieldValue(_ value: String, config id: UUID, field key: String, secure: Bool) {
        fields["\(id.uuidString).\(key)"] = value
        writes.append(.field(id, key, value, secure: secure))
        subject.send()
    }

    func model(config id: UUID) -> String {
        models[id] ?? ""
    }

    func setModel(_ model: String, config id: UUID) {
        models[id] = model
        writes.append(.model(id, model))
        subject.send()
    }

    func clear(config id: UUID, fields cleared: [AIPluginDescriptor.Field]) {
        for field in cleared { fields.removeValue(forKey: "\(id.uuidString).\(field.key)") }
        models.removeValue(forKey: id)
        writes.append(.clear(id, cleared.map(\.key)))
        subject.send()
    }

    var changes: AnyPublisher<Void, Never> { subject.eraseToAnyPublisher() }
}

@Suite("AIProviderConfigBacking", .exclusiveAccess(to: .userSettings))
@MainActor
struct AIProviderConfigBackingTests {

    private let baseURL = AIPluginDescriptor.Field(key: "baseURL", label: "Base URL", kind: .text)
    private let apiKey = AIPluginDescriptor.Field(key: "apiKey", label: "API Key", kind: .secret)

    private func manager() -> AIPluginManager {
        let pluginManager = AIPluginManager(searchPaths: [], appName: "Test")
        pluginManager.registerForTesting(AIPluginDescriptor(
            schemaVersion: 3, identifier: "com.x.openai-compatible", displayName: "OpenAI-compatible",
            version: "1.0",
            fields: [baseURL, apiKey],
            templates: [.init(id: "groq", displayName: "Groq",
                              defaultValues: ["baseURL": "https://api.groq.com/openai/v1"],
                              models: ["m1"], defaultModel: "m1")]
        ))
        return pluginManager
    }

    // MARK: - The default backing

    @Test("The store's backing is the UserSettings one unless an app installs another")
    func defaultIsUserSettings() {
        #expect(AIProviderConfigStore.backing is UserSettingsAIProviderConfigBacking)
    }

    @Test("The default backing keeps the list and the selection under today's keys")
    func defaultListKeys() {
        let backing = UserSettingsAIProviderConfigBacking()
        let config = AIProviderConfiguration(name: "Groq", pluginIdentifier: "p", templateId: "groq")
        defer {
            UserSettings.aiProviderConfigurations.value = []
            UserSettings.selectedAIProviderConfigurationId.value = ""
        }

        backing.configurations = [config]
        backing.selectedConfigurationId = config.id.uuidString

        #expect(UserSettings.aiProviderConfigurations.name == "aiplugin.configurations")
        #expect(UserSettings.selectedAIProviderConfigurationId.name == "aiplugin.selectedConfigurationId")
        #expect(UserSetting<[AIProviderConfiguration]>("aiplugin.configurations", default: []).value == [config])
        #expect(UserSetting<String>("aiplugin.selectedConfigurationId", default: "").value == config.id.uuidString)
        #expect(backing.configurations == [config])
        #expect(backing.selectedConfigurationId == config.id.uuidString)
    }

    @Test("The default backing keeps field values and the model under today's keys")
    func defaultValueKeys() {
        let backing = UserSettingsAIProviderConfigBacking()
        let id = UUID()
        let fieldKey = "aiplugin.config.\(id.uuidString).field.baseURL"
        let modelKey = "aiplugin.config.\(id.uuidString).model"
        defer { backing.clear(config: id, fields: [baseURL]) }

        backing.setFieldValue("https://example.test/v1", config: id, field: "baseURL", secure: false)
        backing.setModel("m2", config: id)

        #expect(AIProviderConfigStore.fieldKey(config: id, field: "baseURL") == fieldKey)
        #expect(AIProviderConfigStore.modelKey(config: id) == modelKey)
        #expect(UserSetting<String>(fieldKey, default: "").value == "https://example.test/v1")
        #expect(UserSetting<String>(modelKey, default: "").value == "m2")
        #expect(backing.fieldValue(config: id, field: "baseURL", secure: false) == "https://example.test/v1")
        #expect(backing.model(config: id) == "m2")
    }

    @Test("The default backing reads what the store's UserSetting accessors write")
    func defaultMatchesTheStoreSettings() {
        let backing = UserSettingsAIProviderConfigBacking()
        let id = UUID()
        let template = AIPluginDescriptor.ProviderTemplate(
            id: "groq", displayName: "Groq", defaultValues: [:], models: ["m1"], defaultModel: "m1")
        defer { backing.clear(config: id, fields: [baseURL]) }

        AIProviderConfigStore.defaultBackingFieldSetting(config: id, field: baseURL).value = "https://a.test"
        AIProviderConfigStore.defaultBackingModelSetting(config: id, template: template).value = "m3"

        #expect(backing.fieldValue(config: id, field: "baseURL", secure: false) == "https://a.test")
        #expect(backing.model(config: id) == "m3")
    }

    @Test("Clearing on the default backing empties the field values and the model")
    func defaultClear() {
        let backing = UserSettingsAIProviderConfigBacking()
        let id = UUID()
        backing.setFieldValue("https://example.test/v1", config: id, field: "baseURL", secure: false)
        backing.setModel("m2", config: id)

        backing.clear(config: id, fields: [baseURL])

        #expect(backing.fieldValue(config: id, field: "baseURL", secure: false) == "")
        #expect(backing.model(config: id) == "")
    }

    // MARK: - The store's changes

    @Test("The store's changes follow a backing installed after they were subscribed to")
    func changesFollowAReplacedBacking() {
        let original = AIProviderConfigStore.backing
        defer { AIProviderConfigStore.backing = original }
        var fired = 0
        let subscription = AIProviderConfigStore.changes.sink { fired += 1 }
        defer { subscription.cancel() }

        let replacement = RecordingAIProviderConfigBacking()
        AIProviderConfigStore.backing = replacement
        #expect(fired == 1, "replacing the backing is itself a change")

        replacement.setModel("m2", config: UUID())
        #expect(fired == 2, "a write to the new backing reaches an earlier subscriber")

        let stale = RecordingAIProviderConfigBacking()
        AIProviderConfigStore.backing = stale
        replacement.setModel("m3", config: UUID())
        #expect(fired == 3, "a write to a backing no longer installed is not heard")
    }

    @Test("The default backing says which configuration a value write touched")
    func defaultBackingNamesTheConfiguration() {
        let id = UUID()
        let change = UserSettingsAIProviderConfigBacking.change(forSettingNamed:)
        #expect(change(AIProviderConfigKeys.fieldKey(config: id, field: "baseURL")) == .values(id))
        #expect(change(AIProviderConfigKeys.modelKey(config: id)) == .values(id))
        #expect(change(SharedSettingKeys.aiProviderConfigurations) == .configurations)
        #expect(change(UserSettings.selectedAIProviderConfigurationId.name) == .selection)
        #expect(change(nil) == .unknown, "a wholesale reload may have changed anything")
        #expect(change(SharedSettingKeys.aiProviderConfigPrefix + "not-a-uuid.model") == .unknown)
        #expect(change("partner.provider") == nil, "another feature's setting is not this backing's")
    }

    @Test("A change touches the list, or one configuration's values, or anything")
    func changeScopes() {
        let mine = UUID()
        let other = UUID()
        #expect(AIProviderConfigChange.values(mine).mayChangeValues(of: mine))
        #expect(!AIProviderConfigChange.values(other).mayChangeValues(of: mine))
        #expect(!AIProviderConfigChange.values(mine).mayChangeList)
        #expect(!AIProviderConfigChange.selection.mayChangeList)
        #expect(!AIProviderConfigChange.selection.mayChangeValues(of: mine))
        #expect(AIProviderConfigChange.configurations.mayChangeList)
        #expect(AIProviderConfigChange.unknown.mayChangeList)
        #expect(AIProviderConfigChange.unknown.mayChangeValues(of: mine))
    }

    @Test("A backing without detail, and a replaced backing, report unknown changes")
    func detailedChangesWithoutDetail() {
        let original = AIProviderConfigStore.backing
        defer { AIProviderConfigStore.backing = original }
        var seen: [AIProviderConfigChange] = []
        let subscription = AIProviderConfigStore.detailedChanges.sink { seen.append($0) }
        defer { subscription.cancel() }

        let replacement = RecordingAIProviderConfigBacking()
        AIProviderConfigStore.backing = replacement
        replacement.setModel("m", config: UUID())

        #expect(seen == [.unknown, .unknown])
    }

    // MARK: - The list view model over the installed backing

    @Test("The installed backing sees every write from add, rename and remove")
    func listViewModelWritesThroughTheBacking() throws {
        let backing = RecordingAIProviderConfigBacking()
        let original = AIProviderConfigStore.backing
        AIProviderConfigStore.backing = backing
        defer { AIProviderConfigStore.backing = original }
        let viewModel = LLMProvidersListViewModel(pluginManager: manager())
        let groq = try #require(viewModel.availableTemplates.first)

        viewModel.add(groq)
        let config = try #require(viewModel.configurations.first)
        #expect(backing.writes == [
            .field(config.id, "baseURL", "https://api.groq.com/openai/v1", secure: false),
            .model(config.id, "m1"),
            .configurations([config])
        ])

        viewModel.rename(config.id, to: "Fast")
        var renamed = config
        renamed.name = "Fast"
        #expect(backing.writes.last == .configurations([renamed]))

        backing.selectedConfigurationId = config.id.uuidString
        let before = backing.writes.count
        viewModel.remove(config.id)
        #expect(Array(backing.writes.dropFirst(before)) == [
            .clear(config.id, ["baseURL", "apiKey"]),
            .configurations([]),
            .selected("")
        ])
        #expect(backing.configurations.isEmpty)
        #expect(backing.selectedConfigurationId == "")
    }

    @Test("The list view model reads the list from the installed backing")
    func listViewModelReadsTheBacking() {
        let backing = RecordingAIProviderConfigBacking()
        let config = AIProviderConfiguration(name: "Groq", pluginIdentifier: "p", templateId: "groq")
        backing.configurations = [config]

        let original = AIProviderConfigStore.backing
        AIProviderConfigStore.backing = backing
        defer { AIProviderConfigStore.backing = original }
        let viewModel = LLMProvidersListViewModel(pluginManager: manager())

        #expect(viewModel.configurations == [config])
    }

    @Test("Removing leaves a selection that points elsewhere alone")
    func removeKeepsAnotherSelection() throws {
        let backing = RecordingAIProviderConfigBacking()
        let original = AIProviderConfigStore.backing
        AIProviderConfigStore.backing = backing
        defer { AIProviderConfigStore.backing = original }
        let viewModel = LLMProvidersListViewModel(pluginManager: manager())
        let groq = try #require(viewModel.availableTemplates.first)
        viewModel.add(groq)
        viewModel.add(groq)
        let first = viewModel.configurations[0].id
        let second = viewModel.configurations[1].id
        backing.selectedConfigurationId = second.uuidString

        viewModel.remove(first)

        #expect(backing.selectedConfigurationId == second.uuidString)
        #expect(backing.configurations.map(\.id) == [second])
    }

    @Test("The model chooser's values come from the store the list wrote")
    func chooserValuesMatchTheList() throws {
        let backing = RecordingAIProviderConfigBacking()
        let pluginManager = manager()
        let original = AIProviderConfigStore.backing
        AIProviderConfigStore.backing = backing
        defer { AIProviderConfigStore.backing = original }
        let viewModel = LLMProvidersListViewModel(pluginManager: pluginManager)
        let groq = try #require(viewModel.availableTemplates.first)
        viewModel.add(groq)
        let config = try #require(viewModel.configurations.first)
        let template = try #require(pluginManager.template(
            pluginIdentifier: config.pluginIdentifier, templateId: config.templateId))
        AIProviderConfigStore.setFieldValue("https://edited.test/v1", config: config.id, field: baseURL)

        let values = AIProviderConfigStore.configValues(for: config, template: template, fields: [baseURL, apiKey])

        #expect(values["baseURL"] == "https://edited.test/v1")
        #expect(values["model"] == "m1")
        #expect(backing.fieldValue(config: config.id, field: "baseURL", secure: false) == "https://edited.test/v1")
    }

    // MARK: - Stored secrets and model listing: the defaults

    @Test("A backing that reads back what it stores holds no unreadable secret")
    func defaultHasNoStoredSecret() {
        let backing = RecordingAIProviderConfigBacking()
        let id = UUID()
        backing.setFieldValue("sk-1", config: id, field: "apiKey", secure: true)
        #expect(!backing.hasStoredSecret(config: id, field: "apiKey"))
        #expect(!UserSettingsAIProviderConfigBacking().hasStoredSecret(config: id, field: "apiKey"))
    }

    @Test("Clearing a secret by default stores an empty one, which deletes it")
    func defaultClearSecretWritesEmpty() {
        let backing = RecordingAIProviderConfigBacking()
        let id = UUID()
        backing.setFieldValue("sk-1", config: id, field: "apiKey", secure: true)

        backing.clearSecret(config: id, field: "apiKey")

        #expect(backing.writes.last == .field(id, "apiKey", "", secure: true))
        #expect(backing.fieldValue(config: id, field: "apiKey", secure: true) == "")
    }

    @Test("A backing lists no models by default, so the provider is asked directly")
    func defaultListsNoModels() async throws {
        let backing = RecordingAIProviderConfigBacking()
        #expect(try await backing.listModels(config: UUID()) == nil)
        #expect(try await UserSettingsAIProviderConfigBacking().listModels(config: UUID()) == nil)
    }

    @Test("The store asks the installed backing about a stored secret, for secret fields only")
    func storeHasStoredSecret() {
        let backing = KeyHoldingAIProviderConfigBacking()
        let id = UUID()
        backing.storedSecrets = ["\(id.uuidString).apiKey", "\(id.uuidString).baseURL"]
        let original = AIProviderConfigStore.backing
        AIProviderConfigStore.backing = backing
        defer { AIProviderConfigStore.backing = original }

        #expect(AIProviderConfigStore.hasStoredSecret(config: id, field: apiKey))
        #expect(!AIProviderConfigStore.hasStoredSecret(config: id, field: baseURL), "not a secret field")
        #expect(!AIProviderConfigStore.hasStoredSecret(config: UUID(), field: apiKey))
    }

    @Test("The store clears a secret through the installed backing")
    func storeClearSecret() {
        let backing = KeyHoldingAIProviderConfigBacking()
        let id = UUID()
        backing.storedSecrets = ["\(id.uuidString).apiKey"]
        let original = AIProviderConfigStore.backing
        AIProviderConfigStore.backing = backing
        defer { AIProviderConfigStore.backing = original }

        AIProviderConfigStore.clearSecret(config: id, field: apiKey)

        #expect(backing.cleared == ["\(id.uuidString).apiKey"])
        #expect(!AIProviderConfigStore.hasStoredSecret(config: id, field: apiKey))
    }

    // MARK: - The panel's secret rows

    @Test("A stored secret's row says it is stored and offers Clear")
    func secretFieldStateStored() {
        let backing = KeyHoldingAIProviderConfigBacking()
        let id = UUID()
        backing.storedSecrets = ["\(id.uuidString).apiKey"]
        let original = AIProviderConfigStore.backing
        AIProviderConfigStore.backing = backing
        defer { AIProviderConfigStore.backing = original }

        let state = SecretFieldState(config: id, field: apiKey)

        #expect(state == SecretFieldState(placeholder: "Stored — type to replace", showsClear: true))
    }

    @Test("A secret field without a stored secret shows its own placeholder and no Clear")
    func secretFieldStateNotStored() {
        let backing = KeyHoldingAIProviderConfigBacking()
        let original = AIProviderConfigStore.backing
        AIProviderConfigStore.backing = backing
        defer { AIProviderConfigStore.backing = original }
        let field = AIPluginDescriptor.Field(key: "apiKey", label: "API Key", kind: .secret, placeholder: "sk-…")

        #expect(SecretFieldState(config: UUID(), field: field)
                == SecretFieldState(placeholder: "sk-…", showsClear: false))
    }

    // MARK: - Model listing through the backing

    @Test("The backing's source answers the backing's list under the configuration's key")
    func backingSourceAnswersTheList() async {
        let backing = KeyHoldingAIProviderConfigBacking()
        let id = UUID()
        backing.models[id] = ProviderModelList(ids: ["m9"])
        let source = BackingModelSource(config: id, backing: backing)

        let answer = await source.load()

        #expect(source.cacheKey == "backing|\(id.uuidString)")
        #expect(answer?.cacheKey == "backing|\(id.uuidString)")
        #expect(answer?.list == ProviderModelList(ids: ["m9"]))
        #expect(backing.listed == [id])
    }

    @Test("The backing's source answers nil when the backing does not list or fails")
    func backingSourceAnswersNil() async {
        let backing = KeyHoldingAIProviderConfigBacking()
        let id = UUID()
        #expect(await BackingModelSource(config: id, backing: backing).fetch() == nil, "the backing lists none")

        backing.listFailure = true
        backing.models[id] = ProviderModelList(ids: ["m9"])
        #expect(await BackingModelSource(config: id, backing: backing).fetch() == nil, "the listing failed")
    }

    @Test("A configuration's model source asks the backing first, then the provider")
    func storeModelSourceAsksTheBackingFirst() async throws {
        let backing = KeyHoldingAIProviderConfigBacking()
        let original = AIProviderConfigStore.backing
        AIProviderConfigStore.backing = backing
        defer { AIProviderConfigStore.backing = original }
        let config = AIProviderConfiguration(name: "Groq", pluginIdentifier: "com.x.openai-compatible",
                                             templateId: "groq")
        let template = AIPluginDescriptor.ProviderTemplate(
            id: "groq", displayName: "Groq", defaultValues: ["baseURL": "https://api.groq.com/openai/v1"],
            models: ["m1"], defaultModel: "m1")
        backing.models[config.id] = ProviderModelList(ids: ["m9"])

        let source = try #require(AIProviderConfigStore.modelSource(
            config: config, template: template, baseURL: nil, apiKey: ""))

        #expect(source.cacheKeys.first == "backing|\(config.id.uuidString)")
        #expect(source.cacheKeys.dropFirst().first?.hasPrefix("openai|https://api.groq.com/openai/v1") == true)
        let answer = await source.load()
        #expect(answer?.cacheKey == "backing|\(config.id.uuidString)")
        #expect(answer?.list == ProviderModelList(ids: ["m9"]))
    }

    @Test("A provider with no live list has no model source, whatever the backing")
    func storeModelSourceForAStaticProvider() {
        let config = AIProviderConfiguration(name: "Local", pluginIdentifier: "com.x.static", templateId: "t")
        let template = AIPluginDescriptor.ProviderTemplate(
            id: "t", displayName: "T", defaultValues: [:], models: ["m1"], defaultModel: "m1")
        #expect(AIProviderConfigStore.modelSource(config: config, template: template, baseURL: nil, apiKey: nil)
                == nil)
    }

    @Test("The model chooser's context lists through the installed backing")
    func chooserContextListsThroughTheBacking() async throws {
        let backing = KeyHoldingAIProviderConfigBacking()
        let pluginManager = manager()
        let original = AIProviderConfigStore.backing
        AIProviderConfigStore.backing = backing
        defer { AIProviderConfigStore.backing = original }
        let config = AIProviderConfiguration(name: "Groq", pluginIdentifier: "com.x.openai-compatible",
                                             templateId: "groq")
        let template = try #require(pluginManager.template(
            pluginIdentifier: config.pluginIdentifier, templateId: config.templateId))
        backing.models[config.id] = ProviderModelList(ids: ["m9"])

        let context = ProviderChooserContexts.context(
            config: config, template: template, pluginManager: pluginManager, currentModel: "")

        #expect(context.apiKey == "", "the app cannot read the key the backing holds")
        let source = try #require(context.modelSource)
        #expect(await source.load()?.list == ProviderModelList(ids: ["m9"]))
        #expect(context.modelManager().source?.cacheKeys == source.cacheKeys)
    }
}

/// A backing that holds secrets it never reads back, as a daemon-backed one
/// does, and lists models with them.
@MainActor
final class KeyHoldingAIProviderConfigBacking: AIProviderConfigBacking {

    struct ListFailure: Error {}

    /// `"<uuid>.<field key>"` of each secret held.
    var storedSecrets: Set<String> = []
    /// `"<uuid>.<field key>"` of each secret cleared, in order.
    private(set) var cleared: [String] = []
    /// What `listModels` answers per configuration; nil: it lists none.
    var models: [UUID: ProviderModelList] = [:]
    /// Each configuration `listModels` was asked for, in order.
    private(set) var listed: [UUID] = []
    /// `listModels` throws instead of answering.
    var listFailure = false

    var configurations: [AIProviderConfiguration] = []
    var selectedConfigurationId = ""
    private let subject = PassthroughSubject<Void, Never>()

    func fieldValue(config id: UUID, field key: String, secure: Bool) -> String { "" }

    func hasStoredSecret(config id: UUID, field key: String) -> Bool {
        storedSecrets.contains("\(id.uuidString).\(key)")
    }

    func clearSecret(config id: UUID, field key: String) {
        storedSecrets.remove("\(id.uuidString).\(key)")
        cleared.append("\(id.uuidString).\(key)")
        subject.send()
    }

    func listModels(config id: UUID) async throws -> ProviderModelList? {
        listed.append(id)
        if listFailure { throw ListFailure() }
        return models[id]
    }

    func setFieldValue(_ value: String, config id: UUID, field key: String, secure: Bool) {
        if secure, !value.isEmpty { storedSecrets.insert("\(id.uuidString).\(key)") }
        subject.send()
    }

    func model(config id: UUID) -> String { "" }
    func setModel(_ model: String, config id: UUID) {}
    func clear(config id: UUID, fields: [AIPluginDescriptor.Field]) {}

    var changes: AnyPublisher<Void, Never> { subject.eraseToAnyPublisher() }
}
