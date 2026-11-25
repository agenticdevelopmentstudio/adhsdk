import Foundation
import Combine
import AIPluginKit
import AgenticDeveloperHubSDKCore

/// Maps an `AIProviderConfiguration` onto persisted settings, keyed by the
/// configuration's UUID. Mirrors the retired `PluginConfigStore` key convention
/// (`aiplugin.<x>.field.<key>` / `aiplugin.<x>.model`) but with `<x>` = the
/// configuration id instead of the plugin id, so several configurations of one
/// plugin coexist. Secrets route to the Keychain via `isSecure`.
///
/// The values themselves are kept by `backing`. The default is the app's own
/// settings under the keys above; an app that keeps its configurations
/// elsewhere sets `backing` once at launch.
@MainActor
public enum AIProviderConfigStore {

    /// Where the configurations and their values are kept. Set once at launch,
    /// before any AI settings or chat view is built; the default is
    /// `UserSettingsAIProviderConfigBacking`.
    public static var backing: any AIProviderConfigBacking = UserSettingsAIProviderConfigBacking() {
        didSet { backingRelay.follow(backing) }
    }

    /// The changes of whichever backing is ``backing`` now, and one more each
    /// time ``backing`` itself is replaced, since every value may then differ.
    ///
    /// An observer subscribes here rather than to `backing.changes`. Bound to
    /// the backing that happened to be installed when it was made, it would
    /// stay on that one after an app replaced it, and read from one store
    /// while listening to another.
    public static var changes: AnyPublisher<Void, Never> {
        backingRelay.subject.map { _ in () }.eraseToAnyPublisher()
    }

    /// ``changes``, each saying what it touched (the installed backing's
    /// `detailedChanges`). Replacing ``backing`` is `.unknown`. An observer
    /// that shows one configuration, or only the list, filters on this so a
    /// write to another configuration costs it nothing.
    public static var detailedChanges: AnyPublisher<AIProviderConfigChange, Never> {
        backingRelay.subject.eraseToAnyPublisher()
    }

    private static let backingRelay = BackingRelay(following: backing)

    public static func fieldKey(config id: UUID, field key: String) -> String {
        AIProviderConfigKeys.fieldKey(config: id, field: key)
    }

    public static func modelKey(config id: UUID) -> String {
        AIProviderConfigKeys.modelKey(config: id)
    }

    /// The `UserSetting` under the default backing's key for one field. It is
    /// the app's own settings, not `backing`, so under any other backing a
    /// value written here is never read and one read here is not the
    /// configuration's. Deprecated for that reason.
    @available(*, deprecated, message: "Not the installed backing: use fieldValue/setFieldValue, observe changes")
    public static func fieldSetting(config id: UUID, field: AIPluginDescriptor.Field) -> UserSetting<String> {
        defaultBackingFieldSetting(config: id, field: field)
    }

    /// The `UserSetting` under the default backing's key for the model. It is
    /// the app's own settings, not `backing`, so under any other backing a
    /// model written here is never read. Deprecated for that reason.
    @available(*, deprecated, message: "Not the installed backing: use selectedModel/setModel, observe changes")
    public static func modelSetting(
        config id: UUID,
        template: AIPluginDescriptor.ProviderTemplate
    ) -> UserSetting<String> {
        defaultBackingModelSetting(config: id, template: template)
    }

    /// `fieldSetting(config:field:)` for this module's tests, which seed the
    /// default backing's store directly.
    static func defaultBackingFieldSetting(
        config id: UUID,
        field: AIPluginDescriptor.Field
    ) -> UserSetting<String> {
        UserSetting(fieldKey(config: id, field: field.key), default: "", isSecure: field.isSecret)
    }

    /// `modelSetting(config:template:)` for this module's tests, which seed
    /// the default backing's store directly.
    static func defaultBackingModelSetting(
        config id: UUID,
        template: AIPluginDescriptor.ProviderTemplate
    ) -> UserSetting<String> {
        UserSetting(modelKey(config: id), default: template.resolvedDefaultModel)
    }

    public static func selectedModel(
        config: AIProviderConfiguration,
        template: AIPluginDescriptor.ProviderTemplate
    ) -> String {
        let value = backing.model(config: config.id)
        return value.isEmpty ? template.resolvedDefaultModel : value
    }

    /// Stores `model` as the configuration's model.
    public static func setModel(_ model: String, config id: UUID) {
        backing.setModel(model, config: id)
    }

    /// One field's stored value for a configuration; empty when nothing is stored.
    public static func fieldValue(config id: UUID, field: AIPluginDescriptor.Field) -> String {
        backing.fieldValue(config: id, field: field.key, secure: field.isSecret)
    }

    /// Stores one field's value for a configuration.
    public static func setFieldValue(_ value: String, config id: UUID, field: AIPluginDescriptor.Field) {
        backing.setFieldValue(value, config: id, field: field.key, secure: field.isSecret)
    }

    /// Whether the backing holds a secret for the field that it never reads
    /// back (`AIProviderConfigBacking.hasStoredSecret`).
    public static func hasStoredSecret(config id: UUID, field: AIPluginDescriptor.Field) -> Bool {
        field.isSecret && backing.hasStoredSecret(config: id, field: field.key)
    }

    /// Removes the secret stored for the field (`AIProviderConfigBacking.clearSecret`).
    public static func clearSecret(config id: UUID, field: AIPluginDescriptor.Field) {
        backing.clearSecret(config: id, field: field.key)
    }

    /// Where the model list for a configuration comes from: the backing's own
    /// listing first (`AIProviderConfigBacking.listModels`), then the provider
    /// asked directly with `baseURL` and `apiKey`. Nil for a provider with no
    /// live list, whose template's list is its list.
    public static func modelSource(
        config: AIProviderConfiguration,
        template: AIPluginDescriptor.ProviderTemplate,
        baseURL: String?, apiKey: String?
    ) -> (any ProviderModelSource)? {
        guard let direct = ProviderModels.source(
            pluginIdentifier: config.pluginIdentifier, template: template, baseURL: baseURL, apiKey: apiKey)
        else { return nil }
        return FallbackModelSource([BackingModelSource(config: config.id, backing: backing), direct])
    }

    /// The `AIPluginConfig` bag for one configuration: the template's default
    /// values (baseURL, authMode, …) overlaid with any edited field values, plus
    /// the resolved `model`.
    ///
    /// Empty non-secret edits don't clobber a template default. Secret fields, by
    /// contrast, are included **even when empty** — secrets never have a default to
    /// clobber, and their presence-with-empty-value lets a plugin distinguish "this
    /// template requires a key and it's blank" (fail fast) from "this is a keyless
    /// template with no secret field at all".
    public static func configValues(
        for config: AIProviderConfiguration,
        template: AIPluginDescriptor.ProviderTemplate,
        fields: [AIPluginDescriptor.Field]
    ) -> [String: String] {
        var values = template.defaultValues
        for field in fields {
            let stored = fieldValue(config: config.id, field: field)
            if field.isSecret || !stored.isEmpty { values[field.key] = stored }
        }
        values["model"] = selectedModel(config: config, template: template)
        return values
    }

    /// Prefill a freshly-created configuration from its template: non-secret
    /// defaults (e.g. baseURL) and the default model; secrets stay empty.
    public static func seed(
        config: AIProviderConfiguration,
        template: AIPluginDescriptor.ProviderTemplate,
        fields: [AIPluginDescriptor.Field]
    ) {
        for field in fields {
            if let defaultValue = template.defaultValues[field.key] {
                backing.setFieldValue(defaultValue, config: config.id, field: field.key, secure: field.isSecret)
            }
        }
        backing.setModel(template.resolvedDefaultModel, config: config.id)
    }

    /// Clear a removed configuration's stored field values, secrets, and model by
    /// resetting them to empty (secrets set to "" are effectively deleted).
    ///
    /// Takes no template: the model key is configuration-scoped, so removal works
    /// even when the configuration's template no longer resolves (plugin uninstalled
    /// or template renamed) — the caller passes whatever field list it can still
    /// find so the Keychain secret is cleared regardless.
    public static func clearStoredValues(
        config: AIProviderConfiguration,
        fields: [AIPluginDescriptor.Field]
    ) {
        backing.clear(config: config.id, fields: fields)
    }
}

/// Forwards the current ``AIProviderConfigStore/backing``'s changes, and
/// announces each replacement of it, for ``AIProviderConfigStore/changes``.
@MainActor
private final class BackingRelay {
    let subject = PassthroughSubject<AIProviderConfigChange, Never>()
    private var cancellable: AnyCancellable?

    init(following backing: any AIProviderConfigBacking) {
        cancellable = Self.forward(backing, to: subject)
    }

    func follow(_ backing: any AIProviderConfigBacking) {
        cancellable = Self.forward(backing, to: subject)
        subject.send(.unknown)
    }

    private static func forward(_ backing: any AIProviderConfigBacking,
                                to subject: PassthroughSubject<AIProviderConfigChange, Never>) -> AnyCancellable {
        backing.detailedChanges.sink { subject.send($0) }
    }
}
