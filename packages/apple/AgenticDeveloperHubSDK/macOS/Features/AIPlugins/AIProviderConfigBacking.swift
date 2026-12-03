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
}

extension AIProviderConfigBacking {

    public func secretIsUnreadable(config id: UUID, field key: String) -> Bool { false }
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
        UserSettings.sharedChanges
            .filter { name in
                guard let name else { return true }
                return name == SharedSettingKeys.aiProviderConfigurations
                    || name == UserSettings.selectedAIProviderConfigurationId.name
                    || name.hasPrefix(SharedSettingKeys.aiProviderConfigPrefix)
            }
            .map { _ in () }
            .eraseToAnyPublisher()
    }

    private func fieldSetting(config id: UUID, field key: String, secure: Bool) -> UserSetting<String> {
        UserSetting(AIProviderConfigKeys.fieldKey(config: id, field: key), default: "", isSecure: secure)
    }

    private func modelSetting(config id: UUID) -> UserSetting<String> {
        UserSetting(AIProviderConfigKeys.modelKey(config: id), default: "")
    }
}
