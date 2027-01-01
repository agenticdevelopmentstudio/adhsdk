
### Storage

- **store-location**: Opening the registry with no explicit store location
  MUST use `~/Library/Application Support/com.agenticdevelopmentstudio.models/models.sqlite`
  (`ModelRegistry.defaultStoreURL`), so every process of the user opens the same file.
- **store-directory-created**: Opening the registry at a store location MUST
  create the location's parent directory, with intermediate directories, when it
  is absent, and MUST throw the file system's error when the directory cannot be created.
- **store-migration**: Opening the registry MUST run the migration `models-v1`,
  which creates the table `model_entries` with columns `id` (text primary key,
  not null), `json` (text, not null) and `updated_at` (real), and then the
  migration `models-v2` (`store-migration-v2`); a registry opened on an
  already-migrated file MUST NOT recreate or alter either migration's tables.
- **entry-row-shape**: The registry MUST store each entry as one row keyed by
  the entry's `id` string, whose `json` column holds the whole `ModelEntry` and
  whose `updated_at` column holds `updatedAt` as seconds since 1970.
- **entry-json-format**: The registry MUST encode an entry's JSON with ISO-8601
  dates, sorted keys and unescaped slashes (`AgentsJSON`), and MUST decode it
  with ISO-8601 dates.
- **entry-no-secret-values**: The stored JSON of an entry MUST NOT contain a
  secret value; it MUST carry only the field names in `secretFields`.

### Data shapes

- **entry-identity**: A `ModelEntry` MUST take its `id` from
  `configuration.id`; the same id names the entry's secrets in the registry's
  own Keychain accounts (`secret-store-keys`).
- **entry-fields**: A `ModelEntry` MUST carry `configuration` (id, name,
  pluginIdentifier, templateId), `fields` (non-secret values such as `baseURL`
  and `authMode`), `model` (optional default model id), `roles`, `enabled`,
  `origin` (optional bundle id of the importing app), `secretFields`,
  `createdAt` and `updatedAt`.
- **entry-minimal-decode**: Decoding a `ModelEntry` MUST require only
  `configuration`; a missing `fields` MUST decode to an empty dictionary,
  `model` and `origin` to absent, `roles` and `secretFields` to empty lists,
  `enabled` to `true`, and `createdAt` and `updatedAt` to the decode time.
- **entry-thinking-budget**: A `ModelEntry` MUST carry `thinkingBudgetTokens`,
  the most tokens the model may spend on extended thinking in one turn, or
  absent when extended thinking is off. Encoding MUST leave the key out when it
  is absent, and decoding MUST treat a missing key as absent, so an entry stored
  before `models-v2` still decodes.
- **entry-effective-model**: `ModelEntry.effectiveModel` MUST be the entry's
  `model` when it is non-empty, and absent when `model` is absent or the empty
  string, which means "use the template's default".
- **selector-wire-form**: A `ModelSelector` MUST encode to a flat JSON object:
  `{"type":"role","role":"<role>"}` or `{"type":"config","id":"<uuid>","model":"<model>"}`
  with `model` omitted when the selector has no override.
- **selector-decoding**: Decoding a `ModelSelector` MUST fail with a data
  corrupted decoding error whose description is `Unknown model selector type '<type>'`
  when `type` is neither `role` nor `config`.
- **test-result-wire**: A `ModelTestResult` MUST encode its `isOK` property under
  the JSON key `ok`, and `latencyMs`, `message`, `tools` and `thinking` under
  their own names, leaving `tools` and `thinking` out when they are unknown
  (`test-capability-flags`). Decoding MUST treat a missing `tools` or `thinking`
  as unknown.
- **resolved-model-not-serialized**: `ResolvedModel` MUST be an in-memory value
  (entry, model, secrets) and MUST NOT be encoded or stored.

### Listing and lookup

- **list-order**: `list()` MUST return every stored entry ordered by
  configuration name using a case-insensitive, locale-aware comparison, and MUST
  break ties between equal names by ascending id string.
- **list-decode-failure**: `list()` MUST skip a stored row that fails to
  decode and return every other entry. It MUST log the skipped row at error
  level with the row's id and the decoding error's description; rows hold no
  secret values, and the log MUST NOT carry the row's JSON.
- **get-by-id**: `get(_:)` MUST return the entry stored under the id, and MUST
  return no entry (not an error) when no row has that id.

### Writing

- **upsert-validation**: `upsert` MUST throw `ModelRegistryError.invalidEntry`
  with the message `A model entry needs a name` when the configuration name is
  empty after trimming spaces and tabs, `A model entry needs a plugin identifier`
  when `pluginIdentifier` is empty, and `A model entry needs a template id` when
  `templateId` is empty, and MUST write nothing (no row, no secret, no signal) in
  that case. `create` MUST apply the same validation.
- **create-atomic**: `create(_:secrets:)` MUST insert the entry only when no row
  has its id, and MUST decide that and insert the row in one `IMMEDIATE` write
  transaction, so two concurrent creates of one id, from one process or several,
  store one row and the other call throws `ModelRegistryError.duplicate(id)`,
  described as `A model entry with id <id> exists`.
- **create-duplicate-first**: `create` MUST detect a duplicate before it writes
  any secret, so a refused create leaves the existing entry's secrets untouched.
- **create-secrets**: `create` MUST write the non-empty values of `secrets`
  inside its transaction, after the duplicate check, and set `secretFields` to
  their sorted names; with `secrets` absent it MUST keep the entry's own
  `secretFields`. It MUST set `updatedAt` to now, keep the entry's `createdAt`,
  post the change signal once after the commit, and return the stored entry.
- **upsert-thinking-budget-range**: `upsert` and `create` MUST throw
  `ModelRegistryError.invalidThinkingBudget`, described as `A thinking budget
  must be between 1024 and 64000 tokens`, when the entry's
  `thinkingBudgetTokens` is present and outside 1024 to 64000 inclusive, and
  MUST write nothing (no row, no secret, no signal) in that case; an absent
  value is valid.
- **upsert-replaces-row**: `upsert` MUST insert the entry when no row has its id
  and MUST replace the stored JSON and `updated_at` of the row when one does.
- **upsert-timestamps**: `upsert` MUST keep `createdAt` from the stored entry
  when one exists (else use the given `createdAt`), and MUST set `updatedAt` to
  the current time. The stored entry used for `createdAt` (and for
  `secretFields` when `secrets` is absent) MUST be read in the same write
  transaction that writes the row. This in-transaction read decides `createdAt`
  and the kept `secretFields`; the earlier read that decides which secrets are
  removed is a different one (`upsert-stale-read`).
- **upsert-secrets-nil-keeps**: `upsert` called with `secrets` absent MUST leave
  every stored secret untouched and MUST set the entry's `secretFields` to the
  stored entry's list when one exists; for an entry with no stored row it MUST
  keep the `secretFields` the given entry carried.
- **upsert-secrets-replace**: `upsert` called with a secrets dictionary MUST
  write each non-empty value to the secret store under the entry's id and field
  name, and MUST remove from the secret store every field the stored entry had
  that the dictionary does not carry with a non-empty value.
  The stored entry used here is the one `get(_:)` returns before any secret is
  written (`upsert-stale-read`).
- **upsert-stale-read**: The stale-field set MUST come from a read made outside
  the write transaction, before the secret writes, while `createdAt` and the
  `secretFields` kept for an absent `secrets` MUST come from the read inside the
  transaction. A concurrent writer that adds a field between the two reads MAY
  therefore leave that field's Keychain value in place but absent from
  `secretFields` (a `secretFields`/Keychain mismatch); the registry does not
  guard against it.
- **upsert-secrets-empty-dropped**: `upsert` MUST treat an empty secret value
  the same as a field left out: nothing is written and any stored value for that
  field is removed.
- **upsert-secret-fields**: After `upsert` with a secrets dictionary the stored
  entry's `secretFields` MUST be the sorted names of the non-empty values given,
  plus any stale field whose removal failed (`secret-removal-failure`).
- **upsert-secret-write-failure**: `upsert` MUST propagate the secret store's
  error when a secret write fails, and MUST NOT write the entry row or post the
  signal in that case. The secrets the call already wrote or removed MUST be
  rolled back (`secret-write-rollback`).
- **secret-write-rollback**: When `upsert` or `create` fails after it has
  written or removed secrets (a failed `set`, a failed row write or commit), it
  MUST put each field it touched back as it was before the call: set the
  previous value again, or remove the field when it had none. The previous
  value MUST be read before the field is first touched. The rollback is best
  effort: a restore that itself fails MUST be logged at error level with the
  entry id and the field name and no value, MUST NOT stop the other restores,
  and MUST NOT replace the original error, which the call throws. A stale
  removal that fails does not fail the call (`secret-removal-failure`), so it
  starts no rollback.
- **upsert-signals**: `upsert` MUST post the change signal once, after the row
  is written.
- **remove-deletes**: `remove(_:)` MUST remove from the secret store each field
  named in the stored entry's `secretFields`, and then delete the row.
- **remove-absent-ok**: `remove(_:)` MUST NOT throw for an id that has no row,
  and MUST still post the change signal.
- **remove-clears-status-usage**: `remove(_:)` MUST delete the entry's rows in
  `model_status` and `model_usage` in the same write transaction that deletes
  the entry's row, and `remove` of an id with no row MUST leave both tables
  alone.
- **remove-signals**: `remove(_:)` MUST post the change signal once, after the
  row is deleted and the secrets are removed.

### Roles

- **role-catalog**: The registry MUST publish `ModelRole.catalog`, the ordered
  list of the roles the suite names, each with an `id`, a `displayName` and a
  `summary`: `smart` "Default" ("Chat and most agent work."), `fast` "Fast"
  ("Quick, cheap decisions, such as triaging a notice when it arrives."),
  `local` "Local" ("Work that must never leave this Mac.") and `embedding`
  "Embedding" ("Embeddings for search."). Stored role ids MUST NOT change, and
  `ModelEntry.roles` MUST stay a list of free-form strings.
- **role-display-name**: `ModelRole.displayName(for:)` MUST return the catalog
  display name for a catalog id, and the raw id for any other role, so a role
  outside the catalog that an entry holds is still shown.
- **role-assign**: `assignRole(_:to:)` MUST, in one write transaction, remove
  the role from every entry that holds it and then, when an entry id is given,
  add it to that entry. It MUST rewrite only the rows it changes, MUST post the
  change signal once after the commit (and `changes` MUST yield once), and MUST
  throw `ModelRegistryError.notFound` and change nothing when an id is given
  that names no entry. With no entry id the role ends up on no entry.

### Resolution

- **resolve-role**: `resolve(role:)` MUST return the first entry in `list()`
  order that is enabled and whose `roles` contains the role by exact string
  equality, and MUST return no entry when none matches. Because it reads `list()`, a
  row that fails to decode is skipped (`list-decode-failure`) and the role
  resolves from the remaining entries.
- **resolve-selector-role**: `resolve(_:)` on `.role(role)` MUST return the entry
  of `resolve(role:)`, with the model set to that entry's `effectiveModel`, and
  MUST return no result when no entry matches.
- **resolve-selector-config**: `resolve(_:)` on `.config(id, override)` MUST
  return the entry with that id with the model set to `override` when `override`
  is non-empty, else to the entry's `effectiveModel`, and MUST return no result
  when no entry has the id.
- **resolve-disabled**: `resolve(_:)` on `.config` MUST return no result when
  the named entry has `enabled` false, because disabling an entry takes it out of
  service everywhere.
- **resolve-secrets**: A resolved model MUST carry, for each name in the entry's
  `secretFields`, the value the secret store holds, and MUST omit a name whose
  stored value is absent.
- **request-values**: `ResolvedModel.request(descriptor:)` MUST return the
  model `descriptor.effectiveModel(stored:templateId:)` yields for the resolved
  model, and a value bag that starts from the template's `defaultValues`, is
  overlaid by the entry's `fields` (the entry's value winning), has every secret
  field the template declares set from the resolved secrets (the empty string when
  missing), and has the key `model` set last to the chosen model.
- **effective-model-order**: `AIPluginDescriptor.effectiveModel(stored:templateId:)`
  MUST return the stored model when non-empty, else the template's resolved
  default model when non-empty, else the descriptor's resolved default model.
- **request-secret-scope**: `AIPluginDescriptor.requestValues` MUST include only
  the secret fields of the named template (its own field list, or the
  descriptor's shared list when the template id no longer resolves), so a keyless
  template does not gain a blank `apiKey`.

### Plugins and models

- **plugins-listing**: `plugins()` MUST return one `PluginSummary` per
  descriptor the runtime discovers in the search paths, ordered by `displayName`
  with a case-insensitive, locale-aware comparison, and MUST NOT load plugin code.
- **plugin-summary-template**: Each `PluginSummary.Template` MUST carry the
  template's `id`, `displayName`, `models`, `secretRequired`, `defaultValues`, its
  own field list, and a `defaultModel` computed with no stored model.
- **list-models-source**: `listModels(_:)` MUST return the model ids of the
  provider's live list when the provider has a model source and loading it
  answers, and MUST otherwise return the template's static `models`.
- **list-models-inputs**: `listModels(_:)` MUST pass the entry's plugin
  identifier, template, the entry's `baseURL` field (absent when not set) and the
  `apiKey` secret (absent when not set) to the provider's model manager.
- **list-models-errors**: `listModels(_:)` MUST throw `ModelRegistryError.notFound`
  for an unknown id, `pluginNotInstalled` when no discovered descriptor has the
  entry's plugin identifier, and `unknownTemplate` when the plugin has no template
  with the entry's template id.
- **test-round-trip**: `test(_:)` MUST send one request whose model is the one
  `ResolvedModel.request(descriptor:)` yields for the entry's `effectiveModel`
  (so `effective-model-order` decides: the entry's model, else the template's
  default, else the descriptor's), with the single user message
  `Reply with the single word OK.`, no system prompt and a maximum of 64 tokens,
  and MUST accumulate the text deltas until the stream ends.
- **test-success**: `test(_:)` MUST return `isOK` true, the reply trimmed of
  surrounding whitespace and newlines as `message`, and the elapsed milliseconds
  as `latencyMs` when the trimmed reply is non-empty.
- **test-empty-reply**: `test(_:)` MUST return `isOK` false with the message
  `Empty reply from the model` when the trimmed reply is empty.
- **test-never-throws**: `test(_:)` MUST NOT throw: any error (unknown id,
  plugin not installed, request build failure, stream failure) MUST come back as
  `isOK` false with the error's localized description as `message` and the
  elapsed milliseconds as `latencyMs`.
- **test-ignores-other-events**: `test(_:)` MUST ignore thinking deltas, tool
  uses and usage events, and MUST stop reading the stream at its end event.

- **test-capability-flags**: `test(_:)` MUST set `tools` and `thinking` on its
  result from what the plugin reports for the entry's effective model (the
  `tools` and `reasoning` axes of the
  [adhsdk.ingredient.ai.models.model-capability](cookbook:4ebd01d4-1326-42fa-83ba-58b0aebb31c7)),
  and MUST leave a flag absent when the plugin does not know the model. It
  MUST make no model call beyond the one in `test-round-trip`.
- **test-status-write**: `test(_:)` MUST write its result to the entry's row in
  `model_status` (`ok`, `latency_ms`, `message`, `tools`, `thinking`,
  `tested_at`), replacing the earlier row, whether the test succeeded or
  failed. A failure to write the row MUST be logged at error level with the
  entry id and MUST NOT change the returned result. A test of an id with no
  entry MUST write nothing. The write MUST NOT post the change signal.
- **status-read**: `status(for:)` MUST return the entry's last `ModelStatus`
  (`isOK`, `latencyMs`, `message`, `tools`, `thinking`, `testedAt`) or no value
  when it was never tested, and `statuses()` MUST return every stored status
  keyed by entry id. Neither throws for an absent row.
- **reachability-probe**: `reachability(_:)` MUST return `.reachable` when
  `listModels(_:)` for the entry succeeds and `.unreachable(message)` with the
  error's localized description when it throws. It MUST send no tokens, write
  nothing and post nothing; skipping a disabled entry is the caller's job.
- **plugins-refused**: `plugins()` MUST also list each plugin the runtime's `refused` reports and `discover` does not (a plugin with a loadable copy is listed once, accepted), as a summary with its identifier and name, an empty version and no templates, and `loadError` set to the refusal message; an installed, accepted plugin's `loadError` MUST be absent. `listModels` and `test` of an entry whose plugin was refused MUST fail with `pluginIncompatible`, described as the refusal message, rather than `pluginNotInstalled`.

### Status and usage

- **store-migration-v2**: The migration `models-v2` MUST create `model_status`
  (`entry_id` text primary key, `ok` integer, `latency_ms` integer, `message`
  text, `tools` integer, `thinking` integer, `tested_at` real) and
  `model_usage` (`entry_id` text, `consumer` text, `last_used_at` real, primary
  key `entry_id` and `consumer`). It MUST NOT change `model_entries`, so a reader
  that knows only `models-v1` is unaffected, and a `tools` or `thinking` of NULL
  MUST mean unknown.
- **usage-consumer**: The registry's initializer MUST accept `consumer`, the
  name the host app shows for itself (for example "Rooster"), default none.
- **usage-record**: When a registry has a consumer, `resolve(role:)` and
  `resolve(_:)` MUST upsert the `model_usage` row for the entry they return and
  that consumer, setting `last_used_at` to now. A registry with no consumer, and
  a resolve that returns no entry, MUST write nothing. A failed write MUST be
  logged at error level with the entry id and MUST NOT fail or change the
  resolve, and the write MUST NOT post the change signal.
- **usage-throttle**: The registry MUST write a given entry and consumer at most
  once an hour: a resolve within an hour of that pair's stored `last_used_at`
  (written by this process or another) MUST write nothing.
- **usage-consumers**: `consumers(of:)` MUST return the consumer names of the
  entry's `model_usage` rows, newest `last_used_at` first with ties broken by
  name, and an empty list for an entry with none or no row.

### Change notification

- **change-signal-name**: The registry's default change signal MUST be the Darwin
  notification named `com.agenticdevelopmentstudio.models.changed`
  (`ModelRegistry.changeNotificationName`).
- **changes-stream**: `changes` MUST return a new `AsyncStream<Void>` that yields
  once after a write by any process holding the registry, this process included.
- **changes-per-stream-observer**: Each `changes` stream MUST observe its own
  signal instance, created by the injected signal factory, and MUST release it
  when the stream ends, because a signal holds one handler and a second `observe`
  replaces the first.
- **changes-coalesce**: A `changes` stream MUST buffer at most one pending
  yield, so writes that land before the consumer reads collapse into one yield.

### Secret store

- **secret-store-contract**: A `ModelSecretStore` MUST offer `value(for:field:)`
  (nil when absent), `set(_:for:field:)` (throws on failure) and
  `remove(for:field:)` (throws on failure; an absent value is not a failure), one value per entry id and field name.
- **secret-store-keys**: `SharedGroupModelSecrets` MUST address a value by the
  account `SharedGroupModelSecrets.account(entry:field:)`, which is
  `model-registry.` followed by `AIProviderConfigKeys.fieldKey(config:field:)`
  (`model-registry.aiplugin.config.<UUID>.field.<field>`), in the same service
  the apps' own provider settings use. It MUST NOT write or delete an account
  the apps' provider settings use, so removing or editing an imported entry,
  which keeps its configuration's id, never deletes or overwrites the app's own
  secret; the import copies the values instead (`app-import`).
- **secret-store-legacy**: `ModelSecretStore.legacyValue(for:field:)` MUST
  return the value of the apps' provider account for that id and field
  (`SharedGroupModelSecrets` reads `AIProviderConfigKeys.fieldKey(config:field:)`
  in the same Keychain location; a store with no such accounts returns nil by
  default). It is read only.
- **legacy-secret-migration**: Opening a `ModelRegistry` MUST run
  `migrateLegacySecrets()`: for each entry with secret fields none of which has
  a value in the registry's accounts, it MUST copy each field's non-empty
  `legacyValue` into the registry's account, re-checking the field is still
  empty just before the write. It MUST NOT change or remove a provider account,
  MUST skip an entry with any value in the registry's accounts, MUST leave a
  field with no legacy value empty, and MUST NOT throw: a failure is logged by
  entry id and field name (never a value) and retried at the next open. It runs
  at open because every process (app, daemon, CLI) opens a registry before it
  reads a secret through it; a second run, or a concurrent run in another
  process (which writes the same values), changes nothing.
- **secret-store-write-failure**: `SharedGroupModelSecrets.set` MUST throw
  `ModelSecretStoreError.writeFailed(field:)`, described as
  `Could not store the secret '<field>' in the Keychain`, when the Keychain
  refuses the write.
- **secret-store-keychain-choice**: `SharedGroupModelSecrets` created with no
  keychain MUST use the shared Keychain group when the process is entitled to it,
  and otherwise MUST use the same service in the process's own Keychain.
- **secret-store-announce**: `SharedGroupModelSecrets` MUST post its configured
  change notification (default `AIProviderSharedSecretsProvider.changeNotificationName`)
  after every successful `set` and every `remove`, and MUST post nothing when the name is nil.
- **secret-removal-failure**: `SharedGroupModelSecrets.remove` MUST throw `ModelSecretStoreError.removeFailed(field:)`, described as `Could not remove the secret '<field>' from the Keychain`, when the Keychain refuses the delete. In `upsert` a stale field whose removal fails MUST stay in `secretFields`, the row MUST still be written and signalled, and `upsert` MUST then throw that error. In `remove(_:)` a failed secret removal MUST throw before the row is deleted, leaving the entry stored so the removal can be retried, and MUST post no signal.

### Concurrency and ordering

- **registry-sendable**: `ModelRegistry` MUST be a `Sendable` final class that
  holds only immutable references, so one instance MAY be called from any thread
  or task.
- **database-serialization**: Reads and writes MUST go through `BoundedDatabase`,
  which serialises writes and reads from a pool in WAL mode; the registry adds no
  lock of its own.
- **concurrent-upsert**: Two `upsert` calls of one id, from one process or several, MUST be last-writer-wins for the row: each reads the stored row and writes its own in one database write transaction, so neither loses the stored `createdAt`. Secret values are written field by field before that transaction and are not part of it, so concurrent calls MAY interleave: the secret store MAY hold a mix of both calls' values, and the surviving row's `secretFields` MAY come from the other writer than some of the Keychain values (`upsert-stale-read`). The registry guarantees nothing about secrets beyond each field holding some call's value. A rollback (`secret-write-rollback`) restores the value the failing call read before it touched a field, so it MAY overwrite a value a concurrent call wrote in between.
- **list-models-main-actor**: `listModels(_:)` MUST resolve the provider's model
  source on the main actor and MUST load it off the main actor.
- **app-import**: `ModelRegistryImport.run(_:into:origin:)` MUST upsert each source as an entry with the source configuration's id, its non-secret fields, its model and the given `origin`, passing its secrets to `upsert(_:secrets:)`. It MUST skip a source when the registry already holds an entry with its id, or an entry of the same plugin identifier, template id and model with equal non-secret fields and equal secret values (an entry imported earlier in the same run included), so two configurations that differ only by a secret or a model are both imported, and MUST report each source as imported, skipped or failed by id without any secret value. A failed upsert MUST NOT stop the remaining sources.
- **app-import-once**: `ModelRegistryImport.runIfNeeded` MUST read the app's configurations, their field values and their models through the installed `AIProviderConfigStore.backing` on the main actor, MUST do nothing when `models_registry_imported_v1` is set in the given defaults, and MUST set that flag only when no configuration failed, so a failure is retried at the next launch. A configuration whose template no longer resolves MUST be reported unresolved and not imported. A configuration with a secret field the backing reports unreadable MUST be reported failed and not imported, never imported without that secret.

