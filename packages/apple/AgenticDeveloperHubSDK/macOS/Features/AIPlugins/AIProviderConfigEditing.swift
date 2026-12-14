import Foundation
import AIPluginKit
import AgenticDeveloperHubSDKCore
import AgenticDeveloperHubSDKAgents

/// Adding, removing and renaming an AI provider configuration against the
/// installed backing (`AIProviderConfigStore.backing`): the one place the AI
/// Providers settings list and a script's `make`, `delete` and `set name of AI
/// provider` do it, so the two can never disagree about what a new provider is
/// seeded with or what a removed one leaves behind.
@MainActor
public enum AIProviderConfigEditing {

    /// Adds a configuration of `available`'s template under a name no other
    /// configuration has (`name`, else the template's display name, with " 2",
    /// " 3", … appended as needed), seeds its fields and model from the
    /// template, and appends it to the list.
    @discardableResult
    public static func add(
        _ available: AIPluginManager.AvailableProviderTemplate,
        named name: String? = nil,
        pluginManager: AIPluginManager
    ) -> AIProviderConfiguration {
        let template = available.template
        let base = name?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        let config = AIProviderConfiguration(
            name: uniqueName(base.isEmpty ? template.displayName : base),
            pluginIdentifier: available.pluginIdentifier,
            templateId: template.id
        )
        let fields = pluginManager.fields(pluginIdentifier: available.pluginIdentifier, template: template)
        AIProviderConfigStore.seed(config: config, template: template, fields: fields)
        AIProviderConfigStore.backing.configurations.append(config)
        return config
    }

    /// Removes the configuration with `id` and clears its stored fields,
    /// secrets and model, even when its template no longer resolves (plugin
    /// uninstalled or template renamed): the descriptor's shared field list is
    /// used then, so a Keychain API key is still removed. Clears the selected
    /// configuration when it was this one. False when there is no such
    /// configuration.
    @discardableResult
    public static func remove(_ id: UUID, pluginManager: AIPluginManager) -> Bool {
        let backing = AIProviderConfigStore.backing
        var configurations = backing.configurations
        guard let index = configurations.firstIndex(where: { $0.id == id }) else { return false }
        let config = configurations[index]
        let fields: [AIPluginDescriptor.Field]
        if let template = pluginManager.template(
            pluginIdentifier: config.pluginIdentifier, templateId: config.templateId
        ) {
            fields = pluginManager.fields(pluginIdentifier: config.pluginIdentifier, template: template)
        } else {
            fields = pluginManager.descriptor(for: config.pluginIdentifier)?.fields ?? []
        }
        AIProviderConfigStore.clearStoredValues(config: config, fields: fields)
        configurations.remove(at: index)
        backing.configurations = configurations
        if backing.selectedConfigurationId == id.uuidString {
            backing.selectedConfigurationId = ""
        }
        return true
    }

    /// Renames the configuration with `id` to `newName`, trimmed and made
    /// unique among the others. Nothing changes for an empty name or the name
    /// it already has. Answers the configuration as stored afterwards, or nil
    /// when there is no such configuration.
    @discardableResult
    public static func rename(_ id: UUID, to newName: String) -> AIProviderConfiguration? {
        let backing = AIProviderConfigStore.backing
        var configurations = backing.configurations
        guard let index = configurations.firstIndex(where: { $0.id == id }) else { return nil }
        let trimmed = newName.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, trimmed != configurations[index].name else { return configurations[index] }
        configurations[index].name = uniqueName(trimmed, excluding: id)
        backing.configurations = configurations
        return configurations[index]
    }

    /// A name no configuration other than `id` has, appending " 2", " 3", ….
    public static func uniqueName(_ base: String, excluding id: UUID? = nil) -> String {
        AIProviderConfiguration.uniqueName(
            base, avoiding: Set(AIProviderConfigStore.backing.configurations.filter { $0.id != id }.map(\.name))
        )
    }
}
