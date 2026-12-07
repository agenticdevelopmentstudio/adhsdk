import Foundation
import AIPluginKit

/// One model configuration in the shared registry: a provider configuration
/// (which plugin, which template), its non-secret field values, a default
/// model and the roles it can fill. Secrets never live here, only the names of
/// the secret fields the registry holds for it.
public struct ModelEntry: Codable, Sendable, Equatable, Identifiable {
    /// id, name, pluginIdentifier and templateId. The id also names the
    /// entry's secrets in the registry's own Keychain accounts
    /// (`SharedGroupModelSecrets.account(entry:field:)`), never the app's
    /// provider accounts, even when an import keeps a configuration's id.
    public var configuration: AIProviderConfiguration
    /// Non-secret field values (`baseURL`, `authMode`, …).
    public var fields: [String: String]
    /// The default model id; nil uses the template's default.
    public var model: String?
    /// The most tokens the model may spend on extended thinking in one turn;
    /// nil when extended thinking is off. `ModelRegistry.upsert` and `create`
    /// refuse a value outside `ModelEntry.thinkingBudgetRange`.
    public var thinkingBudgetTokens: Int?
    /// Free-form roles this entry can fill: fast, smart, local, cheap…
    public var roles: [String]
    public var enabled: Bool
    /// Bundle id of the app that imported it, or nil when it was added directly.
    public var origin: String?
    /// The names of the secret fields the registry holds for this entry. Set by
    /// `ModelRegistry.upsert` from the secrets it is given, so a resolver knows
    /// which ones to read without loading the plugin. Never the values.
    public var secretFields: [String]
    public var createdAt: Date
    public var updatedAt: Date

    public var id: UUID { configuration.id }

    public init(
        configuration: AIProviderConfiguration,
        fields: [String: String] = [:],
        model: String? = nil,
        thinkingBudgetTokens: Int? = nil,
        roles: [String] = [],
        enabled: Bool = true,
        origin: String? = nil,
        secretFields: [String] = [],
        createdAt: Date = Date(),
        updatedAt: Date = Date()
    ) {
        self.configuration = configuration
        self.fields = fields
        self.model = model
        self.thinkingBudgetTokens = thinkingBudgetTokens
        self.roles = roles
        self.enabled = enabled
        self.origin = origin
        self.secretFields = secretFields
        self.createdAt = createdAt
        self.updatedAt = updatedAt
    }

    private enum CodingKeys: String, CodingKey {
        case configuration, fields, model, thinkingBudgetTokens, roles, enabled, origin, secretFields
        case createdAt, updatedAt
    }

    /// Only `configuration` is required, so a client can POST a minimal entry;
    /// everything else takes the same default as the memberwise init.
    public init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        configuration = try container.decode(AIProviderConfiguration.self, forKey: .configuration)
        fields = try container.decodeIfPresent([String: String].self, forKey: .fields) ?? [:]
        model = try container.decodeIfPresent(String.self, forKey: .model)
        thinkingBudgetTokens = try container.decodeIfPresent(Int.self, forKey: .thinkingBudgetTokens)
        roles = try container.decodeIfPresent([String].self, forKey: .roles) ?? []
        enabled = try container.decodeIfPresent(Bool.self, forKey: .enabled) ?? true
        origin = try container.decodeIfPresent(String.self, forKey: .origin)
        secretFields = try container.decodeIfPresent([String].self, forKey: .secretFields) ?? []
        let now = Date()
        createdAt = try container.decodeIfPresent(Date.self, forKey: .createdAt) ?? now
        updatedAt = try container.decodeIfPresent(Date.self, forKey: .updatedAt) ?? now
    }

    /// The thinking budgets an entry may hold, in tokens; 8000 is the value a
    /// panel offers when thinking is switched on.
    public static let thinkingBudgetRange = 1024...64000

    /// The model a request uses when the caller names none: the entry's own,
    /// else nil for the template's default.
    public var effectiveModel: String? {
        guard let model, !model.isEmpty else { return nil }
        return model
    }
}
