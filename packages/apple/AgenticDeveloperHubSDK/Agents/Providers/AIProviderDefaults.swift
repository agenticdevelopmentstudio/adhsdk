import Foundation
import AIPluginKit
import AgenticDeveloperHubSDKCore

/// First-run seeding of a default configuration so the AI Connections list is not
/// empty out of the box.
///
/// Seeds a local Claude (CLI) provider — which needs no API key, since it
/// authenticates through the Claude Code CLI's own token — matching the daemon's
/// zero-config "Default (Claude CLI)" summariser path. The selection is left
/// empty: that behaves identically at the daemon and avoids pushing a plugin id
/// the daemon might not resolve. The user can select or delete the row freely.
public enum AIProviderDefaults {

    /// The template seeded on first run: the local Claude Code CLI provider.
    static let defaultTemplateId = "claude-local"

    /// Seeds the default configuration once, when the list is empty. No-op after
    /// the first run, and never clobbers user- or migration-created rows.
    @MainActor
    public static func seedIfNeeded(pluginManager: AIPluginManager) {
        seedIfNeeded(
            pluginManager: pluginManager,
            isSeeded: UserSettings.aiDefaultConfigSeeded.value,
            markSeeded: { UserSettings.aiDefaultConfigSeeded.value = true })
    }

    /// ``seedIfNeeded(pluginManager:)`` with the once-only flag kept by the
    /// caller: a backing that keeps everything itself
    /// (`FileAIProviderConfigBacking`, a scratch home's) keeps the flag too,
    /// so seeding writes nothing to the app's own defaults.
    @MainActor
    public static func seedIfNeeded(
        pluginManager: AIPluginManager,
        isSeeded: Bool,
        markSeeded: () -> Void
    ) {
        guard !isSeeded else { return }
        defer { markSeeded() }

        guard AIProviderConfigStore.backing.configurations.isEmpty else { return }

        guard let available = pluginManager.availableTemplates.first(where: {
            $0.template.id == defaultTemplateId
        }) else { return }

        let template = available.template
        let config = AIProviderConfiguration(
            name: template.displayName,
            pluginIdentifier: available.pluginIdentifier,
            templateId: template.id
        )
        let fields = pluginManager.fields(pluginIdentifier: available.pluginIdentifier, template: template)
        AIProviderConfigStore.seed(config: config, template: template, fields: fields)
        AIProviderConfigStore.backing.configurations = [config]
    }
}
