---
id: d3863175-a089-426d-982c-d489965593ac
title: "AI Providers Panel"
type: ingredient
version: 1.1.2
status: review
language: en
created: 2026-11-19
modified: 2027-01-01
author: Mike Fullerton
copyright: 2026 Mike Fullerton
license: MIT
summary: "The settings panel where a person adds, edits and removes AI provider configurations: one sidebar row per configuration, its editor, and a Test Chat pinned to it; with the model registry, also Roles, status dots, thinking and connection tests."
platforms:
  - swift
  - macos
tags:
  - ai-plugins
  - settings
  - provider-configuration
depends-on:
  - b3059939-21f5-414b-82e4-edd11b192ae8
  - 2e0bf51e-905d-476d-9c0c-48465174ba59
  - e886e448-6aa5-4359-979d-49fba713ab2a
  - 12d36a57-8d7d-454e-a2ee-44effbd9e93b
related:
  - e886e448-6aa5-4359-979d-49fba713ab2a
  - c9385bf6-3abc-486b-82b5-d57a62d86735
  - 12d36a57-8d7d-454e-a2ee-44effbd9e93b
references: []
approved-by: ""
approved-date: ""
---

# AI Providers Panel
## Overview

The AI Providers panel is the settings panel where a person edits the
provider configurations the plugin runtime
([adhsdk.ingredient.ai.plugins.plugin-runtime](cookbook:e886e448-6aa5-4359-979d-49fba713ab2a))
models and stores. The plugins coordinator hands it back as its settings
panel; its title is "AI Connections" and its sidebar is headed
"Connections".

Each configuration is one sidebar row. Selecting a row shows that
configuration's editor: a Name row, one row per field of the configuration's
template, and a default model row, followed by a Test Chat pinned to the
configuration. A + button adds a configuration from the provider picker and
a − button removes the selected one after a confirmation.

The editor sets the configuration's default model through the model picker
control
([adhsdk.ingredient.ai.plugins.model-picker](cookbook:b3059939-21f5-414b-82e4-edd11b192ae8)),
and its secret fields use the secure text row with reveal
([adhsdk.ingredient.ui.settings.rows.secure-text-edit-view](cookbook:2e0bf51e-905d-476d-9c0c-48465174ba59)).
Every other place that chooses a provider and a model uses the combined
provider model picker
([adhsdk.ingredient.ai.plugins.provider-model-picker](cookbook:c9385bf6-3abc-486b-82b5-d57a62d86735)),
and an empty stored model there means the default model set here.

**Registry mode (1.1.0).** A host that keeps its model configurations in the
shared model registry ([adhsdk.ingredient.ai.models.model-registry](cookbook:12d36a57-8d7d-454e-a2ee-44effbd9e93b))
hands the panel `ModelRegistryPanelOptions` (the registry, a note per role and
an empty-state message). The panel then reads and writes the registry through
`ModelRegistryAIProviderConfigBacking` and becomes the suite's Models list:
the sidebar is headed "Models", its first row is Roles (which role runs on
which model), each model row carries a status dot, and each editor adds a
shared-with caption, a Thinking group, a Connection group with a Test button
and a read-only Roles row. With no options the panel is exactly the one
described above.
## Behavioral Requirements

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
## Appearance

- **Sidebar**: headed "Connections", one row per configuration titled with
  the configuration's name, with the subtitle "Provider - LLM - Config type"
  (see **providers-panel-subtitle**), and a trailing load-failures row when
  plugins failed to load (see **providers-panel-load-failures**). Below the
  list, a footer with + ("Add a provider") and − ("Remove the selected
  provider") buttons.
- **Editor**: a title line reading "Provider, LLM, Config type" (the
  configuration's name when all three parts are empty), then one untitled
  group holding the Name row, one row per template field in the plugin's
  order (secret fields as the secure text row), and the "Default Model"
  model picker row (see **providers-editor-title**,
  **providers-editor-untitled-connection-group** and
  **providers-editor-default-model-row**). The editor is sized to its
  content.
- **Test Chat**: a card captioned "Test Chat" below the editor, at least
  240 points tall, showing the model row with its "Choose Model…" button and
  no provider choice (see **providers-test-chat-model-only**).

- **Registry mode**: With options the sidebar is headed "Models" and its first
  row is "⇆ Roles" with its subtitle ("Default · Fast · Local" or "none
  assigned"); each model row has a leading status dot (filled when reachable,
  hollow with the reason when not, grey while probing, none when disabled).
  Each editor opens with a caption "Shared with every Agentic Developer app on
  this Mac · used by: Rooster, Stenographer", then the connection group, a
  "Thinking" group ("Extended thinking" switch and "Thinking budget" number
  field in tokens with its explanation), a "Connection" group ("Status" line and
  a Test button) and a read-only "Roles" row, then the Test Chat. The Roles page
  is a heading and one row per role: display name and summary on the left, a
  popup of the enabled models on the right. The empty state is a centered "No
  models yet", the host's message and an "Add Model…" button (see
  **providers-roles-row**, **providers-roles-page**, **providers-status-dots**,
  **providers-shared-caption**, **providers-thinking-group**,
  **providers-connection-group**, **providers-editor-roles-row** and
  **providers-empty-state**).
## States

| State | What shows |
|-------|------------|
| Template resolves | The Name row, one row per template field, and the "Default Model" row. |
| Template does not resolve | The Name row only: no field rows and no "Default Model" row; the title falls back to the configuration's name. |
| Stored model empty | The "Default Model" row names the template's resolved default model. |
| No model to show | The "Default Model" row reads "Choose a Model". |
| Secret stored | The secret field shows dots, per the secure text row. |
| Nothing selected | The − button is disabled. |
| Plugins failed to load | A load-failures row follows the configurations. |
| Registry options absent | The panel is the plain Connections panel; no Roles row, dots, caption, Thinking or Connection group. |
| Registry options present | The sidebar is headed "Models", the first row is Roles, and each editor carries the caption, Thinking, Connection and Roles rows. |
| Roles assigned | The Roles row's subtitle lists the display names of the held roles, such as "Default · Fast". |
| No role assigned | The Roles row's subtitle reads "none assigned". |
| Role unassigned and unused | The Roles page row reads "Not assigned. Nothing uses it yet." in place of its summary, and its popup shows "None". |
| Role held outside the catalog | A Roles page row for that role, named by its raw id, follows the catalog roles. |
| Probing | The model row's dot is hollow grey. |
| Reachable | The dot is filled. |
| Unreachable | The dot is hollow and the reason follows it, such as "LM Studio · not running". |
| Entry disabled | The row has no dot and is not probed; the Roles page popups omit it. |
| Used by other apps | The caption ends with " · used by: " and their names. |
| Used by no app | The caption ends after "on this Mac". |
| Extended thinking on | The switch is on and the budget field shows the stored tokens and is enabled. |
| Extended thinking off | The switch is off and the budget field is disabled. |
| Budget out of range | The field returns to the stored value, the panel shows refusal feedback and nothing is written. |
| Never tested | The Status row reads "Not tested". |
| Testing | The Status row reads "Testing…" and the Test button is disabled. |
| Test passed | The Status row reads "✓ reachable · 412 ms · tools ✓ · thinking ✓" (an unknown flag is left out). |
| Test failed | The Status row reads "✗ " and the message, such as "✗ 401 invalid x-api-key". |
| Entry holds no role | The editor's Roles row reads "None". |
| Registry empty | The area beside the list shows "No models yet", the host's message and an "Add Model…" button; the Roles row reads "none assigned". |
## Accessibility

- The secure text row's copy button is labelled "Copy" and its eye button
  "Show" or "Hide" by state; the field, copy and eye buttons follow each
  other in the key-view loop (per the secure text row).
- The "Default Model" row's caret is described as "Choose a model", and its
  name button takes the row's label as its accessibility title element.
- The editor's title carries the accessibility identifier
  `providers.editor.title`; the model picker's caret and name carry
  `ai-model-picker.caret` and `ai-model-picker.name`, the provider
  picker's popup above them `ai-model-picker.provider`, the Test Chat's
  Choose Model button `ai-chat.choose-model`, and the footer's buttons take
  the prefix `providers.add-remove`.
- The popover model chooser is driven from its filter field with up, down,
  Return and Escape.
- With registry options, each status dot carries the accessibility label "Reachable", "Not reachable: <reason>" or "Checking", and a disabled entry's row has none, so the state is never conveyed by the dot's color or fill alone. The Test button is labelled "Test", the Status line is announced when it changes, and the Roles row is a button labelled "Roles: <names>" that selects the Roles row. The Roles page's popups are labelled with their role's display name.
## Conformance Test Vectors

| ID | Requirements | Input | Expected |
|----|-------------|-------|----------|
| ai-providers-panel-001 | providers-panel-subtitle, providers-editor-title | Template with provider "Acme", LLM "Chat", config type "API key" | The subtitle is "Acme - Chat - API key" and the editor title is "Acme, Chat, API key" |
| ai-providers-panel-002 | providers-panel-subtitle, providers-editor-title | Template with provider "Acme", empty LLM, config type "Local" | The subtitle is "Acme - Local" and the editor title is "Acme, Local" |
| ai-providers-panel-003 | providers-editor-default-model-row | Configuration with stored model ""; template default "m1" | The "Default Model" row names "m1"; choosing "m2" writes "m2" to `aiplugin.config.<id>.model` and the row names "m2" |
| ai-providers-panel-004 | providers-editor-no-free-text-model, providers-editor-untitled-connection-group | Open a configuration's editor | No free-text model field is present; the connection group has no title; its first row is "Name" |
| ai-providers-panel-005 | providers-editor-secret-reveal | A configuration with a stored API key "sk-123" | The key field shows six dots (one per character, per the secure text row's `stored-secret-shows-as-dots`) with copy and eye buttons; a non-secret field such as Base URL is a plain text row |
| ai-providers-panel-006 | providers-test-chat-model-only | Open the editor's Test Chat | Only the model row shows; its Choose Model action opens the popover chooser for this configuration |
| ai-providers-panel-007 | providers-panel-add | Add the template with display name "Acme" twice | Two configurations, named "Acme" and "Acme 2"; the first holds the template's seeded field values |
| ai-providers-panel-008 | providers-panel-remove-clears-values | One configuration, named by the selected-configuration-id setting; delete it | The list is empty and the selected-configuration-id setting is "" |
| ai-providers-panel-009 | providers-panel-load-failures | One load failure, then two | The row is titled "1 plugin failed to load", then "2 plugins failed to load" |
| ai-providers-panel-010 | providers-registry-options, providers-models-header | Panel made with no options; then with a registry holding one entry | The first: header "Connections", no Roles row, dot, caption, Thinking, Connection or Roles rows; the second: header "Models", a first row "Roles", and the entry's row after it |
| ai-providers-panel-011 | providers-roles-row | Entries hold `smart`; `smart` and `fast`; `fast` and `local`; none | The subtitles read "Default", "Default · Fast", "Fast · Local" (the union, in catalog order) and "none assigned" |
| ai-providers-panel-012 | providers-roles-page | Entry A holds `smart`, B holds nothing, `roleNotes["smart"]` is "Rooster's notifications agent uses this one."; open the Roles page; choose B in `fast`'s popup | Four rows named Default, Fast, Local, Embedding; Default's popup shows A and its summary is followed by the note; B is enabled in every popup; `assignRole("fast", to: B)` is called and the subtitle then reads "Default · Fast" |
| ai-providers-panel-013 | providers-roles-page | `embedding` held by no entry and never resolved | Its row reads "Not assigned. Nothing uses it yet." and its popup shows "None"; choosing None for `smart` calls `assignRole("smart", to: nil)` |
| ai-providers-panel-014 | providers-roles-page | An entry holds the role `cheap` | A fifth row named "cheap" follows the four catalog rows |
| ai-providers-panel-015 | providers-status-dots | Three entries: reachable, unreachable ("LM Studio · not running"), disabled; open the panel, then change an entry | Dots: filled, hollow with "LM Studio · not running", none; a grey hollow dot shows on each enabled row until its probe returns; after the change both enabled entries are probed again; the disabled entry is never probed |
| ai-providers-panel-016 | providers-status-dots | A probe for row R returns after R was removed, and an older probe returns after a newer one | Both results are ignored |
| ai-providers-panel-017 | providers-shared-caption | Entry consumed by "Rooster" and "Stenographer"; then one with no consumers | "Shared with every Agentic Developer app on this Mac · used by: Rooster, Stenographer"; then "Shared with every Agentic Developer app on this Mac" |
| ai-providers-panel-018 | providers-thinking-group | An entry with no budget: turn the switch on, then off; then type 500, then 64001, then 2048 | On writes 8000 and enables the field; off writes none and disables it; 500 and 64001 are refused, the field shows the stored value again and nothing is written; 2048 is stored |
| ai-providers-panel-019 | providers-connection-group | An entry never tested; then one whose stored status is ok, 412 ms, tools and thinking supported; then ok with tools unknown; then failed "401 invalid x-api-key" | "Not tested"; "✓ reachable · 412 ms · tools ✓ · thinking ✓"; "✓ reachable · 412 ms · thinking ✓"; "✗ 401 invalid x-api-key" |
| ai-providers-panel-020 | providers-connection-group | Press Test on an entry | The row reads "Testing…" and the button is disabled until `test(_:)` returns; the row then shows that result and reopening the editor shows the same line |
| ai-providers-panel-021 | providers-editor-roles-row | An entry holding `fast` and `smart`, then one holding none; click the row | "Default, Fast", then "None"; clicking selects the list's Roles row |
| ai-providers-panel-022 | providers-empty-state | A registry with no entries, `emptyMessage` "Add one so the agents on this Mac can talk to it."; press Add Model… and choose a template | The area shows "No models yet", the message and "Add Model…"; the Roles subtitle is "none assigned"; the add flow runs as the + button does and the new entry's editor replaces the empty state |
| ai-providers-panel-023 | providers-backing-configurations | A registry with entries B, A; add a configuration "C" through the backing; rename A; remove B | `configurations` follow `list()` order (A, B); "C" is created enabled with the host's origin; the rename changes A's configuration name; B is removed from the registry |
| ai-providers-panel-024 | providers-backing-fields | An entry with field `baseURL` and secret `apiKey`; read both; clear the secret; make the secret store throw on read | `baseURL` reads from `fields`; the secret reads from the secret set and `hasStoredSecret` is true; after clearing it is false and the set lacks the key; `secretIsUnreadable` is true while the read throws |
| ai-providers-panel-025 | providers-backing-selection, providers-backing-changes | Select a configuration in two apps with different defaults; change one entry's model, then add an entry, then change the registry from another process | Each app's selection is its own under `models_panel_selected_id`; the changes arrive as `.values(id)`, `.configurations` and `.unknown` respectively |
| ai-providers-panel-026 | providers-backing-install-order | A host with older configurations and an empty registry; import, then install the backing | The panel lists the imported entries on first open and never shows the empty state for the entries waiting to be imported |
## Edge Cases

- A configuration whose template no longer resolves (the plugin was removed
  or the template renamed): the editor shows the Name row only and is titled
  with the configuration's name; deleting it still clears its stored key
  through the plugin's shared fields (**providers-panel-remove-clears-values**).
- A rename to empty or whitespace-only text: ignored; the stored name stays
  (**providers-panel-rename**).
- A rename to a name another configuration already has: the name is made
  unique (**providers-panel-rename**).
- The Test Chat chooses a model: it writes the same model setting the
  "Default Model" row shows, and the row refreshes
  (**providers-editor-default-model-row**).
- The − button pressed with nothing selected: the panel refuses with the
  platform's refusal feedback and asks nothing
  (**providers-panel-remove-confirm**).
- The deleted configuration was the first row: selection moves to the new
  first row; when it was the last configuration, nothing is selected and −
  is disabled.
- With registry options, a role held by two entries (set by another tool or process): the Roles page shows the first enabled holder in list order, and the next `assignRole` leaves only the chosen entry holding it (**providers-roles-page**).
- The only holder of a role is disabled: the role's popup shows "None" because disabled entries are not offered, and the Roles row's subtitle still lists the role until the entry stops holding it (**providers-roles-row**).
- A probe or test finishes after the entry was removed: the result is ignored (**providers-status-dots**).
- A Test pressed twice: the button is disabled while a test runs, so the registry sees one call (**providers-connection-group**).
- Another app changes the registry while the panel is open: the list, the Roles row, the dots, the caption and the Roles page refresh from the registry's change stream, and an editor's in-progress text edits survive (**providers-panel-keeps-panels**).
- The Thinking budget typed as text that is not a whole number: treated as out of range, refused and restored (**providers-thinking-group**).
- The last entry is removed in registry mode: the empty state replaces the editor and the Roles subtitle reads "none assigned" (**providers-empty-state**).
## Configuration

| Option | Type | Default | Description |
|--------|------|---------|-------------|
| Plugin manager | plugin manager | — (required) | Supplies the available templates, each template's fields and the plugin load failures. |
| `"aiplugin.configurations"` | list of provider configurations (settings key) | `[]` | The configurations the panel lists, adds to, renames and removes from (owned by the plugin runtime). |
| Per-configuration field and model settings | text settings | the template's defaults | What each editor row reads and writes, through the plugin runtime's configuration store. |
| Registry options | `ModelRegistryPanelOptions` (optional) | none | `registry` (the model registry), `roleNotes` (role id to an extra line on the Roles page) and `emptyMessage` (the empty state's body). With none the panel is unchanged (`providers-registry-options`). |
| `models_panel_selected_id` | text setting in the host's defaults | `""` | The selected configuration in registry mode; per app, not per machine (`providers-backing-selection`). |
## Deep Linking

Not applicable: the panel has no route of its own. A host can select a
configuration by name programmatically (for scripting and UI tests), but no
URL addresses it.
## Localization

The panel routes none of its user-facing strings through a localization
mechanism; they are hardcoded English literals:

| String Key | Default (en) | Context |
|-----------|-------------|---------|
| (none — hardcoded literal) | `AI Connections` | The panel's title |
| (none — hardcoded literal) | `Connections` | The sidebar's heading |
| (none — hardcoded literal) | `Add a provider` / `Remove the selected provider` | The footer buttons' tooltips |
| (none — hardcoded literal) | `Delete “<name>”?` | The delete confirmation's message |
| (none — hardcoded literal) | `This removes the configuration and its stored settings, including any API key.` | The delete confirmation's explanation |
| (none — hardcoded literal) | `Delete` / `Cancel` | The delete confirmation's buttons |
| (none — hardcoded literal) | `1 plugin failed to load` / `<n> plugins failed to load` | The load-failures row's title |
| (none — hardcoded literal) | `Name` | The editor's name row label |
| (none — hardcoded literal) | `Default Model` | The editor's default model row label |
| (none — hardcoded literal) | `<provider> - <LLM> - <config type>` | A configuration panel's subtitle; the separator is a literal |
| (none — hardcoded literal) | `<provider>, <LLM>, <config type>` | The configuration editor's title; the `, ` separator is a literal |
| (none — hardcoded literal) | `Choose Model…` | The Test Chat's button that opens the popover model chooser |
| (none — hardcoded literal) | `Test Chat` | The caption over the Test Chat card under a configuration's editor |
| (none — hardcoded literal) | `Models` | The sidebar's heading in registry mode |
| (none — hardcoded literal) | `Roles` / `none assigned` | The Roles row's title and its subtitle with no role held |
| (none — hardcoded literal) | `Agents ask for a role, not a model. Changing a role here changes it for every app on this Mac.` | The Roles page's heading |
| (none — hardcoded literal) | `Default` / `Fast` / `Local` / `Embedding` and their summaries | The role catalog's names and summaries (owned by the model registry) |
| (none — hardcoded literal) | `Not assigned. Nothing uses it yet.` / `None` | An unassigned, unused role's summary; a role popup's empty choice |
| (none — hardcoded literal) | `Shared with every Agentic Developer app on this Mac` / ` · used by: <names>` | The editor's caption |
| (none — hardcoded literal) | `Thinking` / `Extended thinking` / `Thinking budget` / `Most tokens the model may spend thinking on one turn.` | The Thinking group |
| (none — hardcoded literal) | `Connection` / `Status` / `Test` / `Testing…` / `Not tested` | The Connection group |
| (none — hardcoded literal) | `✓ reachable · <n> ms · tools ✓ · thinking ✓` / `✗ <message>` | The Status line |
| (none — hardcoded literal) | `Reachable` / `Not reachable: <reason>` / `Checking` | A status dot's accessibility label |
| (none — hardcoded literal) | `No models yet` / `Add Model…` | The empty state |
## Accessibility Options

Not applicable: the panel responds to no display accommodation (Reduce
Motion, Increase Contrast, Differentiate Without Color) in its own code.
## Feature Flags

Not applicable: no flag gates the panel.
## Analytics

Not applicable: the panel records no analytics or telemetry event.
## Privacy

- **Data collected**: The field values a person types into a configuration,
  including API keys.
- **Storage**: None of the panel's own. Every value is written through the
  plugin runtime's configuration store, which keeps secret fields in secure
  storage (see the plugin runtime's Privacy).
- **Transmission**: The panel sends nothing itself. The Test Chat sends the
  person's messages to the configured provider, and the model chooser
  fetches the provider's model list with the configuration's key.
- **Retention**: Values persist until the configuration is deleted;
  deleting it clears its stored field values, secrets included, and its
  stored model (**providers-panel-remove-clears-values**).
- **Security-violation handling**: Not applicable: the panel has no
  detection surface.
- **Registry mode**: Configurations, fields, models and roles are written to the shared model registry, whose file every Agentic Developer app on this Mac reads; secrets stay in the shared Keychain group, never in the file (see the model registry's Privacy). The caption tells the person this. The status dots call the provider's model-list endpoint with the entry's key and send no tokens; Test sends the test prompt to the provider. The registry stores the last test result and the names of the apps that used an entry, and deletes them with the entry. The selected configuration is kept only in the host's own defaults.
## Logging

Not applicable: the panel logs nothing of its own; plugin load failures are
shown in the panel rather than logged by it.
## Platform Notes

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
## Reference Implementations

| Platform | Location | Conformance |
|----------|----------|-------------|
| apple | `packages/apple/AgenticDeveloperHubSDK/macOS/Features/AIPlugins/Settings/LLMProvidersView.swift` | confirmed (1.0.1) |
| apple | `packages/apple/AgenticDeveloperHubSDK/macOS/Features/AIPlugins/Settings/LLMProvidersListViewModel.swift` | confirmed (1.0.1) |
| apple | `packages/apple/AgenticDeveloperHubSDK/macOS/Features/AIPlugins/Settings/AISettingsViewPanelController.swift` | confirmed (1.0.1) |
| apple | `packages/apple/AgenticDeveloperHubSDK/macOS/Features/AIPlugins/Settings/PluginLoadFailuresPanel.swift` | confirmed (1.0.1) |
| apple | `packages/apple/AgenticDeveloperHubSDK/Agents/Providers/ModelRegistryAIProviderConfigBacking.swift` | planned |

## Design Decisions

- **Decision**: Reuse each configuration's editor across an add or a remove
  instead of rebuilding every page.
  **Rationale**: Rebuilding would discard the in-progress edits of
  configurations the change never touched.
  **Approved**: pending
- **Decision**: Registry mode is an opt-in option set, not a second panel.
  **Rationale**: Hosts that keep their configurations in their own settings keep today's panel unchanged; a host that shares the registry gets Roles, status, thinking and tests from the same list, editor and add flow, so the two modes cannot drift apart.
  **Approved**: pending
- **Decision**: The panel reads the registry through a configuration backing, not directly.
  **Rationale**: The list model and editor already read and write through the configuration store's backing, so a registry-backed backing gives them the registry's entries, secrets and change stream with no change to their add, rename, remove and secret handling; only the new rows talk to the registry's own API.
  **Approved**: pending
- **Decision**: Status dots use `reachability`, never `test`.
  **Rationale**: Every enabled row is probed on each registry change; a model round trip per row would cost tokens. Listing models proves the connection at no cost, and the last real test result stays in the Status line.
  **Approved**: pending
- **Decision**: A role has one entry on the Roles page, and choosing one moves the role.
  **Rationale**: Agents ask for a role and the registry takes the first enabled holder; showing and setting one holder makes that unambiguous (`assignRole` clears the others).
  **Approved**: pending
- **Decision**: When a configuration's template no longer resolves, clear
  its stored values through the plugin's shared field list.
  **Rationale**: The delete confirmation promises to remove "any API key";
  without the fallback, a configuration whose plugin was removed or whose
  template was renamed would leave its key in secure storage.
  **Approved**: pending
## Compliance

| Check | Status | Category |
|-------|--------|----------|
| must-fully-support-screen-readers ([adc.guideline.implementing.accessibility.accessibility](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/3d970d6a-2d71-48f3-9f84-69c1d823d6e8)) | passed | Accessibility |
| must-support-keyboard-and-switch-control ([adc.guideline.implementing.accessibility.accessibility](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/3d970d6a-2d71-48f3-9f84-69c1d823d6e8)) | passed | Accessibility |
| should-separate-ui-logic-and-data ([adc.principle.separation-of-concerns](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/1357be12-5a58-4143-a570-849c114770c5)) | passed | Best Practices |
| must-unit-test-business-logic ([adc.guideline.implementing.testing.testing](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/42220186-4305-45cd-8e7d-a8d1172b6fbd)) | partial | Best Practices |
| must-use-platform-secure-storage ([adc.guideline.implementing.security.secure-storage](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/926dff1a-dc12-46a4-b8c1-bdedbc142afd)) | passed | Security |
| must-make-user-facing-strings-localizable ([adc.guideline.implementing.internationalization.localization](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/57cbdb9d-4cf7-4a39-bdd8-99d28be983ca)) | failed | Internationalization |

must-fully-support-screen-readers passes because the panel's icon-only controls carry
labels: the secure text row's copy button reads "Copy" and its eye button
"Show" or "Hide", the model picker's caret is described as "Choose a model",
and its name button takes the row's label as its title element.
must-support-keyboard-and-switch-control passes because every control in the editor and the Test
Chat is a standard field or button, the secure text row chains its field to
the copy and eye buttons in the key-view loop, and the popover model chooser
is driven from its filter field by up, down, Return and Escape.
should-separate-ui-logic-and-data passes because the panel reaches configuration
storage only through the plugin runtime's configuration store and the
provider-configurations setting. must-unit-test-business-logic is partial: vectors
001–005 and 007–009 trace to `ProviderEditorTests`,
`LLMProvidersListViewModelTests` and `PluginLoadFailuresPanelTests`, while
the Test Chat (006), the delete confirmation and rename have no tests.
must-use-platform-secure-storage passes because secret fields are written through the
configuration store's secure settings and cleared on delete.
must-make-user-facing-strings-localizable fails because the strings under Localization are
English literals.
## Change History

| Version | Date | Author | Summary |
|---------|------|--------|---------|
| 1.1.2 | 2027-01-01 | Mike Fullerton | Compliance cites guideline rules in place of the retired compliance checks |
| 1.1.1 | 2026-12-08 | Mike Fullerton | Add, rename and remove go through AIProviderConfigEditing, shared with AI provider scripting; the plugins coordinator contributes the AI provider element (applescript-read-write phase 5) |
| 1.1.0 | 2026-12-06 | Mike Fullerton | Registry mode: ModelRegistryPanelOptions, Models header, Roles row and page, status dots, shared-with caption, Thinking and Connection groups, editor Roles row, empty state, the ModelRegistryAIProviderConfigBacking requirements, and selectConfiguration(id:) |
| 1.0.1 | 2026-11-20 | Mike Fullerton | The default model row rebuilds its chooser context when a connection field changes. |
| 1.0.0 | 2026-11-19 | Mike Fullerton | Initial creation: the AI Providers panel, moved out of the plugin runtime, with its list, add, rename and remove behavior |
