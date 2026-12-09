- **AppKit**: Cocoa Scripting, through the shared scripting router's element
  collection, with settings and themes as `NSObject` wrappers whose
  `objectSpecifier` is a unique-id specifier on the application. The catalog
  is filled by `SettingsStore.readObserver` while it builds the panels with
  `capture`.
