
**Decision**: Reuse `RoutedSettingsStorageProvider` and `SharedSettingsBackend` rather than add a notice-specific store protocol.
**Rationale**: The SDK already routes a key set to a backend with a cache, ordered writes, change echo suppression and a fallback; a second mechanism would duplicate it.
**Approved**: 2026-12-06

**Decision**: `NoticeStackOffset` moves to `Notifications`, with no `typealias` left behind.
**Rationale**: A daemon storing the offsets must validate them and links only the headless package. A `typealias` in `NotificationsUI` would declare the name a second time in a higher tier, which the repo's tier check refuses; no caller outside the SDK names the type, and `NotificationsUI` already imports `Notifications`.
**Approved**: 2026-12-06
