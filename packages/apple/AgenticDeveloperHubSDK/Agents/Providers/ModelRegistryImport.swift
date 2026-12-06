import Foundation
import AIPluginKit
import AgenticDeveloperHubSDKCore

/// The one-time copy of an app's own provider configurations
/// (`aiplugin.configurations`) into the shared `ModelRegistry`, so a daemon or
/// another app sees the models this app was already set up with.
///
/// `run` is the core: it takes the configurations already read, so it can be
/// tested against an in-memory registry and a fake secret store. `sources`
/// reads them from this app's settings (secrets through the app's own
/// Keychain provider), and `runIfNeeded` does both once, behind a flag.
public enum ModelRegistryImport {

    /// Set in the app's standard defaults once an import has run cleanly.
    public static let flagKey = "models_registry_imported_v1"

    /// One configuration as the app stores it.
    public struct Source: Sendable, Equatable {
        public var configuration: AIProviderConfiguration
        /// Non-secret field values that are set (blank ones are left out).
        public var fields: [String: String]
        /// Secret field values that are set. Never logged or returned.
        public var secrets: [String: String]
        /// The model chosen for it, nil for the template's default.
        public var model: String?

        public init(
            configuration: AIProviderConfiguration,
            fields: [String: String] = [:],
            secrets: [String: String] = [:],
            model: String? = nil
        ) {
            self.configuration = configuration
            self.fields = fields
            self.secrets = secrets
            self.model = model
        }
    }

    /// What an import did, by configuration id. No secret values.
    public struct Outcome: Sendable, Equatable {
        public var imported: [UUID] = []
        /// Already in the registry: the same id, or the same plugin, template,
        /// model, non-secret field values and secret values.
        public var skipped: [UUID] = []
        /// The configuration's template no longer resolves (its plugin is
        /// not installed), so its fields and secrets cannot be read.
        public var unresolved: [UUID] = []
        /// The upsert threw, or a secret could not be read; the message says why.
        public var failed: [UUID: String] = [:]

        public init() {}
    }

    /// Upserts each source as a `ModelEntry` with `origin`, unless the
    /// registry already holds one with its id, or one of the same plugin,
    /// template and model whose non-secret fields and secret values are equal
    /// (two configurations that differ only by API key are both imported).
    /// Its secrets go into the registry's secret
    /// store. A failure on one source does not stop the rest.
    public static func run(_ sources: [Source], into registry: ModelRegistry, origin: String) -> Outcome {
        var outcome = Outcome()
        // Each known entry with its secrets: read lazily from the registry for
        // the entries already stored, kept as given for the ones imported now.
        var existing: [(entry: ModelEntry, secrets: [String: String]?)]
        do {
            existing = try registry.list().map { ($0, nil) }
        } catch {
            for source in sources { outcome.failed[source.configuration.id] = error.localizedDescription }
            return outcome
        }
        for source in sources {
            let config = source.configuration
            var duplicate = false
            for index in existing.indices {
                let entry = existing[index].entry
                if entry.id == config.id { duplicate = true; break }
                guard isTwin(entry, of: source) else { continue }
                let secrets = existing[index].secrets ?? registry.secretValues(of: entry)
                existing[index].secrets = secrets
                if secrets == source.secrets { duplicate = true; break }
            }
            if duplicate {
                outcome.skipped.append(config.id)
                continue
            }
            let entry = ModelEntry(configuration: config, fields: source.fields, model: source.model, origin: origin)
            do {
                try registry.upsert(entry, secrets: source.secrets)
                existing.append((entry, source.secrets))
                outcome.imported.append(config.id)
            } catch {
                outcome.failed[config.id] = error.localizedDescription
            }
        }
        return outcome
    }

    /// Whether `entry` is configured as `source` is in everything but its id,
    /// name and secrets: the same plugin, template, model and non-secret fields.
    static func isTwin(_ entry: ModelEntry, of source: Source) -> Bool {
        entry.configuration.pluginIdentifier == source.configuration.pluginIdentifier
            && entry.configuration.templateId == source.configuration.templateId
            && entry.model == source.model
            && entry.fields == source.fields
    }

    /// The app's configurations with their stored values, read through
    /// `AIProviderConfigStore.backing`: each field with `fieldValue` and the
    /// model with `selectedModel`. `unresolved` holds the ids whose template
    /// does not resolve; `unreadable` the ids with a secret the backing cannot
    /// read right now, which are left out rather than imported without it.
    @MainActor
    public static func sources(
        configurations: [AIProviderConfiguration],
        pluginManager: AIPluginManager
    ) -> (sources: [Source], unresolved: [UUID], unreadable: [UUID]) {
        let backing = AIProviderConfigStore.backing
        var sources: [Source] = []
        var unresolved: [UUID] = []
        var unreadable: [UUID] = []
        for config in configurations {
            guard let template = pluginManager.template(
                pluginIdentifier: config.pluginIdentifier, templateId: config.templateId
            ) else {
                unresolved.append(config.id)
                continue
            }
            let fields = pluginManager.fields(pluginIdentifier: config.pluginIdentifier, template: template)
            if fields.contains(where: { $0.isSecret && backing.secretIsUnreadable(config: config.id, field: $0.key) }) {
                unreadable.append(config.id)
                continue
            }
            var source = Source(configuration: config)
            for field in fields {
                let value = AIProviderConfigStore.fieldValue(config: config.id, field: field)
                guard !value.isEmpty else { continue }
                if field.isSecret {
                    source.secrets[field.key] = value
                } else {
                    source.fields[field.key] = value
                }
            }
            let model = AIProviderConfigStore.selectedModel(config: config, template: template)
            source.model = model.isEmpty ? nil : model
            sources.append(source)
        }
        return (sources, unresolved, unreadable)
    }

    /// Imports this app's configurations once. Nil when the flag is already
    /// set. The flag is set only when no upsert failed, so a Keychain or
    /// database failure is retried at the next launch; an entry imported the
    /// first time is skipped then, never doubled.
    @MainActor
    @discardableResult
    public static func runIfNeeded(
        registry: ModelRegistry,
        pluginManager: AIPluginManager,
        origin: String,
        defaults: UserDefaults = .standard
    ) -> Outcome? {
        guard !defaults.bool(forKey: flagKey) else { return nil }
        let (sources, unresolved, unreadable) = sources(
            configurations: AIProviderConfigStore.backing.configurations, pluginManager: pluginManager)
        var outcome = run(sources, into: registry, origin: origin)
        outcome.unresolved = unresolved
        for id in unreadable {
            outcome.failed[id] = "a secret could not be read from the keychain"
        }
        if outcome.failed.isEmpty {
            defaults.set(true, forKey: flagKey)
        }
        return outcome
    }
}
