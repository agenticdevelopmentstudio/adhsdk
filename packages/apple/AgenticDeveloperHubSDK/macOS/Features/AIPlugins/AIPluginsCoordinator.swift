import AppKit
import AIPluginKit
import OSLog
import AgenticDeveloperHubSDKCore
import AgenticDeveloperHubSDKAgents

/// Owns the AI plugins: the `AIPluginManager` that discovers the installed
/// `.aiplugin` bundles, the one-time migrations and default provider seeded at
/// launch, and the AI Providers settings panel. Contributes the `AI provider`
/// scripting class (each configuration, its fields, make and delete) and the
/// `AI provider templates` application property.
@MainActor
public final class AIPluginsCoordinator: AppFeature {

    public let pluginManager: AIPluginManager

    /// - Parameter providerStorage: where the AI provider configurations are
    ///   kept. The default, ``AIProviderStorage/forLaunch(environment:)``,
    ///   is the app's own settings and Keychain, or under `APP_TEST_HOME` a
    ///   file in the scratch home's support folder.
    public init(
        appName: String,
        additionalSearchPaths: [URL] = [],
        providerStorage: AIProviderStorage = .forLaunch()
    ) {
        self.pluginManager = .init(appName: appName, additionalSearchPaths: additionalSearchPaths)
        self.pluginManager.discoverPlugins()
        switch providerStorage {
        case .appSettings:
            AIProviderMigration.runIfNeeded(pluginManager: self.pluginManager)
            AIProviderMigration.renameRetiredPluginIdentifiers()
            // Seed a default provider when nothing migrated, so every coordinator-based
            // host opens the AI Connections panel populated (not empty). Idempotent.
            AIProviderDefaults.seedIfNeeded(pluginManager: self.pluginManager)
        case .file(let url):
            // Installed before anything reads a configuration. No migration:
            // the retired per-plugin settings it reads are the app's real
            // defaults, not the scratch home's. The seeding flag is the file's.
            let backing = FileAIProviderConfigBacking(fileURL: url)
            AIProviderConfigStore.backing = backing
            AIProviderMigration.renameRetiredPluginIdentifiers()
            AIProviderDefaults.seedIfNeeded(
                pluginManager: self.pluginManager,
                isSeeded: backing.defaultConfigSeeded,
                markSeeded: { backing.defaultConfigSeeded = true })
        }
        super.init()
        self.scriptingKeys.insert(Self.templatesKey)
    }

    public func settingsPanel() -> AIPanelViewController {
        AIPanelViewController(pluginManager: pluginManager)
    }

    // MARK: - Scripting

    /// The `application` element key for AI providers.
    public nonisolated static let scriptingKey = "aiProviders"
    /// An AI provider's element key for its fields.
    public nonisolated static let fieldsKey = "providerFields"
    /// The `application` property listing the templates a provider is made from.
    public nonisolated static let templatesKey = "scriptingAIProviderTemplates"

    /// How a script names a template: `<plugin identifier>/<template id>`.
    public nonisolated static func templateReference(_ pluginIdentifier: String, _ templateId: String) -> String {
        "\(pluginIdentifier)/\(templateId)"
    }

    public override func value(forScriptingKey key: String) -> Any? {
        switch key {
        case Self.templatesKey:
            return pluginManager.availableTemplates.map {
                Self.templateReference($0.pluginIdentifier, $0.template.id)
            }
        default:
            return nil
        }
    }

    /// The provider `id` names, while it is configured.
    public func scriptableProvider(uniqueID id: String) -> ScriptableAIProvider? {
        guard let uuid = UUID(uuidString: id),
              AIProviderConfigStore.backing.configurations.contains(where: { $0.id == uuid }) else { return nil }
        return ScriptableAIProvider(configurationID: uuid, pluginManager: pluginManager)
    }

    /// The template a script names: `<plugin>/<template id>` as `AI provider
    /// templates` lists it, a template id, or a display name (ignoring case).
    /// Refused, listing the templates, when nothing or more than one answers.
    func availableTemplate(named reference: String, className: String) throws
        -> AIPluginManager.AvailableProviderTemplate {
        let trimmed = reference.trimmingCharacters(in: .whitespacesAndNewlines)
        let available = pluginManager.availableTemplates
        let matches: [AIPluginManager.AvailableProviderTemplate]
        let byReference = available.filter { Self.templateReference($0.pluginIdentifier, $0.template.id) == trimmed }
        if !byReference.isEmpty {
            matches = byReference
        } else {
            let byID = available.filter { $0.template.id == trimmed }
            matches = byID.isEmpty
                ? available.filter { $0.template.displayName.caseInsensitiveCompare(trimmed) == .orderedSame }
                : byID
        }
        let listed = available.map { "“\(Self.templateReference($0.pluginIdentifier, $0.template.id))”" }
            .joined(separator: ", ")
        guard matches.count == 1, let match = matches.first else {
            let problem = matches.isEmpty
                ? "there is no template “\(trimmed)”"
                : "more than one template is “\(trimmed)”"
            throw ScriptingError.failed(
                class: className, operation: "made", reason: "\(problem). The templates are \(listed).")
        }
        return match
    }

    public override func registerScripting(with router: ScriptingRouter) {
        let className = "AI provider"
        func provider(_ element: AnyObject) throws -> (ScriptableAIProvider, AIProviderConfiguration) {
            guard let provider = element as? ScriptableAIProvider, let config = provider.configuration else {
                throw ScriptingError.noSuchElement(
                    class: className, id: (element as? ScriptableAIProvider)?.uniqueID ?? "")
            }
            return (provider, config)
        }
        router.register(ScriptableElementCollection(
            key: Self.scriptingKey, className: className,
            elements: { [weak self] in
                guard let self else { return [] }
                return AIProviderConfigStore.backing.configurations.map {
                    ScriptableAIProvider(configurationID: $0.id, pluginManager: self.pluginManager)
                }
            },
            lookup: { [weak self] in self?.scriptableProvider(uniqueID: $0) },
            make: { [weak self] properties in
                guard let self else { throw ScriptingError.unsupported(class: className, operation: "make") }
                guard let reference = properties["providerTemplate"] as? String else {
                    throw ScriptingError.failed(
                        class: className, operation: "made",
                        reason: "give its template, one of the application's AI provider templates.")
                }
                let available = try self.availableTemplate(named: reference, className: className)
                // The model is checked against the new provider's own list
                // (its endpoint decides it); a refused one takes the provider
                // back out, so nothing is left behind.
                let config = AIProviderConfigEditing.add(
                    available, named: properties["name"] as? String, pluginManager: self.pluginManager)
                if let model = properties["providerModel"] as? String {
                    do {
                        let resolved = try AIProviderScripting.resolveModel(
                            model, config: config, template: available.template,
                            pluginManager: self.pluginManager, className: className)
                        AIProviderConfigStore.setModel(resolved, config: config.id)
                    } catch {
                        AIProviderConfigEditing.remove(config.id, pluginManager: self.pluginManager)
                        throw error
                    }
                }
                return ScriptableAIProvider(configurationID: config.id, pluginManager: self.pluginManager)
            },
            delete: { [weak self] element in
                guard let self else { throw ScriptingError.unsupported(class: className, operation: "delete") }
                let (_, config) = try provider(element)
                AIProviderConfigEditing.remove(config.id, pluginManager: self.pluginManager)
            },
            properties: ["uniqueID", "providerPlugin"].map { ScriptableProperty.readOnly($0) } + [
                .readWrite("name", as: String.self, apply: { element, value in
                    let (_, config) = try provider(element)
                    let name = (value as? String ?? "").trimmingCharacters(in: .whitespaces)
                    guard !name.isEmpty else {
                        throw ScriptingError.failed(
                            class: className, operation: "renamed", reason: "a name cannot be empty.")
                    }
                    AIProviderConfigEditing.rename(config.id, to: name)
                }),
                // Given to make; a provider's template never changes after.
                .readWrite("providerTemplate", as: String.self, apply: { element, value in
                    let (provider, _) = try provider(element)
                    guard (value as? String) != provider.providerTemplate else { return }
                    throw ScriptingError.unsupported(class: className, operation: "changing its template")
                }),
                .readWrite("providerModel", as: String.self, apply: { [weak self] element, value in
                    guard let self else { return }
                    let (provider, config) = try provider(element)
                    let template = try AIProviderScripting.template(
                        of: config, pluginManager: self.pluginManager, className: className)
                    let resolved = try AIProviderScripting.resolveModel(
                        value as? String ?? "", config: config, template: template,
                        pluginManager: self.pluginManager, className: className)
                    guard resolved != provider.providerModel else { return }
                    AIProviderConfigStore.setModel(resolved, config: config.id)
                })
            ]))
    }
}

extension AIPluginsCoordinator: Loggable {
    public static nonisolated let logger = makeLogger()
}
