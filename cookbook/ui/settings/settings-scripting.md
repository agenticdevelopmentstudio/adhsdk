---
id: 1fc1e0a7-97e8-4d94-b834-10fa750e1f21
title: "Settings Scripting"
type: ingredient
version: 1.1.0
status: review
language: en
created: 2026-12-09
modified: 2026-12-13
author: Mike Fullerton
copyright: 2026 Mike Fullerton
license: MIT
summary: "The settings and theme scripting elements, read and write: every setting the settings window's panels show as a `setting` with a read-write value, privacy and secure settings refused by name, `settings visible`, color themes that can be made, duplicated, renamed and deleted, and the application's read-write `current theme`."
platforms:
  - swift
  - macos
tags:
  - settings
  - themes
  - scripting
  - cocoa-scripting
  - applescript
depends-on:
  - 7cac2263-94fe-47ec-ab1d-6cf5a12baf14
  - 0e35ddf2-3e87-4a5a-9fd9-24bafc7325b6
related:
  - 18c72391-603b-4980-acbe-37634ee684eb
  - 64c9047d-53a2-4912-8817-2f35372e505f
references:
  - packages/apple/AgenticDeveloperHubSDK/macOS/SystemIntegration/ComposableSettingsWindow/Scripting/SettingsScriptingCatalog.swift (adhsdk)
  - packages/apple/AgenticDeveloperHubSDK/macOS/SystemIntegration/ComposableSettingsWindow/Scripting/SettingsScripting.swift (adhsdk)
  - packages/apple/AgenticDeveloperHubSDK/macOS/SystemIntegration/ComposableSettingsWindow/Scripting/AppCoordinator.sdef-fragment (adhsdk)
  - packages/apple/AgenticDeveloperHubSDK/macOS/SystemIntegration/Appearance/AppearanceManager.swift (adhsdk)
  - packages/apple/AgenticDeveloperHubSDK/macOS/Features/CommandLineTool/CommandLineToolFeature.swift (adhsdk)
  - packages/apple/AgenticDeveloperHubSDK/macOS/Features/AppUpdates/AppUpdatesFeature.swift (adhsdk)
  - packages/apple/AgenticDeveloperHubSDK/macOS/Features/Extensions/Scripting/ExtensionsScripting.swift (adhsdk)
---
# Settings Scripting
## Overview
Every setting a settings window panel shows becomes a `setting` a script can
read and set by its key (`setting "terminal_font_size"`), apart from the
privacy and secure settings, which are refused by name. `settings visible`
shows and hides the settings window. Color themes are `theme` elements: a
script can make one, duplicate one, rename and delete its own, and read or
set the application's `current theme`. Beside them sit the appearance
properties (`appearance mode`, `text size`, `tab positions`), the
command-line tool's state with `install command line tool` and
`uninstall command line tool`, the updater's `installs updates
automatically` and `check for updates`, the Kitchen's VSC extensions and
ADTerminal's `terminal visible`. None of it brings the app forward.
## Behavioral Requirements
The names below (`setting`, `settings`, `value`, `default value`,
`choices`, `settings visible`, `theme`, `themes`, `built in`, `imported`,
`current theme`) are the AppleScript dictionary vocabulary this surface
implements, its external interface.

- **catalog-from-panels**: the `setting` elements MUST be the settings the app's scriptable settings panels read when built, learned by building each once with the settings store's read observer, so a setting a panel shows needs no registration of its own.
- **panel-names-unread-settings**: a panel that shows a setting without reading it from the store while the catalog builds it (one read in `init` before its view loads, one read through the cached `UserSetting` mirror, or a provider picker whose shared model setting is read only once a configured provider is selected) MUST record that setting itself while the catalog captures, so every setting a panel shows is a `setting` element.
- **plain-values**: a setting whose value is a boolean, number, text or a list of those MUST read as that, and an enum as its raw value with its raw values as `choices`.
- **json-values**: a setting whose value is not plain (a record, or a list holding a record or a list) MUST read as its whole JSON text and MUST be set from JSON text, rather than being left out of the catalog.
- **write-through-store**: setting `value` MUST write through the shared settings store, so every observer, the panel's row included, sees it as it sees the panel's own change; a value of the wrong type MUST fail naming the setting and, for an enum, the values it takes.
- **privacy-refused-by-name**: an `isSecure` setting and every setting the privacy policy names or whose key has a privacy prefix MUST NOT be among `every setting`, and reading or setting one by name MUST fail with `NSOperationNotSupportedForKeyScriptError` naming it; a privacy panel MUST never be built for the catalog.
- **settings-visible**: `settings visible` MUST show the settings window quietly when set true and close it when set false.
- **themes**: the `theme` elements MUST be the built-in, imported and custom themes the Theme panel lists, by id, findable by name.
- **theme-make-duplicate**: `make new theme` MUST add a custom theme copied from the current one, named as given; `duplicate` MUST make an editable copy of any theme.
- **theme-locks**: renaming a built-in or imported theme or deleting a built-in theme MUST fail; a custom theme MUST be renamable and deletable.
- **current-theme**: `current theme` MUST read as the theme in use and MUST accept a theme object (a bare name is coerced by AppleScript to the property's type first and refused there).
- **test-home-defaults**: under `APP_TEST_HOME` the settings MUST be kept in a defaults domain of the test home's own, so a script never writes the owner's settings.
- **never-foreground**: no read, write or command of this surface MUST bring the app forward or make it active.
## Appearance
Not applicable: this surface renders nothing. The settings window and its panels keep their own appearance.
## States
Not applicable: a scripting surface. The one state it reports, `settings visible`, is covered under Behavioral Requirements (**settings-visible**).
## Accessibility
Not applicable: this surface renders nothing. The settings window and its panels keep their own accessibility elements.
## Conformance Test Vectors
| ID | Requirements | Input | Expected |
|----|--------------|-------|----------|
| settings-scripting-001 | catalog-from-panels | `name of every setting` | Every key the panels show, privacy ones absent. |
| settings-scripting-002 | write-through-store | `set value of setting "terminal_font_size" to 15` | The Terminal panel shows 15; reading it back answers 15. |
| settings-scripting-003 | plain-values | Set an enum setting to a value not in its `choices` | Fails naming the setting and its values. |
| settings-scripting-004 | privacy-refused-by-name | `value of setting "browser.agent_privacy.enabled"` | `-1708`-class refusal (`NSOperationNotSupportedForKeyScriptError`) naming the setting. |
| settings-scripting-005 | settings-visible | `set settings visible to true`, then false | The window opens without activating the app, then closes. |
| settings-scripting-006 | theme-make-duplicate | `make new theme with properties {name:"T"}` | A custom theme T appears in the Theme panel. |
| settings-scripting-007 | theme-locks | `delete theme "Dracula"` | Fails; the theme stays. |
| settings-scripting-008 | current-theme | `set current theme to theme "T"` | The app recolors with T; `name of current theme` is "T". |
| settings-scripting-009 | test-home-defaults | Any write under `APP_TEST_HOME` | The owner's defaults domain is unchanged. |
| settings-scripting-010 | json-values | `value of setting "key_commands.bindings"`, then set it back to that text | JSON text; setting it back leaves the Key Commands panel unchanged. |
| settings-scripting-011 | panel-names-unread-settings | `exists setting "stenographer_summaries_model"` with no provider selected | true, and its value reads and sets. |
## Edge Cases
- A setting a panel reads only when a row is expanded or a mode is on is still learned, since the catalog builds each panel whole.
- A setting the policy refuses that no panel shows is still refused by name, not answered as missing.
- Text given for a number or boolean setting is read as the JSON it spells (`"15"`, `"true"`).
## Configuration
| Option | Type | Default | Description |
|--------|------|---------|-------------|
| `SettingsScriptingPolicy.privateNames` | [String] | the privacy keys | Settings refused by exact key. |
| `SettingsScriptingPolicy.privatePrefixes` | [String] | the privacy families | Settings refused by key prefix. |
| `UnscriptableSettingsPanel` | protocol | — | Marks a panel the catalog never builds. |
## Deep Linking
Not applicable.
## Localization
Not applicable: dictionary terms are not localized.
## Accessibility Options
Not applicable.
## Feature Flags
Not applicable.
## Analytics
Not applicable.
## Privacy
Privacy settings, `isSecure` settings, the Secrets and permissions panels,
the hub accounts and the Coding Partner's permissions are never readable or
writable from a script; naming one is refused. Nothing here makes a network
transmission, except `check for updates`, which asks the app's update feed.
## Logging
| Event | Level | Message |
|-------|-------|---------|
| (none) | — | This surface emits no log messages; its failures are script errors. |
## Platform Notes
- **AppKit**: Cocoa Scripting, through the shared scripting router's element
  collection, with settings and themes as `NSObject` wrappers whose
  `objectSpecifier` is a unique-id specifier on the application. The catalog
  is filled by `SettingsStore.readObserver` while it builds the panels with
  `capture`.
## Reference Implementations

| Platform | Location | Conformance |
|----------|----------|-------------|
| macos | `packages/apple/AgenticDeveloperHubSDK/macOS/Features/Extensions/Scripting/ExtensionsCoordinator.sdef-fragment` | unverified |
| macos | `packages/apple/AgenticDeveloperHubSDK/macOS/Features/Extensions/Scripting/ExtensionsScripting.swift` | unverified |
| macos | `packages/apple/AgenticDeveloperHubSDK/macOS/SystemIntegration/Appearance/Scripting/AppearanceManager.sdef-fragment` | unverified |
| macos | `packages/apple/AgenticDeveloperHubSDK/macOS/SystemIntegration/ComposableSettingsWindow/Scripting/AppCoordinator.sdef-fragment` | unverified |
| macos | `packages/apple/AgenticDeveloperHubSDK/macOS/SystemIntegration/ComposableSettingsWindow/Scripting/SettingsScripting.swift` | unverified |
| macos | `packages/apple/AgenticDeveloperHubSDK/macOS/SystemIntegration/ComposableSettingsWindow/Scripting/SettingsScriptingCatalog.swift` | unverified |
| macos | `packages/apple/AgenticDeveloperHubSDK/macOS/UI/ViewControllers/MultiTabbedViewController/Scripting/TabPositionMenuFeature.sdef-fragment` | unverified |
| macos | `packages/apple/AgenticDeveloperHubSDK/macOS/Features/AppUpdates/Scripting/AppUpdatesFeature.sdef-fragment` | unverified |
| macos | `packages/apple/AgenticDeveloperHubSDK/macOS/Features/CommandLineTool/Scripting/CommandLineToolFeature.sdef-fragment` | unverified |
| macos | `packages/apple/AgenticDeveloperHubSDK/macOS/Features/AppData/TestHomeSettings.swift` | unverified |

## Design Decisions
- **Learn the settings by building the panels.** Panels name their settings
  in many shapes (view models, closures over a store, font pairs); hearing
  their reads covers every shape without a second registration to keep in step.
- **Refuse by name, never hide by name.** A privacy setting a script names
  answers a refusal, so a script learns it is private rather than missing.
- **Themes keep the Theme panel's locks**, so a script can do no more than a
  person at the panel can.
## Compliance
Separation of concerns passes: the catalog owns discovery, the settings
store owns values and the theme store owns themes. Error handling passes:
every refusal is a script error with a number and a sentence.
## Change History
| Version | Date | Author | Summary |
|---------|------|--------|---------|
| 1.1.0 | 2026-12-13 | Mike Fullerton | Record and list-of-record settings read and set as JSON text; panels name the settings they show without reading them while the catalog builds (Excluded files, Projects, Key Commands, the provider picker's model). |
| 1.0.0 | 2026-12-09 | Mike Fullerton | First version (applescript-read-write phase 9): settings and themes read and write. |
