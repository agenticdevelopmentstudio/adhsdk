import Foundation
import Combine
import AIPluginKit
import AgenticDeveloperHubSDKCore
import AgenticDeveloperHubSDKAgents

/// Backs the AI Connections settings list: the ordered configurations, the row the
/// editor is showing, and add/remove/rename against `AIProviderConfigStore.backing`
/// (the list, the selection and each configuration's values).
///
/// It always uses the installed backing, never one of its own: the editor's
/// model chooser and the Test Chat below it read the installed one too, and a
/// panel over a second store would show one store's values while they used
/// another's.
@MainActor
final class LLMProvidersListViewModel: ObservableObject {

    @Published var configurations: [AIProviderConfiguration] = []
    /// The row selected for editing (independent of the summaries-active id).
    @Published var selectedId: UUID?

    let pluginManager: AIPluginManager

    /// Invoked when the `+` control is tapped. The hosting AppKit controller sets
    /// this to present the modal provider picker over its window (SwiftUI can't
    /// present the AppKit sheet itself).
    var onRequestAddProvider: (() -> Void)?

    init(pluginManager: AIPluginManager) {
        self.pluginManager = pluginManager
        self.configurations = AIProviderConfigStore.backing.configurations
    }

    /// Where the list, the selection and each configuration's values are kept:
    /// whichever backing is installed now.
    private var backing: any AIProviderConfigBacking { AIProviderConfigStore.backing }

    /// The picker's rows: every available template as a (provider, LLM, config
    /// type) row, always sorted by provider name (then LLM, then config type for
    /// a stable, readable order — e.g. Anthropic's rows group together).
    var pickerRows: [ProviderPickerRow] {
        availableTemplates
            .map { ProviderPickerRow(available: $0) }
            .sorted { lhs, rhs in
                let byProvider = lhs.provider.localizedCaseInsensitiveCompare(rhs.provider)
                if byProvider != .orderedSame { return byProvider == .orderedAscending }
                let byLLM = lhs.llm.localizedCaseInsensitiveCompare(rhs.llm)
                if byLLM != .orderedSame { return byLLM == .orderedAscending }
                return lhs.configType.localizedCaseInsensitiveCompare(rhs.configType) == .orderedAscending
            }
    }

    /// Every provider template every installed plugin advertises.
    var availableTemplates: [AIPluginManager.AvailableProviderTemplate] {
        pluginManager.availableTemplates
    }

    func add(_ available: AIPluginManager.AvailableProviderTemplate) {
        let template = available.template
        let config = AIProviderConfiguration(
            name: uniqueName(template.displayName),
            pluginIdentifier: available.pluginIdentifier,
            templateId: template.id
        )
        let fields = resolvedFields(pluginIdentifier: available.pluginIdentifier, template: template)
        AIProviderConfigStore.seed(config: config, template: template, fields: fields)
        configurations.append(config)
        persist()
        selectedId = config.id
    }

    func remove(_ id: UUID) {
        guard let index = configurations.firstIndex(where: { $0.id == id }) else { return }
        let config = configurations[index]
        // Clear the config's stored fields/secrets/model even when its template no
        // longer resolves (plugin uninstalled or template renamed): fall back to the
        // descriptor's shared field list so the Keychain API key is still removed,
        // honoring the delete confirmation's "including any API key" promise.
        let fields: [AIPluginDescriptor.Field]
        if let template = pluginManager.template(
            pluginIdentifier: config.pluginIdentifier, templateId: config.templateId
        ) {
            fields = resolvedFields(pluginIdentifier: config.pluginIdentifier, template: template)
        } else {
            fields = pluginManager.descriptor(for: config.pluginIdentifier)?.fields ?? []
        }
        AIProviderConfigStore.clearStoredValues(config: config, fields: fields)
        configurations.remove(at: index)
        persist()
        if selectedId == id { selectedId = configurations.first?.id }
        if backing.selectedConfigurationId == id.uuidString {
            backing.selectedConfigurationId = ""
        }
    }

    func rename(_ id: UUID, to newName: String) {
        guard let index = configurations.firstIndex(where: { $0.id == id }) else { return }
        let trimmed = newName.trimmingCharacters(in: .whitespaces)
        guard !trimmed.isEmpty, trimmed != configurations[index].name else { return }
        configurations[index].name = uniqueName(trimmed, excluding: id)
        persist()
    }

    /// A name not already used by another configuration, appending " 2", " 3", ….
    func uniqueName(_ base: String, excluding id: UUID? = nil) -> String {
        AIProviderConfiguration.uniqueName(
            base, avoiding: Set(configurations.filter { $0.id != id }.map(\.name))
        )
    }

    /// Re-reads the list from the backing, after a change made elsewhere (the
    /// registry, from another app). Answers whether the ids or their order
    /// changed, which is what needs the panels rebuilt.
    @discardableResult
    func reloadConfigurations() -> Bool {
        let stored = backing.configurations
        guard stored != configurations else { return false }
        let idsChanged = stored.map(\.id) != configurations.map(\.id)
        configurations = stored
        if let selectedId, configuration(for: selectedId) == nil { self.selectedId = nil }
        return idsChanged
    }

    func configuration(for id: UUID) -> AIProviderConfiguration? {
        configurations.first { $0.id == id }
    }

    private func resolvedFields(
        pluginIdentifier: String,
        template: AIPluginDescriptor.ProviderTemplate
    ) -> [AIPluginDescriptor.Field] {
        pluginManager.fields(pluginIdentifier: pluginIdentifier, template: template)
    }

    private func persist() {
        backing.configurations = configurations
    }
}

/// The registry half of the panel when it has `ModelRegistryPanelOptions`:
/// the entries as the registry lists them, each enabled entry's reachability
/// probe, the Roles page's rows and the editor's registry rows.
///
/// The configurations list itself stays with ``LLMProvidersListViewModel``,
/// over the installed backing; this reads what the backing does not carry
/// (roles, thinking budget, status, consumers) straight from the registry.
@MainActor
final class ModelRegistryPanelModel: ObservableObject {

    /// A model row's dot.
    enum Probe: Equatable {
        /// Grey hollow: the probe is running.
        case probing
        /// Filled.
        case reachable
        /// Hollow, with the reason beside it.
        case unreachable(String)
    }

    @Published private(set) var entries: [ModelEntry] = []
    /// The dot of every enabled entry that has been probed.
    @Published private(set) var probes: [UUID: Probe] = [:]
    /// Entries whose Test is running.
    @Published private(set) var testing: Set<UUID> = []

    let roleNotes: [String: String]
    let emptyMessage: String
    /// Called when a write is refused: an out-of-range budget, a registry that throws.
    var onRefusal: @MainActor () -> Void = { RefusalFeedback.announce() }

    private let source: any ModelRegistryPanelSource
    /// The newest probe begun for each entry; an older one's answer is dropped.
    private var probeGenerations: [UUID: Int] = [:]
    /// What the last Test of each entry returned, until the registry next changes.
    private var testResults: [UUID: ModelTestResult] = [:]
    private var observation: Task<Void, Never>?

    convenience init(options: ModelRegistryPanelOptions) {
        self.init(source: options.registry, roleNotes: options.roleNotes, emptyMessage: options.emptyMessage)
    }

    init(source: any ModelRegistryPanelSource, roleNotes: [String: String], emptyMessage: String) {
        self.source = source
        self.roleNotes = roleNotes
        self.emptyMessage = emptyMessage
        reload()
    }

    isolated deinit {
        observation?.cancel()
    }

    // MARK: - Registry

    /// Re-reads the entries. A probe of an entry that is gone is forgotten.
    func reload() {
        let listed = (try? source.list()) ?? []
        if listed != entries { entries = listed }
        let live = Set(listed.filter(\.enabled).map(\.id))
        let stale = probes.keys.filter { !live.contains($0) }
        for id in stale { probes[id] = nil }
        probeGenerations = probeGenerations.filter { live.contains($0.key) }
        testResults = [:]
    }

    /// Follows the registry: every change re-reads it and probes again.
    func startObserving() {
        guard observation == nil else { return }
        let changes = source.changes
        observation = Task { [weak self] in
            for await _ in changes {
                guard let self else { return }
                self.reload()
                self.probeAll()
            }
        }
    }

    // MARK: - Reachability

    /// Probes every enabled entry; a disabled entry is never probed.
    @discardableResult
    func probeAll() -> [Task<Void, Never>] {
        entries.filter(\.enabled).map { probe($0.id) }
    }

    /// Probes one entry. Its dot is grey hollow until the answer, which is
    /// ignored when the entry is gone or a newer probe of it began.
    @discardableResult
    func probe(_ id: UUID) -> Task<Void, Never> {
        let generation = (probeGenerations[id] ?? 0) + 1
        probeGenerations[id] = generation
        probes[id] = .probing
        let source = source
        return Task { [weak self] in
            let result = await source.reachability(id)
            self?.finishProbe(id, generation: generation, result: result)
        }
    }

    private func finishProbe(_ id: UUID, generation: Int, result: ModelReachability) {
        guard probeGenerations[id] == generation,
              entries.contains(where: { $0.id == id && $0.enabled }) else { return }
        switch result {
        case .reachable: probes[id] = .reachable
        case .unreachable(let reason): probes[id] = .unreachable(reason)
        }
    }

    /// The model row's subtitle for `id`, its template's subtitle being `base`.
    func rowSubtitle(for id: UUID, base: String?) -> String? {
        guard let entry = entries.first(where: { $0.id == id }) else { return base }
        return ModelRegistryPanelText.rowSubtitle(base: base, probe: probes[id], enabled: entry.enabled)
    }

    // MARK: - Roles

    var rolesSubtitle: String { ModelRegistryPanelText.rolesSubtitle(entries) }

    var roleRows: [ModelRoleRow] { ModelRegistryPanelText.roleRows(entries, notes: roleNotes) }

    /// Gives `role` to `id`, or to no entry.
    func assign(role: String, to id: UUID?) {
        do {
            try source.assignRole(role, to: id)
        } catch {
            onRefusal()
        }
        reload()
    }

    // MARK: - Editor

    func entry(_ id: UUID) -> ModelEntry? {
        entries.first { $0.id == id }
    }

    func caption(for id: UUID) -> String {
        ModelRegistryPanelText.caption(consumers: (try? source.consumers(of: id)) ?? [])
    }

    func editorRoles(for id: UUID) -> String {
        ModelRegistryPanelText.editorRoles(entry(id)?.roles ?? [])
    }

    func statusLine(for id: UUID) -> String {
        if testing.contains(id) { return ModelRegistryPanelText.testing }
        if let result = testResults[id] { return ModelRegistryPanelText.statusLine(result) }
        return ModelRegistryPanelText.statusLine(try? source.status(for: id))
    }

    /// Runs the registry's test for `id`; the registry stores the result.
    func runTest(_ id: UUID) async {
        guard !testing.contains(id) else { return }
        testing.insert(id)
        let result = await source.test(id)
        testResults[id] = result
        testing.remove(id)
    }

    func thinkingBudget(for id: UUID) -> Int? {
        entry(id)?.thinkingBudgetTokens
    }

    /// Extended thinking on writes 8000, off writes no budget.
    @discardableResult
    func setThinking(_ isOn: Bool, for id: UUID) -> Bool {
        guard isOn != (thinkingBudget(for: id) != nil) else { return true }
        return write(budget: isOn ? ModelRegistryPanelText.defaultThinkingBudget : nil, for: id)
    }

    /// Stores a typed budget, or refuses one outside `ModelEntry.thinkingBudgetRange`
    /// and writes nothing.
    @discardableResult
    func setBudget(_ budget: Int, for id: UUID) -> Bool {
        guard ModelEntry.thinkingBudgetRange.contains(budget) else {
            onRefusal()
            return false
        }
        guard budget != thinkingBudget(for: id) else { return true }
        return write(budget: budget, for: id)
    }

    private func write(budget: Int?, for id: UUID) -> Bool {
        do {
            guard var stored = try source.get(id) else {
                onRefusal()
                return false
            }
            stored.thinkingBudgetTokens = budget
            try source.upsert(stored, secrets: nil)
        } catch {
            onRefusal()
            return false
        }
        reload()
        return true
    }
}
