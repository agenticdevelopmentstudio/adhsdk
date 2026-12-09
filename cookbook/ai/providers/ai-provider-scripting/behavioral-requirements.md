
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
