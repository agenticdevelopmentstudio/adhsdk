
- **Apple implementation (AppKit)**: The panel lives in
  `Features/AIPlugins/Settings/`. `AIPanelViewController`
  (`AISettingsViewPanelController.swift`) is a
  `SettingsPanelSplitViewController` whose footer is an
  `AddRemoveFooterView`; the + button presents `ProviderPicker` over the
  window, − confirms with an `NSAlert` (a sheet when the panel has a
  window), and each configuration's page is a private
  `ProviderConfigPanelViewController` reused by configuration id.
  `LLMProvidersListViewModel` owns the list and calls `AIProviderConfigEditing`
  for add, rename and remove, the same calls a script's `make`, `set name`
  and `delete` of an `AI provider` make;
  `PluginLoadFailuresPanel` is the trailing failures page, fed by
  `AIPluginManager.loadAllPlugins().failures`. The editor is the AppKit view
  `LLMProviderEditorView` (`LLMProvidersView.swift`), built from
  ComposableSettings rows: a secret field is a
  `ComposableSettings.SecureTextEditView`, any other field a
  `ComposableSettings.TextEditView`, and the connection group is a
  `ComposableSettings.GroupView` with an empty header view. The default
  model row is an `AIModelPickerControl` labelled "Default Model" over
  `AIProviderConfigStore.selectedModel(config:template:)` and
  `setModel(_:config:)`, refreshed from `AIProviderConfigStore.changes`; the
  field rows read and write `fieldValue(config:field:)` and
  `setFieldValue(_:config:field:)`, so every value goes through the installed
  backing. The deprecated `fieldSetting(config:field:)` and
  `modelSetting(config:template:)` reach only the app's UserSettings and are
  not used. The subtitle and title come from
  `ProviderConfigTitles` (`template.resolvedProvider`, `resolvedLLM`,
  `resolvedConfigType`), and the subtitle is set on the panel's
  `descriptor.subtitle`. The Test Chat is
  `AIChatViewController(pluginManager:configuration:pinsConfiguration: true)`
  inside a themed card, whose "Choose Model…" button presents
  `ModelChooser` in a popover. Deleting calls
  `AIProviderConfigStore.clearStoredValues(config:fields:)`, which asks the
  installed backing to clear each field and the model; the default backing
  writes `""` to each, and its secure values live in the Keychain.
- **SwiftUI**: A SwiftUI port would keep the list model as an observable
  object and host `ComposableSettings.SecureTextEditView` and
  `AIModelPickerControl` through `NSViewRepresentable`, or port those rows.
- **Apple implementation (registry mode)**: `AIPanelViewController(pluginManager:, registryOptions: ModelRegistryPanelOptions? = nil)`; the options struct holds `registry`, `roleNotes` and `emptyMessage`. The backing is `ModelRegistryAIProviderConfigBacking` (`Agents/Providers/`), a main-actor `AIProviderConfigBacking` built with `init(registry:origin:defaults:)` that Rooster installs in `main.swift` after `ModelRegistryImport` has run; the editor and `LLMProvidersListViewModel` keep reading `AIProviderConfigStore.backing`. The Roles row, Roles page, status dots, caption, Thinking and Connection groups and the editor's Roles row are added to the panel and `LLMProviderEditorView` in registry mode only, from `ModelRole.catalog`, `assignRole`, `reachability`, `consumers(of:)`, `status(for:)`, `test(_:)` and `upsert` of the model registry. A host without the Keychain group entitlement cannot open the shared registry and keeps the default backing with no options.
