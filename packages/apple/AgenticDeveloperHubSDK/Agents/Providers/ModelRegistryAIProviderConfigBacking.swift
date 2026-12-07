import Foundation
import Combine
import AIPluginKit
import AgenticDeveloperHubSDKCore
import os

/// An `AIProviderConfigBacking` over the shared `ModelRegistry`, so the LLM
/// Providers panel edits the models every app and daemon on the Mac shares.
///
/// - The configurations are the entries' configurations, in `list()` order,
///   read from a snapshot refreshed after every write and every registry change.
/// - A non-secret field is `entry.fields[key]`; a secret is the registry's
///   secret for the entry. The model is `entry.model`.
/// - The selection is the host's own, under ``selectionKey`` in its defaults.
/// - `changes` follow `registry.changes`: the backing diffs its snapshot and
///   says `.configurations`, `.values(id)` or, when it cannot tell, `.unknown`.
///   Its own writes are announced at once, with exactly what they touched.
///
/// The panel seeds a new configuration's values before it adds the
/// configuration to the list, so values written for an id the registry does
/// not hold yet are kept in memory and stored with the entry when it is created.
@MainActor
public final class ModelRegistryAIProviderConfigBacking: AIProviderConfigBacking {

    /// Where the selected configuration id is kept in the host's defaults.
    public static let selectionKey = "models_panel_selected_id"

    private let registry: ModelRegistry
    private let origin: String
    private let defaults: UserDefaults
    private let subject = PassthroughSubject<AIProviderConfigChange, Never>()
    private var snapshot: [ModelEntry] = []
    /// Values written for configurations not in the registry yet, by id.
    private var pending: [UUID: PendingValues] = [:]
    /// Set by a write of this backing, whose change was announced already: the
    /// registry change it causes, which shows nothing new, is not announced again.
    private var announcedOwnWrite = false
    private var observation: Task<Void, Never>?

    /// - Parameters:
    ///   - registry: the registry the configurations live in.
    ///   - origin: the host's bundle id, stored on each entry it creates.
    ///   - defaults: the host's own defaults, for the selection.
    public init(registry: ModelRegistry, origin: String, defaults: UserDefaults) {
        self.registry = registry
        self.origin = origin
        self.defaults = defaults
        reload()
        let changes = registry.changes
        observation = Task { [weak self] in
            for await _ in changes {
                guard let self else { return }
                self.registryDidChange()
            }
        }
    }

    isolated deinit {
        observation?.cancel()
    }

    // MARK: - Configurations

    public var configurations: [AIProviderConfiguration] {
        get { snapshot.map(\.configuration) }
        set { apply(newValue) }
    }

    public var selectedConfigurationId: String {
        get { defaults.string(forKey: Self.selectionKey) ?? "" }
        set {
            guard newValue != selectedConfigurationId else { return }
            defaults.set(newValue, forKey: Self.selectionKey)
            subject.send(.selection)
        }
    }

    /// Creates the configurations the snapshot lacks (enabled, with the
    /// host's origin and any values written for them), removes the ones the
    /// new list lacks, and replaces a configuration that differs (a rename).
    /// The registry keeps its own order, so a move changes nothing.
    private func apply(_ newValue: [AIProviderConfiguration]) {
        let stored = Dictionary(snapshot.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        let kept = Set(newValue.map(\.id))
        for config in newValue {
            if let cached = stored[config.id] {
                guard cached.configuration != config, var entry = current(config.id) else { continue }
                entry.configuration = config
                write("rename", config.id) { try registry.upsert(entry, secrets: nil) }
            } else {
                create(config)
            }
        }
        for entry in snapshot where !kept.contains(entry.id) {
            pending[entry.id] = nil
            write("remove", entry.id) { try registry.remove(entry.id) }
        }
        reloadAnnouncing(.configurations)
    }

    private func create(_ config: AIProviderConfiguration) {
        let values = pending.removeValue(forKey: config.id) ?? PendingValues()
        let entry = ModelEntry(
            configuration: config, fields: values.fields, model: values.model, enabled: true, origin: origin)
        let secrets = values.secrets.filter { !$0.value.isEmpty }
        write("create", config.id) { try registry.create(entry, secrets: secrets.isEmpty ? nil : secrets) }
    }

    // MARK: - Values

    public func fieldValue(config id: UUID, field key: String, secure: Bool) -> String {
        guard let entry = entry(id) else {
            let values = pending[id]
            return (secure ? values?.secrets[key] : values?.fields[key]) ?? ""
        }
        guard secure else { return entry.fields[key] ?? "" }
        return secret(of: entry, field: key) ?? ""
    }

    /// The secret store answers nil for a value it cannot read; a field the
    /// entry lists as stored that reads back nil is unreadable.
    public func secretIsUnreadable(config id: UUID, field key: String) -> Bool {
        guard let entry = entry(id), entry.secretFields.contains(key) else { return false }
        return secret(of: entry, field: key) == nil
    }

    public func hasStoredSecret(config id: UUID, field key: String) -> Bool {
        guard let entry = entry(id) else { return !(pending[id]?.secrets[key] ?? "").isEmpty }
        return entry.secretFields.contains(key)
    }

    public func clearSecret(config id: UUID, field key: String) {
        setFieldValue("", config: id, field: key, secure: true)
    }

    public func setFieldValue(_ value: String, config id: UUID, field key: String, secure: Bool) {
        guard entry(id) != nil else {
            if secure {
                pending[id, default: PendingValues()].secrets[key] = value
            } else {
                pending[id, default: PendingValues()].fields[key] = value.isEmpty ? nil : value
            }
            return
        }
        guard var entry = current(id) else { return reloadAnnouncing(.configurations) }
        if secure {
            guard var secrets = readableSecrets(of: entry, except: [key], action: "write a secret") else { return }
            secrets[key] = value
            write("write a secret", id) { try registry.upsert(entry, secrets: secrets) }
        } else {
            guard entry.fields[key] != (value.isEmpty ? nil : value) else { return }
            entry.fields[key] = value.isEmpty ? nil : value
            write("write a field", id) { try registry.upsert(entry, secrets: nil) }
        }
        reloadAnnouncing(.values(id))
    }

    public func model(config id: UUID) -> String {
        guard let entry = entry(id) else { return pending[id]?.model ?? "" }
        return entry.model ?? ""
    }

    public func setModel(_ model: String, config id: UUID) {
        let stored = model.isEmpty ? nil : model
        guard entry(id) != nil else {
            pending[id, default: PendingValues()].model = stored
            return
        }
        guard var entry = current(id) else { return reloadAnnouncing(.configurations) }
        guard entry.model != stored else { return }
        entry.model = stored
        write("write the model", id) { try registry.upsert(entry, secrets: nil) }
        reloadAnnouncing(.values(id))
    }

    /// Empties the listed fields, the listed secrets and the model of an entry
    /// still in the registry, and drops any values held for one that is not.
    /// When a stored secret it does not list cannot be read, it clears nothing.
    public func clear(config id: UUID, fields: [AIPluginDescriptor.Field]) {
        pending[id] = nil
        guard entry(id) != nil else { return }
        guard var entry = current(id) else { return reloadAnnouncing(.configurations) }
        let secretKeys = Set(fields.filter(\.isSecret).map(\.key))
        for field in fields where !field.isSecret { entry.fields[field.key] = nil }
        entry.model = nil
        var secrets: [String: String]?
        if !secretKeys.isDisjoint(with: entry.secretFields) {
            // A secret it must keep cannot be read: clearing the others would
            // delete it, and clearing only the fields would leave the listed
            // secrets stored behind a cleared form. Nothing is written.
            guard let kept = readableSecrets(of: entry, except: secretKeys, action: "clear the secrets") else {
                return reloadAnnouncing(.values(id))
            }
            secrets = kept
        }
        write("clear", id) { try registry.upsert(entry, secrets: secrets) }
        reloadAnnouncing(.values(id))
    }

    public func listModels(config id: UUID) async throws -> ProviderModelList? {
        guard entry(id) != nil else { return nil }
        return ProviderModelList(ids: try await registry.listModels(id))
    }

    // MARK: - Changes

    public var changes: AnyPublisher<Void, Never> {
        subject.map { _ in () }.eraseToAnyPublisher()
    }

    public var detailedChanges: AnyPublisher<AIProviderConfigChange, Never> {
        subject.eraseToAnyPublisher()
    }

    /// Re-reads the registry and announces what the change touched. A change
    /// that shows nothing new is this backing's own write (already announced)
    /// when one is outstanding, else `.unknown`: something the snapshot does
    /// not hold changed, such as a secret's value.
    func registryDidChange() {
        let old = snapshot
        reload()
        let change = Self.change(from: old, to: snapshot)
        if change == nil, announcedOwnWrite {
            announcedOwnWrite = false
            return
        }
        announcedOwnWrite = false
        subject.send(change ?? .unknown)
    }

    /// What changed between two snapshots: `.configurations` when the list
    /// (ids, names, order) differs, `.values(id)` when exactly one entry
    /// differs otherwise, `.unknown` when several do, nil when none does.
    static func change(from old: [ModelEntry], to new: [ModelEntry]) -> AIProviderConfigChange? {
        if old.map(\.configuration) != new.map(\.configuration) { return .configurations }
        let before = Dictionary(old.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        let changed = new.filter { before[$0.id] != $0 }.map(\.id)
        switch changed.count {
        case 0: return nil
        case 1: return .values(changed[0])
        default: return .unknown
        }
    }

    // MARK: - Helpers

    private func entry(_ id: UUID) -> ModelEntry? {
        snapshot.first { $0.id == id }
    }

    /// The entry as the registry holds it now, for a write that replaces the
    /// whole row: the snapshot can lag another writer (a role assignment, a
    /// thinking budget) whose change a write from it would undo. Nil when the
    /// entry is gone or the read fails, and the write is skipped.
    private func current(_ id: UUID) -> ModelEntry? {
        do {
            return try registry.get(id)
        } catch {
            Self.logger.error("""
                Could not read model entry \(id.uuidString, privacy: .public): \
                \(error.localizedDescription, privacy: .public)
                """)
            return nil
        }
    }

    /// One secret of the entry, read alone; nil when it is not stored or
    /// cannot be read.
    private func secret(of entry: ModelEntry, field key: String) -> String? {
        guard entry.secretFields.contains(key) else { return nil }
        var single = entry
        single.secretFields = [key]
        return registry.secretValues(of: single)[key]
    }

    /// Every stored secret of the entry but `excluded`, for a write that
    /// replaces the whole set. Nil, and the write is skipped, when one of
    /// them cannot be read: leaving it out would delete it.
    private func readableSecrets(
        of entry: ModelEntry, except excluded: Set<String>, action: String
    ) -> [String: String]? {
        var values: [String: String] = [:]
        for field in entry.secretFields where !excluded.contains(field) {
            guard let value = secret(of: entry, field: field) else {
                Self.logger.error("""
                    Could not \(action, privacy: .public) for model entry \(entry.id.uuidString, privacy: .public): \
                    the secret '\(field, privacy: .public)' cannot be read
                    """)
                return nil
            }
            values[field] = value
        }
        return values
    }

    private func write(_ action: String, _ id: UUID, _ body: () throws -> Void) {
        do {
            try body()
            announcedOwnWrite = true
        } catch {
            Self.logger.error("""
                Could not \(action, privacy: .public) model entry \(id.uuidString, privacy: .public): \
                \(error.localizedDescription, privacy: .public)
                """)
        }
    }

    private func reload() {
        do {
            snapshot = try registry.list()
        } catch {
            Self.logger.error("Could not list the model registry: \(error.localizedDescription, privacy: .public)")
        }
    }

    private func reloadAnnouncing(_ change: AIProviderConfigChange) {
        reload()
        subject.send(change)
    }

    /// Values written for a configuration before it was added to the list.
    private struct PendingValues {
        var fields: [String: String] = [:]
        var secrets: [String: String] = [:]
        var model: String?
    }
}

extension ModelRegistryAIProviderConfigBacking: Loggable {
    public static nonisolated let logger = makeLogger()
}
