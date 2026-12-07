
- **SwiftUI / AppKit**: `NoticeSettings` is `@MainActor`, like `UserSettings`. The backend is any `SharedSettingsBackend`; Rooster's talks XPC to its daemon.
- **Compose**: a settings repository with a pluggable `DataStore`-like source for the two keys.
- **React/Web**: a settings store whose two keys are fetched from and saved to a server, cached locally.
