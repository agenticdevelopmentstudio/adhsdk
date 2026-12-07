
### Keys

- **notice-settings-keys**: `NoticeSettings.keys` MUST be a `SharedSettingKeys` holding exactly the names `notice_routing_rules` and `notice_toast_stack_offsets`, taken from `routingRules.key` and `toastStackOffsets.key`.
- **notice-settings-keys-unchanged**: The two setting names and defaults MUST NOT change, so stored values keep loading.

### Installing a backing store

- **install-routes-keys**: `NoticeSettings.install(backing:)` MUST build a `RoutedSettingsStorageProvider` routing `NoticeSettings.keys` to the given backend, with the shared settings store's current provider as its fallback, and install it with `UserSettings.install(routedProvider:)`.
- **install-returns-provider**: `install(backing:)` MUST return the provider it installed and MUST NOT start it; the host calls `start()` and `stop()`.
- **install-keeps-readers**: After `install(backing:)`, `UserSetting`s constructed earlier (`routingRules`, `toastStackOffsets`) MUST read through the routed provider and MUST hear its changes, so a host's observer of `routingRules` fires when the backend changes (`routed-install-keeps-instance`).
- **install-other-keys-untouched**: A key outside `NoticeSettings.keys` MUST keep going to the fallback provider (`routed-unrouted-to-fallback`).
- **install-before-load**: Until the routed provider has loaded, the two keys MUST read the fallback's value, so a host whose backend is unreachable still shows its last rules (`routed-reads-before-load`).
- **install-seeds-backend**: The first load that succeeds MUST write to the backend each of the two keys it lacks but the fallback held when `install(backing:)` ran, and read it as loaded, so installing a backend never replaces the user's settings with the defaults. A key the backend holds MUST win, a seed that fails to write MUST be tried again at the next load, and once seeded a key MUST NOT be seeded again.

### Hosts that do not install

- **no-install-unchanged**: A host that never calls `install(backing:)` MUST read and write both keys through its existing provider exactly as before this ingredient.

### NoticeStackOffset

- **stack-offset-headless**: `NoticeStackOffset` (`dx`, `dy`, `zero`, `isZero`; `Codable`, `Equatable`, `Sendable`) MUST be declared in `Notifications` and nowhere else; `NotificationsUI` uses it by importing `Notifications` and MUST NOT redeclare the name, not even as a `typealias`. Its coding MUST NOT change.
