import Foundation
import AgenticDeveloperHubSDKAgents

/// What turns the AI Connections panel into the model registry's panel
/// (`providers-registry-options`): the registry it reads roles, status and
/// consumers from, a host's notes on roles, and the empty state's body.
///
/// Read once, when the panel is made. Without options the panel is the plain
/// connections list it always was. The configurations themselves still come
/// through the configuration store's backing, which a host using these options
/// has set to `ModelRegistryAIProviderConfigBacking`.
public struct ModelRegistryPanelOptions {
    public var registry: ModelRegistry
    /// A role id to an extra line shown under the role's summary on the Roles
    /// page, e.g. `["smart": "Rooster's notifications agent uses this one."]`.
    public var roleNotes: [String: String]
    /// The empty state's body, under "No models yet".
    public var emptyMessage: String

    public init(registry: ModelRegistry, roleNotes: [String: String] = [:], emptyMessage: String) {
        self.registry = registry
        self.roleNotes = roleNotes
        self.emptyMessage = emptyMessage
    }
}

/// The part of `ModelRegistry` the panel uses: a seam so the panel's logic can
/// be tested against a registry whose probes and tests the test controls.
protocol ModelRegistryPanelSource: AnyObject, Sendable {
    func list() throws -> [ModelEntry]
    func get(_ id: UUID) throws -> ModelEntry?
    func upsert(_ entry: ModelEntry, secrets: [String: String]?) throws
    func assignRole(_ role: String, to entryId: UUID?) throws
    func status(for id: UUID) throws -> ModelStatus?
    func consumers(of id: UUID) throws -> [String]
    func reachability(_ id: UUID) async -> ModelReachability
    func test(_ id: UUID) async -> ModelTestResult
    var changes: AsyncStream<Void> { get }
}

extension ModelRegistry: ModelRegistryPanelSource {}

/// One row of the Roles page.
struct ModelRoleRow: Equatable {
    struct Choice: Equatable {
        let id: UUID
        let name: String
    }

    let id: String
    let name: String
    /// The summary (or "Not assigned. Nothing uses it yet.") and the host's
    /// note on its own line.
    let explanation: String
    /// Every enabled entry, in list order; "None" is the popup's own item.
    let choices: [Choice]
    /// The first enabled holder in list order, nil for "None".
    let selected: UUID?
}

/// Every text the registry panel shows, as pure functions of registry values.
enum ModelRegistryPanelText {

    static let sidebarTitle = "Models"
    static let rolesTitle = "Roles"
    static let rolesHeading = "Agents ask for a role, not a model. Changing a role here changes it for every "
        + "app on this Mac."
    static let noneAssigned = "none assigned"
    static let notAssigned = "Not assigned. Nothing uses it yet."
    static let noRoles = "None"
    static let notTested = "Not tested"
    static let testing = "Testing…"
    static let shared = "Shared with every Agentic Developer app on this Mac"
    static let emptyTitle = "No models yet"
    static let addModel = "Add Model…"
    /// What turning Extended thinking on writes.
    static let defaultThinkingBudget = 8000

    /// `roles` in catalog order, then any other role in the order met, once each.
    static func ordered(_ roles: [String]) -> [String] {
        let held = Set(roles)
        let catalog = ModelRole.catalog.map(\.id).filter { held.contains($0) }
        var seen = Set(catalog)
        var others: [String] = []
        for role in roles where !seen.contains(role) {
            seen.insert(role)
            others.append(role)
        }
        return catalog + others
    }

    /// The Roles row's subtitle: the display names of every role an entry
    /// holds, joined by " · ", or "none assigned".
    static func rolesSubtitle(_ entries: [ModelEntry]) -> String {
        let roles = ordered(entries.flatMap(\.roles))
        guard !roles.isEmpty else { return noneAssigned }
        return roles.map(ModelRole.displayName(for:)).joined(separator: " · ")
    }

    /// The editor's read-only Roles row: the entry's roles, ", "-joined, or "None".
    static func editorRoles(_ roles: [String]) -> String {
        let ordered = ordered(roles)
        guard !ordered.isEmpty else { return noRoles }
        return ordered.map(ModelRole.displayName(for:)).joined(separator: ", ")
    }

    /// The caption over the editor's Name row.
    static func caption(consumers: [String]) -> String {
        consumers.isEmpty ? shared : "\(shared) · used by: \(consumers.joined(separator: ", "))"
    }

    /// The Connection group's Status line for a stored status, or "Not tested".
    static func statusLine(_ status: ModelStatus?) -> String {
        guard let status else { return notTested }
        return statusLine(
            isOK: status.isOK, latencyMs: status.latencyMs, message: status.message,
            tools: status.tools, thinking: status.thinking)
    }

    /// The Status line for a result `test(_:)` just returned.
    static func statusLine(_ result: ModelTestResult) -> String {
        statusLine(
            isOK: result.isOK, latencyMs: result.latencyMs, message: result.message,
            tools: result.tools, thinking: result.thinking)
    }

    static func statusLine(isOK: Bool, latencyMs: Int, message: String, tools: Bool?, thinking: Bool?) -> String {
        guard isOK else { return "✗ \(message)" }
        var line = "✓ reachable · \(latencyMs) ms"
        if let tools { line += tools ? " · tools ✓" : " · tools ✗" }
        if let thinking { line += thinking ? " · thinking ✓" : " · thinking ✗" }
        return line
    }

    /// A model row's subtitle: the dot, then the template's subtitle or the
    /// probe's reason. A disabled entry shows no dot.
    static func rowSubtitle(base: String?, probe: ModelRegistryPanelModel.Probe?, enabled: Bool) -> String? {
        guard enabled else { return base }
        switch probe {
        case .reachable:
            return ["●", base].compactMap { $0 }.joined(separator: " ")
        case .unreachable(let reason):
            return "○ \(reason)"
        case .probing, nil:
            return ["○", base].compactMap { $0 }.joined(separator: " ")
        }
    }

    /// The Roles page's rows: each catalog role, then every other held role.
    static func roleRows(_ entries: [ModelEntry], notes: [String: String]) -> [ModelRoleRow] {
        let enabled = entries.filter(\.enabled)
        let choices = enabled.map { ModelRoleRow.Choice(id: $0.id, name: $0.configuration.name) }
        let held = Set(entries.flatMap(\.roles))
        let others = ordered(entries.flatMap(\.roles)).filter { role in
            !ModelRole.catalog.contains { $0.id == role }
        }
        let roles = ModelRole.catalog.map { ($0.id, $0.displayName, $0.summary) }
            + others.map { ($0, ModelRole.displayName(for: $0), "") }
        return roles.map { id, name, summary in
            let note = notes[id]
            // A role no entry holds says so, unless the host's note says
            // something does use it: "Nothing uses it" would then be false.
            let lead = !held.contains(id) && note == nil ? notAssigned : summary
            let explanation = [lead, note ?? ""].filter { !$0.isEmpty }.joined(separator: "\n")
            return ModelRoleRow(
                id: id, name: name, explanation: explanation, choices: choices,
                selected: enabled.first { $0.roles.contains(id) }?.id)
        }
    }
}
