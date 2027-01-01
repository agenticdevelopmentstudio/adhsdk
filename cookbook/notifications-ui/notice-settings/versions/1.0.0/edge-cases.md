
- **Installed twice**: a second `install(backing:)` wraps the first routed provider; the newest backend answers the two keys. A host installs once.
- **Backend unreachable**: reads fall back to the fallback provider's value until a load succeeds; a write updates the cache and is logged when the backend refuses it (`foundation/settings-storage`).
- **Backend holds an undecodable value**: the setting reads its default, as any `UserSetting` with an undecodable stored value does.
- **Error states of a dependency**: a backend error is the backend's; this ingredient adds no retry.
- **Offline or disconnected state**: same as backend unreachable.
