
### Panel and List

- **providers-panel-identity**: The panel MUST be titled "AI Connections"
  and its sidebar headed "Connections", and it MUST list one row per
  provider configuration, in the order of the provider-configurations list.
- **providers-panel-load-failures**: When loading the plugins reports one or
  more failures, the panel MUST append one more row after the configurations,
  titled "1 plugin failed to load" or "<n> plugins failed to load", whose
  page lists each failure as "<plugin name>: <message>". With no failures
  there MUST be no such row.
- **providers-panel-add**: The + button MUST open the provider picker over
  the panel's window, listing every available template sorted
  case-insensitively by provider, then LLM, then config type. Choosing a
  template MUST append a configuration named after the template's display
  name (made unique among the configurations), seeded from the template
  (`config-store-seed` in the plugin runtime), persisted, and selected.
- **providers-panel-remove-confirm**: The − button MUST be enabled only
  while a configuration is selected. Pressing it MUST ask "Delete
  “<name>”?" with the explanation "This removes the configuration and its
  stored settings, including any API key.", a destructive "Delete" button
  and "Cancel" (as a sheet on the panel's window, or a modal alert when there
  is none); with nothing selected it MUST refuse with the platform's refusal
  feedback instead.
- **providers-panel-remove-clears-values**: Deleting a configuration MUST
  clear every stored field value of that configuration, secrets included,
  and its stored model, using the template's fields, or the plugin's shared fields when the
  template no longer resolves, so a stored key is removed either way. It
  MUST then drop the configuration from the list, persist the list, clear
  the selected-configuration-id setting when it named that configuration,
  and select the row before it, or the first row when it was first.
- **providers-panel-keeps-panels**: Adding or removing a configuration MUST
  keep the existing editors of the configurations it did not touch, so their
  in-progress edits survive.
- **providers-panel-rename**: Editing the Name row MUST rename the
  configuration to the trimmed text, made unique among the other
  configurations; empty or unchanged text MUST be ignored. The sidebar row
  and the editor's Name row MUST then show the stored name.

### Configuration Editor

- **providers-panel-subtitle**: Each configuration's panel descriptor MUST
  carry the subtitle "Provider - LLM - Config type", built from the
  template's resolved provider, resolved LLM and resolved config type joined
  by " - ", with empty parts dropped (no subtitle when all three are empty),
  and MUST update it when the configuration's template changes.
- **providers-editor-title**: The configuration editor's title MUST read
  "Provider, LLM, Config type", built from the same three parts joined by
  ", ", with empty parts dropped, and MUST read the configuration's name
  when that leaves nothing.
- **providers-editor-default-model-row**: The editor MUST show a default
  model row: a model picker control labelled "Default Model", bound to the
  per-configuration model setting, whose name is the stored model when
  non-empty, else the template's resolved default model, and whose chosen
  model is written to that setting. This is the model the configuration
  resolves to (`config-store-model-default` in
  [adhsdk.ingredient.ai.plugins.plugin-runtime](cookbook:e886e448-6aa5-4359-979d-49fba713ab2a))
  and the model a feature gets when it stores `""`. The row MUST refresh
  when that setting changes elsewhere, such as from the Test Chat, and MUST
  rebuild what its chooser lists (and the name's display lookup) when a
  connection field it reads changes, such as the base URL or the API key.
- **providers-editor-no-free-text-model**: The editor MUST NOT offer a
  free-text model field; the default model row is the only way the editor
  sets the model.
- **providers-editor-untitled-connection-group**: The editor's connection
  field group (the Name row, the template fields and the default model row)
  MUST be shown with no group title.
- **providers-editor-secret-reveal**: Every secret field in the editor MUST
  use the secure text row with reveal
  ([adhsdk.ingredient.ui.settings.rows.secure-text-edit-view](cookbook:2e0bf51e-905d-476d-9c0c-48465174ba59)),
  whose requirements (`stored-secret-shows-as-dots`,
  `trailing-accessory-buttons` and the `reobscure-on-*` rules) govern how the
  field shows, copies and re-obscures the secret.
- **providers-test-chat-model-only**: The editor's Test Chat MUST pin its
  configuration: it MUST hide the provider choice and show only the model
  row, whose Choose Model action opens the popover model chooser for that
  configuration.

### Registry Mode

These requirements apply only when the panel is given
`ModelRegistryPanelOptions` (`providers-registry-options`). Without them every
requirement above holds unchanged and none below applies, so
`providers-panel-identity` is overridden only by `providers-models-header`.

- **providers-registry-options**: The panel MUST accept an optional
  `ModelRegistryPanelOptions` holding `registry` (the model registry,
  [adhsdk.ingredient.ai.models.model-registry](cookbook:12d36a57-8d7d-454e-a2ee-44effbd9e93b)),
  `roleNotes` (a role id to an extra line, such as "Rooster's notifications
  agent uses this one.") and `emptyMessage` (the empty state's body). With none
  given the panel MUST show no Roles row, no status dot, no caption, no
  Thinking group, no Connection group and no editor Roles row, and MUST behave
  as it did before 1.1.0. The options are read once, when the panel is made.
- **providers-registry-backing**: The registry's configurations MUST reach the
  panel through `ModelRegistryAIProviderConfigBacking(registry:origin:defaults:)`,
  an implementation of the provider configuration backing
  ([adhsdk.ingredient.ai.plugins.plugin-runtime](cookbook:e886e448-6aa5-4359-979d-49fba713ab2a))
  that the host installs on the configuration store; the panel itself keeps
  reading only the configuration store (`providers-backing-*`).
- **providers-backing-configurations**: The backing's `configurations` MUST be
  each registry entry's configuration, in the registry's `list()` order, read
  from a snapshot refreshed on every registry change. Setting `configurations`
  MUST diff against the snapshot: a configuration not in the snapshot is
  created as a new enabled entry whose `origin` is the host's origin, one
  missing from the new list is removed from the registry, and one whose name
  differs is renamed on its entry.
- **providers-backing-fields**: A non-secret field MUST read and write
  `entry.fields[field]`. A secret field MUST read and write the registry's
  secret set for the entry, `hasStoredSecret` MUST come from the entry's
  `secretFields`, `secretIsUnreadable` MUST be true when reading the secret
  throws, and clearing a secret MUST write the entry's secret set without that
  key. The model and its setter MUST be the entry's `model`, and listing models
  MUST ask the registry to list the entry's provider's models.
- **providers-backing-selection**: The selected configuration id MUST be kept in
  the host's own defaults under `models_panel_selected_id`, so selection is per
  app and not per machine.
- **providers-backing-changes**: The backing MUST map the registry's change
  stream onto the configuration store's `changes` and `detailedChanges`: after
  diffing its snapshot it MUST send `.configurations` when the list changed,
  `.values(id)` when only one configuration's fields, secrets or model changed,
  and `.unknown` when it cannot tell.
- **providers-backing-install-order**: The host MUST install the backing only
  after the one-time import of its older configurations into the registry has
  run ([adhsdk.ingredient.ai.models.model-registry](cookbook:12d36a57-8d7d-454e-a2ee-44effbd9e93b),
  `app-import-once`), so the panel never opens on a registry that still has
  entries waiting to be imported. A host whose registry cannot be opened MUST
  keep the default backing and pass no options.
- **providers-models-header**: With options the sidebar MUST be headed
  "Models" in place of "Connections", and the panel's title MUST stay "AI
  Connections".
- **providers-roles-row**: With options the list's first row MUST be "Roles"
  (shown with the glyph ⇆), above every model row and the load-failures row. Its
  subtitle MUST list, joined by " · ", the display names
  (`ModelRole.displayName(for:)`) of the roles at least one entry holds, in
  catalog order and then the other held roles in the order met, or read "none
  assigned" when no entry holds a role. It MUST update when the registry
  changes. Selecting it MUST show the Roles page.
- **providers-select-by-id**: `selectConfiguration(id:)` MUST select the row and
  editor of the configuration with that id (a model entry's id over the
  registry) and return true, loading the panel first when needed; for an id no
  configuration has it MUST change nothing and return false.
- **providers-roles-page**: The Roles page MUST show the heading "Agents ask for
  a role, not a model. Changing a role here changes it for every app on this
  Mac." and then one row for each catalog role, followed by one for each other
  role an entry holds. Each row MUST show the role's display name, its summary
  followed by `roleNotes[id]` (on a new line) when present, and a popup listing
  every enabled entry by name plus "None", set to the entry that holds the role
  (the first enabled holder in list order) or "None". A role no entry holds
  whose resolution has no usage MUST show "Not assigned. Nothing uses it yet."
  in place of its summary. Choosing from the popup MUST call the registry's
  `assignRole(_:to:)` with the chosen entry, or with none for "None", and the
  page MUST refresh from the registry's next change.
- **providers-status-dots**: With options each model row MUST show a dot for its
  entry. The panel MUST probe every enabled entry with the registry's
  `reachability` when the panel appears and again after every registry change,
  without blocking the list. A dot MUST be filled (reachable), or hollow with
  the reason beside it, such as "LM Studio · not running" (unreachable), or
  hollow grey while its probe is running. A disabled entry MUST show no dot and
  no probe. A probe MUST send no tokens (`reachability-probe`), and a probe that
  finishes after its row is gone or after a newer probe began MUST be ignored.
- **providers-shared-caption**: With options each editor MUST show, above the
  Name row, the caption "Shared with every Agentic Developer app on this Mac"
  followed by " · used by: " and the consumer names from the registry's
  `consumers(of:)`, joined by ", ". The " · used by" part MUST be left out
  when the entry has no consumers. The caption MUST refresh when the registry
  changes.
- **providers-thinking-group**: With options each editor MUST show a group
  titled "Thinking" after the connection group. It MUST hold an "Extended
  thinking" switch, on when the entry's `thinkingBudgetTokens` is present, and a
  row "Thinking budget" with the explanation "Most tokens the model may spend
  thinking on one turn." and a number field in tokens, enabled only while the
  switch is on. Turning the switch on MUST write 8000 to the entry; turning it
  off MUST write an absent budget. A budget typed outside 1024 to 64000 MUST be
  refused (the registry throws `invalidThinkingBudget`): the field MUST show
  the stored value again and the panel MUST show the refusal feedback, and
  nothing MUST be written.
- **providers-connection-group**: With options each editor MUST show a group
  titled "Connection" after the Thinking group, with a "Status" row and a "Test"
  button. The row MUST read "Not tested" when the registry holds no status for
  the entry, and otherwise the last status: for a success "✓ reachable · <n> ms"
  followed by " · tools ✓" or " · tools ✗" and " · thinking ✓" or " ·
  thinking ✗" for each flag that is known and nothing for an unknown flag, and
  for a failure "✗ " followed by the message, such as "✗ 401 invalid x-api-key".
  Pressing Test MUST run the registry's `test(_:)` for the entry, show "Testing…"
  and disable the button until it returns, and then show the result it
  returned; the registry stores that result (`test-status-write`), so the next
  time the editor opens it shows the same line.
- **providers-editor-roles-row**: With options each editor MUST show, after the
  Connection group, a read-only "Roles" row listing the display names of the
  roles the entry holds, joined by ", " in catalog order, or "None". Clicking
  the row MUST select the Roles row of the list.
- **providers-empty-state**: With options and a registry with no entries, the
  area beside the list MUST show "No models yet", then the options'
  `emptyMessage`, then an "Add Model…" button that runs the same flow as the +
  button (`providers-panel-add`), and the Roles row's subtitle MUST read "none
  assigned". Adding the first entry MUST replace the empty state with that
  entry's editor.
