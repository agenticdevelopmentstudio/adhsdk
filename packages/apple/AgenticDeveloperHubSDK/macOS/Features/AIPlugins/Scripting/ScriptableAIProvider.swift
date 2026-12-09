import AppKit
import AIPluginKit
import AgenticDeveloperHubSDKCore
import AgenticDeveloperHubSDKAgents

/// An AI provider configuration (one row of Settings > AI Providers), as
/// Cocoa Scripting sees it.
///
/// Holds the configuration's id, never a copy of it: every value is read from
/// the installed backing when asked, so a script sees what the settings panel
/// does. `name` and `model` are set through `AIPluginsCoordinator`'s
/// collection, which checks them; a field's value is set on the field.
@MainActor
@objc(ScriptableAIProvider)
public final class ScriptableAIProvider: NSObject {

    public let configurationID: UUID
    private let pluginManager: AIPluginManager

    public init(configurationID: UUID, pluginManager: AIPluginManager) {
        self.configurationID = configurationID
        self.pluginManager = pluginManager
        super.init()
    }

    /// The configuration as stored now; nil once it has been deleted.
    var configuration: AIProviderConfiguration? {
        AIProviderConfigStore.backing.configurations.first { $0.id == configurationID }
    }

    /// The template it was made from; nil when its plugin is not installed.
    var template: AIPluginDescriptor.ProviderTemplate? {
        configuration.flatMap {
            pluginManager.template(pluginIdentifier: $0.pluginIdentifier, templateId: $0.templateId)
        }
    }

    /// Its fields, as the settings panel lists them (the template's, else the
    /// plugin's shared list).
    var fields: [AIPluginDescriptor.Field] {
        guard let configuration else { return [] }
        if let template {
            return pluginManager.fields(pluginIdentifier: configuration.pluginIdentifier, template: template)
        }
        return pluginManager.descriptor(for: configuration.pluginIdentifier)?.fields ?? []
    }

    @objc var uniqueID: String { configurationID.uuidString }

    @objc var name: String { configuration?.name ?? "" }

    /// The plugin that serves it, by identifier.
    @objc var providerPlugin: String { configuration?.pluginIdentifier ?? "" }

    /// The template it was made from, as `AI provider templates` lists it:
    /// `<plugin>/<template id>`.
    @objc var providerTemplate: String {
        configuration.map { AIPluginsCoordinator.templateReference($0.pluginIdentifier, $0.templateId) } ?? ""
    }

    /// The model its chats use; the template's default until one is chosen.
    @objc var providerModel: String {
        guard let configuration, let template else { return "" }
        return AIProviderConfigStore.selectedModel(config: configuration, template: template)
    }

    @objc var providerFields: [ScriptableProviderField] {
        fields.map { ScriptableProviderField(field: $0, provider: self) }
    }

    public override nonisolated var objectSpecifier: NSScriptObjectSpecifier? {
        applicationElementSpecifier(key: AIPluginsCoordinator.scriptingKey) { self.uniqueID }
    }
}

/// One setting of an AI provider (its endpoint, its API key, …). A secret one
/// (`secret` true, kept in the Keychain) is never read or written by a script:
/// both are refused, naming the field.
@MainActor
@objc(ScriptableProviderField)
public final class ScriptableProviderField: NSObject {

    let field: AIPluginDescriptor.Field
    private let provider: ScriptableAIProvider

    init(field: AIPluginDescriptor.Field, provider: ScriptableAIProvider) {
        self.field = field
        self.provider = provider
        super.init()
    }

    @objc var uniqueID: String { field.key }
    @objc var name: String { field.key }
    @objc var fieldLabel: String { field.label }
    @objc var fieldSecret: Bool { field.isSecret }

    @objc var fieldValue: String? {
        get {
            guard !field.isSecret else { return refuseSecret() }
            return AIProviderConfigStore.fieldValue(config: provider.configurationID, field: field)
        }
        set {
            guard !field.isSecret else {
                refuseSecret()
                return
            }
            guard provider.configuration != nil else {
                ScriptingError.noSuchElement(class: "AI provider", id: provider.uniqueID)
                    .report(to: NSScriptCommand.current())
                return
            }
            let value = newValue ?? ""
            guard value != AIProviderConfigStore.fieldValue(config: provider.configurationID, field: field) else {
                return
            }
            AIProviderConfigStore.setFieldValue(value, config: provider.configurationID, field: field)
        }
    }

    @discardableResult
    private func refuseSecret() -> String? {
        if let command = NSScriptCommand.current() {
            command.scriptErrorNumber = NSOperationNotSupportedForKeyScriptError
            command.scriptErrorString = "The value of “\(field.key)” (\(field.label)) is secret: "
                + "a script never reads or writes it."
        }
        return nil
    }

    public override nonisolated var objectSpecifier: NSScriptObjectSpecifier? {
        containedElementSpecifier(
            key: AIPluginsCoordinator.fieldsKey,
            container: { self.provider },
            uniqueID: { self.uniqueID })
    }
}
