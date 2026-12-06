import Foundation
import Combine
import AIPluginKit
import AgenticDeveloperHubSDKCore

/// Where the AI provider configurations and their values are kept: the ordered
/// list, the selected configuration, each configuration's field values (secret
/// or not) and its model.
///
/// `AIProviderConfigStore` and the AI Connections panel read and write through
/// `AIProviderConfigStore.backing`. The default is
/// `UserSettingsAIProviderConfigBacking`, the app's own settings and Keychain.
/// An app whose configurations live somewhere else (a daemon's settings
/// database) installs its own backing once, at launch, before any panel opens.
///
/// The calls are synchronous: a backing over a slower store keeps a copy in
/// memory, answers from it, and writes through.
@MainActor
public protocol AIProviderConfigBacking: AnyObject, Sendable {

    /// Every configuration, in the order the AI Connections list shows them.
    var configurations: [AIProviderConfiguration] { get set }

    /// The uuid string of the configuration used for AI summaries and as the
    /// chat's default. Empty means none is chosen.
    var selectedConfigurationId: String { get set }

    /// One field's stored value for a configuration; empty when nothing is stored.
    /// `secure` says the field is a secret (an API key).
    func fieldValue(config id: UUID, field key: String, secure: Bool) -> String

    /// Whether a secret this backing holds for a configuration cannot be read
    /// right now, so `fieldValue` answers "" for a value that is not empty.
    /// The daemon push sends nothing while any secret is unreadable: an empty
    /// secret deletes the daemon's copy, and that empty value is not the user's.
    /// A backing that always reads back what it stores answers false, the
    /// default.
    func secretIsUnreadable(config id: UUID, field key: String) -> Bool

    /// Whether a secret field holds a value this backing keeps but never reads
    /// back: a key another process holds for the app. The AI Connections panel
    /// then shows the field as stored, with a Clear action, rather than empty.
    /// A backing that reads back what it stores answers false, the default.
    func hasStoredSecret(config id: UUID, field key: String) -> Bool

    /// Removes the secret stored for a configuration's field. The default
    /// stores "" through `setFieldValue`, which deletes the secret in a backing
    /// that reads back what it stores.
    func clearSecret(config id: UUID, field key: String)

    /// The configuration's models, listed by the backing with the secrets it
    /// holds, for a backing whose secrets the app cannot read. Nil, the
    /// default, means the backing does not list them: the provider is asked
    /// directly with the values read through `fieldValue`, as before. Throws
    /// when the backing lists models but could not this time.
    func listModels(config id: UUID) async throws -> ProviderModelList?

    /// Stores one field's value for a configuration.
    func setFieldValue(_ value: String, config id: UUID, field key: String, secure: Bool)

    /// The configuration's stored model id; empty when none is stored.
    func model(config id: UUID) -> String

    /// Stores the configuration's model id.
    func setModel(_ model: String, config id: UUID)

    /// Clears a removed configuration's stored field values, secrets and model.
    func clear(config id: UUID, fields: [AIPluginDescriptor.Field])

    /// Fires after anything this backing stores has changed, from this app or
    /// from elsewhere. It carries no detail: a listener re-reads what it shows.
    var changes: AnyPublisher<Void, Never> { get }

    /// The same events as `changes`, each saying what it touched, so a
    /// listener that shows one configuration can skip writes to the others.
    /// The default says `.unknown` for every one.
    var detailedChanges: AnyPublisher<AIProviderConfigChange, Never> { get }
}

extension AIProviderConfigBacking {

    public func secretIsUnreadable(config id: UUID, field key: String) -> Bool { false }

    public func hasStoredSecret(config id: UUID, field key: String) -> Bool { false }

    public func clearSecret(config id: UUID, field key: String) {
        setFieldValue("", config: id, field: key, secure: true)
    }

    public func listModels(config id: UUID) async throws -> ProviderModelList? { nil }

    public var detailedChanges: AnyPublisher<AIProviderConfigChange, Never> {
        changes.map { _ in AIProviderConfigChange.unknown }.eraseToAnyPublisher()
    }
}

/// What one of a backing's changes touched.
public enum AIProviderConfigChange: Equatable, Sendable {
    /// The list of configurations: one added, removed, renamed or moved.
    case configurations
    /// The selected configuration id.
    case selection
    /// One configuration's field values or model.
    case values(UUID)
    /// Anything may have changed: the backing cannot say what.
    case unknown

    /// Whether the list of configurations may have changed.
    public var mayChangeList: Bool {
        self == .configurations || self == .unknown
    }

    /// Whether the field values or model of configuration `id` may have changed.
    public func mayChangeValues(of id: UUID) -> Bool {
        self == .values(id) || self == .unknown
    }
}

/// The default backing: today's `UserSetting` keys, unchanged. The list is
/// `aiplugin.configurations`, the selection `aiplugin.selectedConfigurationId`,
/// and each value `aiplugin.config.<uuid>.field.<key>` or
/// `aiplugin.config.<uuid>.model` (`AIProviderConfigKeys`), with secrets in the
/// Keychain through `isSecure`.
@MainActor
public final class UserSettingsAIProviderConfigBacking: AIProviderConfigBacking {

    public init() {}

    public var configurations: [AIProviderConfiguration] {
        get { UserSettings.aiProviderConfigurations.value }
        set { UserSettings.aiProviderConfigurations.value = newValue }
    }

    public var selectedConfigurationId: String {
        get { UserSettings.selectedAIProviderConfigurationId.value }
        set { UserSettings.selectedAIProviderConfigurationId.value = newValue }
    }

    public func fieldValue(config id: UUID, field key: String, secure: Bool) -> String {
        fieldSetting(config: id, field: key, secure: secure).currentValue
    }

    /// A cleared secret is stored as "" and reads back as "", and a secret
    /// never set has no Keychain item at all; only an item that exists yet
    /// reads back nil is unreadable (a locked Keychain, or access denied).
    public func secretIsUnreadable(config id: UUID, field key: String) -> Bool {
        let keychainKey = AIProviderConfigKeys.fieldKey(config: id, field: key)
        return KeychainHelper.exists(forKey: keychainKey) && KeychainHelper.get(forKey: keychainKey) == nil
    }

    public func setFieldValue(_ value: String, config id: UUID, field key: String, secure: Bool) {
        fieldSetting(config: id, field: key, secure: secure).value = value
    }

    public func model(config id: UUID) -> String {
        modelSetting(config: id).currentValue
    }

    public func setModel(_ model: String, config id: UUID) {
        modelSetting(config: id).value = model
    }

    /// Sets each value to empty rather than removing it, as the store always
    /// has; a secret set to "" is deleted from the Keychain.
    public func clear(config id: UUID, fields: [AIPluginDescriptor.Field]) {
        for field in fields {
            fieldSetting(config: id, field: field.key, secure: field.isSecret).value = ""
        }
        modelSetting(config: id).value = ""
    }

    public var changes: AnyPublisher<Void, Never> {
        detailedChanges.map { _ in () }.eraseToAnyPublisher()
    }

    public var detailedChanges: AnyPublisher<AIProviderConfigChange, Never> {
        UserSettings.sharedChanges
            .compactMap { Self.change(forSettingNamed: $0) }
            .eraseToAnyPublisher()
    }

    /// What a change to the setting `name` touched, or nil when the setting is
    /// not one of this backing's. A nil name (settings reloaded wholesale) and
    /// a per-configuration key whose id does not parse are `.unknown`.
    static func change(forSettingNamed name: String?) -> AIProviderConfigChange? {
        guard let name else { return .unknown }
        if name == SharedSettingKeys.aiProviderConfigurations { return .configurations }
        if name == UserSettings.selectedAIProviderConfigurationId.name { return .selection }
        guard name.hasPrefix(SharedSettingKeys.aiProviderConfigPrefix) else { return nil }
        let rest = name.dropFirst(SharedSettingKeys.aiProviderConfigPrefix.count)
        guard let id = rest.split(separator: ".", maxSplits: 1).first.flatMap({ UUID(uuidString: String($0)) })
        else { return .unknown }
        return .values(id)
    }

    private func fieldSetting(config id: UUID, field key: String, secure: Bool) -> UserSetting<String> {
        UserSetting(AIProviderConfigKeys.fieldKey(config: id, field: key), default: "", isSecure: secure)
    }

    private func modelSetting(config id: UUID) -> UserSetting<String> {
        UserSetting(AIProviderConfigKeys.modelKey(config: id), default: "")
    }
}

/// A configuration's models as its backing lists them
/// (`AIProviderConfigBacking.listModels`), cached under the configuration's
/// own key. A backing that does not list, or that could not this time,
/// answers nil, so a `FallbackModelSource` goes on to the provider itself.
public struct BackingModelSource: ProviderModelSource {
    public let config: UUID
    public let backing: any AIProviderConfigBacking

    public init(config: UUID, backing: any AIProviderConfigBacking) {
        self.config = config
        self.backing = backing
    }

    /// `backing|<uuid>`: the backing holds the credential, so the
    /// configuration stands for the account.
    public var cacheKey: String { "backing|\(config.uuidString)" }

    public func fetch() async -> ProviderModelList? {
        do {
            return try await backing.listModels(config: config)
        } catch {
            return nil
        }
    }
}
