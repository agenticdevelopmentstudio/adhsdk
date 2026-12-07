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
    /// Returns the installed provider unstarted: the host calls `start()`
    /// and `stop()`. A host that never calls this keeps its own storage.
    @discardableResult
    public static func install(backing backend: any SharedSettingsBackend) -> RoutedSettingsStorageProvider {
        let provider = RoutedSettingsStorageProvider(
            routed: keys,
            backend: backend,
            fallback: UserSettings.shared.settingsStorageProvider
        )
        UserSettings.install(routedProvider: provider)
        return provider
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
