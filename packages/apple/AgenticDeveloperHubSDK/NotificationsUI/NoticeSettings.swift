import Foundation
import AgenticDeveloperHubSDKCore
import AgenticDeveloperHubSDKNotifications

/// Where the notification styles are stored: the routing rules as one
/// setting, which the settings panel edits and a host reads into its
/// presentation center.
@MainActor
public enum NoticeSettings {

    /// Every profile, override and global switch, JSON-encoded under one key.
    public static let routingRules = UserSetting<NoticeRoutingRules>(
        "notice_routing_rules", default: .defaults)

    /// How far the user dragged each toast stack from its position's anchor,
    /// keyed by `NoticeProfile.Position.rawValue`; it applies on every screen.
    public static let toastStackOffsets = UserSetting<[String: NoticeStackOffset]>(
        "notice_toast_stack_offsets", default: [:])

    /// The two keys a host may route to its own store with `install(backing:)`.
    public static let keys = SharedSettingKeys(names: [routingRules.name, toastStackOffsets.name])

    /// Routes `keys` to `backend`, cached, and every other key to the
    /// provider the shared store uses now. Until the provider's first load
    /// succeeds, the two keys read that provider's values, so a host whose
    /// backend is unreachable still shows its last rules. The settings made
    /// before the install read through it and hear its changes.
    ///
    /// The first load that succeeds seeds the backend: a key it lacks but
    /// the provider in use now holds (the user's settings from before the
    /// install) is written to it, once, so installing a backend never trades
    /// the user's settings for the defaults. A key the backend holds wins.
    ///
    /// Returns the installed provider unstarted: the host calls `start()`
    /// and `stop()`. A host that never calls this keeps its own storage.
    @discardableResult
    public static func install(backing backend: any SharedSettingsBackend) -> RoutedSettingsStorageProvider {
        let fallback = UserSettings.shared.settingsStorageProvider
        var seeds: [String: Data] = [:]
        seeds[routingRules.name] = seed(routingRules, from: fallback)
        seeds[toastStackOffsets.name] = seed(toastStackOffsets, from: fallback)
        let provider = RoutedSettingsStorageProvider(
            routed: keys,
            backend: SeedingSharedSettingsBackend(backend, seeds: seeds),
            fallback: fallback
        )
        UserSettings.install(routedProvider: provider)
        return provider
    }

    /// The JSON of the value `provider` holds for `setting`, or nil when it
    /// holds none (a default is never seeded).
    private static func seed<Value: Codable & Sendable>(
        _ setting: UserSetting<Value>, from provider: SettingsStorageProvider
    ) -> Data? {
        guard provider.contains(setting) else { return nil }
        let encoder = JSONEncoder()
        encoder.outputFormatting = .sortedKeys
        return try? encoder.encode(provider.get(setting))
    }

    /// Set once the legacy migration has run, so it never runs twice.
    static let migratedMarkerKey = "notice_routing_migrated_v1"

    /// Carries a host's retired "deliver notifications" boolean into the
    /// rules, once: a stored `true` adds a system item to `fyi`'s set, a
    /// stored `false` empties every set, so nothing is presented (see
    /// `NoticeRoutingRules.migratingLegacyDeliverSetting`). The legacy key is
    /// removed either way, and a marker keeps a stale value that reappears
    /// later from undoing the user's choice.
    public static func migrateLegacyDeliverSetting(
        defaults: UserDefaults,
        legacyKey: String,
        store: SettingsStore = UserSettings.shared
    ) {
        guard !defaults.bool(forKey: migratedMarkerKey) else { return }
        let legacy = defaults.object(forKey: legacyKey) as? Bool
        if legacy != nil {
            let current = store.get(routingRules)
            store.set(NoticeRoutingRules.migratingLegacyDeliverSetting(legacy, into: current), for: routingRules)
        }
        defaults.removeObject(forKey: legacyKey)
        defaults.set(true, forKey: migratedMarkerKey)
    }
}

/// A shared backend whose first successful load writes the `seeds` it lacks
/// to it and answers them as loaded. A seed that fails to write is left out
/// and tried again at the next load; a seed the backend already holds, or
/// has taken, is dropped, so once seeded it never seeds again.
final class SeedingSharedSettingsBackend: SharedSettingsBackend, @unchecked Sendable {

    private let backend: any SharedSettingsBackend
    private let lock = NSLock()
    private var seeds: [String: Data]

    init(_ backend: any SharedSettingsBackend, seeds: [String: Data]) {
        self.backend = backend
        self.seeds = seeds
    }

    func load() async throws -> [String: Data] {
        var loaded = try await backend.load()
        let pending = lock.withLock { seeds }
        var settled: Set<String> = []
        for (key, value) in pending.sorted(by: { $0.key < $1.key }) {
            guard loaded[key] == nil else {
                settled.insert(key)
                continue
            }
            do {
                try await backend.set(value, forKey: key)
                loaded[key] = value
                settled.insert(key)
            } catch {
                continue
            }
        }
        lock.withLock { settled.forEach { seeds[$0] = nil } }
        return loaded
    }

    func value(forKey key: String) async throws -> Data? { try await backend.value(forKey: key) }
    func set(_ value: Data, forKey key: String) async throws { try await backend.set(value, forKey: key) }
    func remove(forKey key: String) async throws { try await backend.remove(forKey: key) }
    var changes: AsyncStream<String> { backend.changes }
}
