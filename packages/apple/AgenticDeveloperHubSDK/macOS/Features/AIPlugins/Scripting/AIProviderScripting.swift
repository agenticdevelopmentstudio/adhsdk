import Foundation
import AIPluginKit
import AgenticDeveloperHubSDKCore
import AgenticDeveloperHubSDKAgents

/// What a script names an AI provider and its models by, resolved one way for
/// the `AI provider` class and the `chat window`'s `provider` and `model`: a
/// name nothing answers to is refused naming what would have, never guessed.
@MainActor
public enum AIProviderScripting {

    /// The configuration called `name`: exact first, then ignoring case.
    /// Refused, listing the providers there are, when none is.
    public static func configuration(named name: String, className: String) throws -> AIProviderConfiguration {
        let configurations = AIProviderConfigStore.backing.configurations
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        if let exact = configurations.first(where: { $0.name == trimmed }) { return exact }
        if let folded = configurations.first(where: { $0.name.caseInsensitiveCompare(trimmed) == .orderedSame }) {
            return folded
        }
        let known = configurations.map { "“\($0.name)”" }.joined(separator: ", ")
        throw ScriptingError.failed(
            class: className, operation: "changed",
            reason: "there is no AI provider “\(trimmed)”"
                + (known.isEmpty ? "; none is configured." : ". The providers are \(known)."))
    }

    /// The template `config` was made from, or a refusal saying its plugin is
    /// gone.
    public static func template(
        of config: AIProviderConfiguration,
        pluginManager: AIPluginManager,
        className: String
    ) throws -> AIPluginDescriptor.ProviderTemplate {
        guard let template = pluginManager.template(
            pluginIdentifier: config.pluginIdentifier, templateId: config.templateId) else {
            throw ScriptingError.failed(
                class: className, operation: "changed",
                reason: "the plugin “\(config.pluginIdentifier)” that serves “\(config.name)” is not installed.")
        }
        return template
    }

    /// The model manager the chat window's Model row uses for `config`: its
    /// list comes from the connection's own stored endpoint and key.
    public static func modelManager(
        config: AIProviderConfiguration,
        template: AIPluginDescriptor.ProviderTemplate,
        pluginManager: AIPluginManager
    ) -> any ProviderModelManager {
        let fields = pluginManager.fields(pluginIdentifier: config.pluginIdentifier, template: template)
        let values = AIProviderConfigStore.configValues(for: config, template: template, fields: fields)
        return ProviderModels.manager(
            pluginIdentifier: config.pluginIdentifier, template: template,
            source: AIProviderConfigStore.modelSource(
                config: config, template: template, baseURL: values["baseURL"], apiKey: values["apiKey"]))
    }

    /// The model `value` names among `config`'s models, as it is to be
    /// stored: an id or an alias the list resolves is kept as typed (so an
    /// alias such as `sonnet` stays an alias and setting the stored value
    /// again changes nothing), and a display name, or an id in another case,
    /// becomes its id. A provider with no list (one that takes any model id)
    /// accepts it as typed. Refused, listing the models, when the list has
    /// nothing by that name.
    public static func resolveModel(
        _ value: String,
        config: AIProviderConfiguration,
        template: AIPluginDescriptor.ProviderTemplate,
        pluginManager: AIPluginManager,
        className: String
    ) throws -> String {
        let trimmed = value.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else {
            throw ScriptingError.failed(class: className, operation: "changed", reason: "a model needs a name.")
        }
        let manager = modelManager(config: config, template: template, pluginManager: pluginManager)
        let models = manager.list.models
        guard !models.isEmpty else { return trimmed }
        if models.contains(where: { $0.id == trimmed }) { return trimmed }
        let resolved = manager.resolve(trimmed)
        if models.contains(where: { $0.id == resolved }) { return trimmed }
        if let byName = models.first(where: {
            $0.id.caseInsensitiveCompare(trimmed) == .orderedSame
                || ($0.displayName?.caseInsensitiveCompare(trimmed) == .orderedSame)
        }) {
            return byName.id
        }
        let known = models.map { "“\($0.id)”" }.joined(separator: ", ")
        throw ScriptingError.failed(
            class: className, operation: "changed",
            reason: "“\(config.name)” has no model “\(trimmed)”. Its models are \(known).")
    }
}
