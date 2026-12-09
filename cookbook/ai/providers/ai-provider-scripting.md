---
id: fb5986ef-a077-4f78-9206-135aa27e012f
title: "AI Provider Scripting"
type: ingredient
version: 1.1.0
status: review
language: en
created: 2026-12-08
modified: 2026-12-08
author: Mike Fullerton
copyright: 2026 Mike Fullerton
license: MIT
summary: "The AI provider scripting element, read and write: listing the configurations of Settings > AI Providers, reading and setting a provider's name and model and its non-secret field values, refusing its secret fields by name, and making a provider from a template and deleting one."
platforms:
  - swift
  - macos
tags:
  - ai
  - providers
  - scripting
  - cocoa-scripting
  - applescript
depends-on:
  - a8054368-9885-4b83-90cf-5029728ab397
  - d3863175-a089-426d-982c-d489965593ac
related:
  - 18c72391-603b-4980-acbe-37634ee684eb
references:
  - packages/apple/AgenticDeveloperHubSDK/macOS/Features/AIPlugins/AIPluginsCoordinator.swift (adhsdk)
  - packages/apple/AgenticDeveloperHubSDK/macOS/Features/AIPlugins/AIProviderConfigEditing.swift (adhsdk)
  - packages/apple/AgenticDeveloperHubSDK/macOS/Features/AIPlugins/AIProviderStorage.swift (adhsdk)
  - packages/apple/AgenticDeveloperHubSDK/Agents/Providers/FileAIProviderConfigBacking.swift (adhsdk)
  - packages/apple/AgenticDeveloperHubSDK/macOS/Features/AIPlugins/Scripting/AIProviderScripting.swift (adhsdk)
  - packages/apple/AgenticDeveloperHubSDK/macOS/Features/AIPlugins/Scripting/ScriptableAIProvider.swift (adhsdk)
  - packages/apple/AgenticDeveloperHubSDK/macOS/Features/AIPlugins/Scripting/AIPluginsCoordinator.sdef-fragment (adhsdk)
  - packages/apple/AgenticDeveloperHubSDK/macOS/Features/AIPlugins/Settings/LLMProvidersListViewModel.swift (adhsdk)
---

# AI Provider Scripting
## Overview

The `AI provider` element of the shared scripting dictionary. An AI provider is
one configuration of Settings > AI Providers: a name, the plugin and template
it was made from, the model its chats use and its fields (an endpoint, an API
key, …). A script can list the providers, read and set a provider's name and
model, read a field's label and whether it is secret, read and set a
non-secret field's value, make a provider from one of the application's `AI
provider templates` and delete one. A secret field's value is never read or
written by a script.
## Behavioral Requirements

The names below (`AI provider`, `aiProviders`, `provider field`,
`providerFields`, `AI provider templates`, `name`, `plugin`, `template`,
`model`, `label`, `secret`, `value`) are the AppleScript dictionary
vocabulary this surface implements, its external interface.

- **owner**: the `AI provider` element and `AI provider templates` MUST be registered by the app's AI plugins coordinator, so an app without AI plugins answers none.
- **one-per-configuration**: the application's AI providers MUST be the installed backing's configurations, in their settings order, read again on every request, and a provider MUST be found by its id.
- **same-editing-as-settings**: make, delete and rename MUST go through the one editing type the AI Providers settings list uses, so a scripted provider is seeded, named and cleared exactly as one added in Settings is.
- **templates**: `AI provider templates` MUST list every available template as `<plugin identifier>/<template id>`.
- **make-from-template**: `make new AI provider with properties {template:T}` MUST add a configuration of T, where T is a listed reference, a template id or a display name; an unknown or ambiguous T MUST be refused with `errAEEventFailed` listing the templates; an optional `name` and `model` MUST be applied, and a refused model MUST leave no provider behind.
- **template-make-only**: setting `template` of an existing provider to another value MUST fail with `NSOperationNotSupportedForKeyScriptError`.
- **name**: setting `name` MUST rename the provider, trimmed and made unique among the others; an empty name MUST be refused; the same name MUST change nothing.
- **model-checked**: setting `model` MUST accept an id, an alias the provider's list resolves, or a display name ignoring case, store the resolved id, and change nothing when it is already the model; a model the list does not have MUST be refused with `errAEEventFailed` naming the models; a provider with no list MUST accept the model as typed.
- **fields**: a provider's fields MUST be the ones Settings shows for it, each with its key as `name` and `id`, its `label` and `secret`.
- **secret-refused**: reading or writing `value` of a secret field MUST fail with `NSOperationNotSupportedForKeyScriptError` and a message naming the field, and MUST NOT read or change the Keychain.
- **field-value**: setting a non-secret field's `value` MUST store it as Settings does; the same value MUST change nothing.
- **delete-clears**: `delete` MUST remove the provider and its stored fields, secrets and model, and clear the selected provider when it was this one.
- **test-home-isolated**: under a scratch home (`APP_TEST_HOME`) every provider configuration, field value, secret, model and the first-run seeding flag MUST be kept inside that home (`<home>/Library/Application Support/<Name>/AIProviders.json`), and nothing this surface or Settings does there MUST read or write the app's real defaults domain or Keychain; outside a scratch home the storage MUST be unchanged.
- **never-foreground**: no read, write or command of this surface MUST bring the app forward or make it active.
- **main-actor**: every read, write and command MUST run on the main actor.
## Appearance
Not applicable: a scripting surface, not a visual component.
## States
Not applicable: a scripting surface with no states of its own.
## Accessibility
Not applicable: this surface renders nothing. The windows it drives keep their own accessibility elements.
## Conformance Test Vectors

| ID | Requirements | Input | Expected |
|----|--------------|-------|----------|
| ai-provider-scripting-001 | one-per-configuration | `name of every AI provider` | The names Settings > AI Providers lists, in order. |
| ai-provider-scripting-002 | templates | `AI provider templates` | Every available template as `<plugin>/<template id>`. |
| ai-provider-scripting-003 | secret-refused | `value of provider field "apiKey" of AI provider 1`, a secret field | `NSOperationNotSupportedForKeyScriptError`, naming `apiKey`. |
| ai-provider-scripting-004 | model-checked | Set `model of AI provider 1` to "no-such-model" | `errAEEventFailed`, naming the provider's models; the model is unchanged. |
| ai-provider-scripting-005 | make-from-template, delete-clears | `make new AI provider with properties {template:T}`, then `delete` it | A provider named after T appears in Settings, then goes with its stored values. |
| ai-provider-scripting-006 | template-make-only | Set `template of AI provider 1` to another template | `NSOperationNotSupportedForKeyScriptError`. |
| ai-provider-scripting-007 | test-home-isolated | Under `APP_TEST_HOME`, make, edit and delete a provider | The scratch home's `AIProviders.json` changes; the app's real defaults domain and Keychain do not. |
## Edge Cases

- A provider whose plugin is no longer installed is still listed; its model reads empty, its fields are the plugin's shared list or none, and setting its model is refused naming the missing plugin.
- A name another provider already has gets " 2", " 3", … as Settings does.
- Under a test home (`APP_TEST_HOME`) the providers are the scratch home's own file, so a rehearsal that makes, edits or deletes providers leaves the real ones alone; the retired per-plugin settings are not migrated there, and the default provider is seeded once into the file.
- A scratch home's provider file that does not decode is moved aside (`AIProviders.json.unreadable-<stamp>`) and the providers start empty.
## Configuration

| Option | Type | Default | Description |
|--------|------|---------|-------------|
| `AIProviderConfigStore.backing` | provider backing | the user-settings backing | Where the configurations and their values are kept; the registry backing when the host installs it. |
| `AIProviderStorage` | `.appSettings` or `.file(URL)` | `.forLaunch()`: `.appSettings`, or `.file(<APP_TEST_HOME>/Library/Application Support/<Name>/AIProviders.json)` under a scratch home | Passed to the AI plugins coordinator when the app composes it; `.file` installs `FileAIProviderConfigBacking`, which keeps everything, secrets included, in that one file. |
## Deep Linking
Not applicable: no URL reaches this surface.
## Localization
Not applicable: the error strings are script errors, read by a script's author, not the app's user interface.
## Accessibility Options
Not applicable: this surface renders nothing.
## Feature Flags
Not applicable: no flag gates it; every build and channel answers.
## Analytics
Not applicable: this surface makes no analytics call.
## Privacy

A script reads the provider names, models and non-secret settings the user can
see in Settings. Secret fields (API keys and tokens, kept in the Keychain) are
refused on read and write, so no script can take a credential out of the app
or put one in. Nothing is transmitted. Under a scratch home (`APP_TEST_HOME`) the providers, secrets included, are a file in that home, so a rehearsal never sees or changes the user's keys.
## Logging

| Event | Level | Message |
|-------|-------|---------|
| (none) | — | This surface emits no log messages; its failures are script errors. |
## Platform Notes

- **AppKit**: Cocoa Scripting, through the shared scripting router's element
  collection. Providers and fields are `NSObject` wrappers holding the
  configuration id and the field, reading the backing on every request; a
  field's specifier is a unique-id specifier on its provider's. The field's
  `value` is set by key-value coding on the wrapper, which reports its own
  refusals through the current script command.
## Design Decisions

- **Secrets are refused, not masked.** Answering an empty string or bullets
  would let a script believe it read or cleared a key; a refusal names the
  field and says why.
- **One editing type for Settings and scripts** (`AIProviderConfigEditing`),
  so adding, renaming and removing cannot drift between the two.
- **A scratch home keeps its own providers** in one JSON file, secrets included, rather than a defaults suite and the Keychain: the real defaults domain and Keychain follow no test home, and a scratch file holding a test key is safer than a rehearsal editing the user's. The choice is made once, when the app composes its AI plugins coordinator (`AIProviderStorage.forLaunch()`), and every reader goes through the one installed backing.
- **The template is make-only**: a provider's stored fields and model belong
  to its template, so another template is another provider.
## Compliance

Separation of concerns passes: the plugins coordinator owns the element, the
shared editing type owns the changes, and the store owns persistence. Error
handling passes: every refusal is a script error with a number and a
sentence. Unit-test coverage is pending the Test phase.
## Change History

| Version | Date | Author | Summary |
|---------|------|--------|---------|
| 1.1.0 | 2026-12-08 | Mike Fullerton | AI providers follow APP_TEST_HOME: under a scratch home they are one file in its support folder, secrets included, never the real defaults or Keychain (test-home-isolated). |
| 1.0.0 | 2026-12-08 | Mike Fullerton | First version (applescript-read-write phase 5): AI providers read and write, secret fields refused. |
