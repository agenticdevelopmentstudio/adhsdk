
`NoticeSettings` (adhsdk `NotificationsUI`) names where the notification styles live: `routingRules` (`notice_routing_rules`, a `NoticeRoutingRules`, default `.defaults`) and `toastStackOffsets` (`notice_toast_stack_offsets`, a `[String: NoticeStackOffset]` keyed by `NoticeProfile.Position.rawValue`, default empty). Every reader (`NoticeRulesControls`, `ToastStackWindow`, the style-set panels and a host's presentation center) reads them as ordinary `UserSetting`s.

This ingredient adds a pluggable backing store for those two keys. A host that owns the rules elsewhere (Rooster keeps them in its daemon) calls `NoticeSettings.install(backing:)` with a `SharedSettingsBackend`; the two keys are then served from a cache over that backend by a `RoutedSettingsStorageProvider` (described in `foundation/settings-storage`), and every other key stays where it was. A host that never calls it keeps reading and writing its own defaults, unchanged.

`NoticeStackOffset` moves to the headless `Notifications` package, so a daemon that stores the offsets can decode and validate them without linking AppKit; `NotificationsUI` imports it from there and declares no second copy of the name.
