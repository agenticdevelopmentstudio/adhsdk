
### Setting keys

- **key-name**: Each setting key MUST supply a stable name (a string) that every backend uses as its storage key.
- **key-default-value**: Each setting key MUST supply a default value of its own value type, returned whenever no value has been stored, or a stored value cannot be decoded, for its name.
- **key-secure-routing**: Each setting key MUST supply an is-secure flag, and the settings store MUST route a key with is-secure == true to its secure backing provider and every other key to its plain provider.

### Storage provider contract

- **provider-get-fallback**: get MUST return the key's default value in the cases `key-default-value` names (no stored value, or a stored value that cannot be decoded as the key's value type).
- **provider-set-persists**: set MUST make the new value readable by a subsequent get for the same key on the same provider instance once set returns.
- **provider-remove-restores-default**: remove MUST cause a subsequent get for that key to return the default value and contains to return false.
- **provider-contains**: contains MUST return true only when a value has been explicitly stored for that key's name and has not since been removed.
- **provider-change-notification-on-set**: set MUST publish the key's name on the change stream after the new value becomes readable through get.
- **provider-change-notification-on-remove**: remove MUST publish the key's name on the change stream.
- **provider-publisher-replay**: The default per-key live view MUST emit the provider's current value for that key immediately upon subscription, then emit an updated value each time the change stream names that key.
- **provider-publisher-ignores-other-keys**: The per-key live view MUST NOT emit when the change stream names a different key.
- **provider-values-stream**: The per-key value stream MUST expose the same replay-then-live sequence as the live view, through an asynchronous sequence, cancelling its underlying subscription when the stream terminates.
- **provider-plain-not-secure**: A storage provider MUST report is-secure == false unless it also identifies itself as a secure storage provider.
- **secure-provider-is-secure**: A secure storage provider MUST report is-secure == true.

### In-memory provider / in-memory secure provider

- **inmemory-concurrent-access**: The in-memory provider MUST serialize set/remove against every get/contains, so a concurrent read never observes a partially-written value (defense in depth; see `confines-to-ui-thread`). Reads run without exclusive access and writes run with it, so readers see a consistent snapshot against any single writer.
- **inmemory-seeded-initial-values**: The in-memory provider's seed-values constructor MUST seed its backing storage directly from the untyped initial-values argument, and MAY skip validating that a seeded value matches the value type of any key that will later read it; see `inmemory-untyped-seed` in Edge Cases for what a type mismatch does.
- **inmemory-secure-delegates**: The in-memory secure provider MUST delegate every operation and its change stream to an internally-held, private in-memory provider, differing from it only in also identifying itself as a secure storage provider.

### Plain persistent provider

- **plain-provider-native-fast-path**: The plain persistent provider MUST store and read integer, floating-point, boolean, string, binary, URL, and date values through the backing store's native object storage rather than JSON encoding.
- **plain-provider-json-fallback**: For any value type outside that native set — arrays, dictionaries, and other structured values — the plain persistent provider MUST JSON-encode the value and store it as binary data.
- **plain-provider-corrupted-decode-fallback**: When previously-stored data for a key fails to decode as the key's value type, get MUST return the default value rather than throwing or crashing.
- **plain-provider-encode-failure**: When JSON encoding fails for a value with no native representation, the plain persistent provider's set MUST return without writing and without publishing on the change stream, and SHOULD log an error naming the key. Current Apple behavior is a known limitation: it does not log either, so the caller cannot learn the write did not happen (see the pending encode-failure Design Decision).

### Secure persistent provider

- **secure-provider-string-fast-path**: For a string-valued key, get and set MUST read and write the raw string directly, without JSON quoting, so the secure store's entry holds the literal secret rather than a JSON string literal.
- **secure-provider-codable-path**: For any other structured, serializable value, set MUST JSON-encode the value to a UTF-8 string before writing, and get MUST JSON-decode the stored string back to the value type, returning the default value if decoding fails.
- **secure-provider-encode-failure-logged**: When encoding a non-string value fails, set MUST log an error and return without writing to the secure store or publishing on the change stream.
- **secure-provider-write-failure-invalidates-memo**: When the underlying secure-store write fails, set MUST remove any cached memo entry for that key and MUST NOT publish on the change stream.
- **secure-provider-remove-failure-invalidates-memo**: When the underlying secure-store delete fails, remove MUST remove any cached memo entry for that key and MUST NOT publish on the change stream.
- **secure-provider-read-memoization**: get MUST memoize the raw secure-store string for a key — including a confirmed absence — the first time it is read, and MUST answer every subsequent get for that key from the memo rather than re-querying the secure store, until set or remove updates the memo.
- **secure-provider-memo-per-instance**: The read memo MUST be private, per-instance state; a second secure persistent provider constructed for the same service MUST start with an empty memo.
- **secure-provider-contains-bypasses-memo**: contains MUST query the secure store directly, never through the read memo.
- **secure-provider-global-service-override**: A secure persistent provider's service and access-group arguments SHOULD apply to that instance's secure-store calls only. Current Apple behavior (a known gap, see the pending Design Decision): constructing a provider with a non-nil service argument assigns it to the process-wide secure-store service identifier, and unconditionally assigns its access-group argument — including "none" — to the process-wide secure-store access group, so constructing an instance changes secure-store routing for every secure-store-backed caller in the process, not only for the new instance.

### Embedded-database provider

- **sqlite-schema-creation**: Constructing the embedded-database provider with a path MUST open, creating if absent, a database at that path, and MUST create a `settings_kv` table (`key TEXT PRIMARY KEY, value BLOB NOT NULL`) if it does not already exist, throwing an open error or a schema error if either step fails.
- **sqlite-json-storage**: set MUST JSON-encode every value and store it as the row's value blob via an upsert statement, so a key never occupies more than one row.
- **sqlite-serialized-access**: Every get, set, remove, and contains MUST run serialized against the same database handle, so concurrent calls on one instance are never interleaved; two `set` calls for different keys never interleave their SQL statements.
- **sqlite-transient-binding**: Bound text and binary parameters MUST be copied by the database engine rather than referenced from caller-owned memory that may be freed before the statement executes.
- **sqlite-close-on-deinit**: The instance MUST close its database handle when it is deallocated.
- **sqlite-encode-failure-logged**: When JSON encoding fails, set MUST log an error and return without writing a row or publishing on the change stream.
- **sqlite-write-failure-no-notification**: When the prepare, bind, or step of the upsert statement fails, set MUST NOT publish on the change stream; the failure is logged by the layer that detected it.

### Cloud-synced provider

- **cloudsync-provider-native-fast-path**: The cloud-synced provider MUST store and read integer, 64-bit integer, floating-point, boolean, and string/binary values through the backing cloud key-value store's native storage; URL and date values are not natively supported and MUST go through the JSON-encoded binary path.
- **cloudsync-provider-int-promotion**: For a plain-integer-valued key, set MUST store the value as a 64-bit integer (the backing store has no native plain-integer accessor), and get MUST bridge a stored 64-bit integer back to a plain integer.
- **cloudsync-provider-explicit-synchronize**: set and remove MUST call the backing store's synchronize operation after mutating it, in addition to publishing on the change stream.
- **cloudsync-provider-external-change-forwarding**: The provider MUST forward every key named in the backing store's external-change notification payload onto its own change stream, so a change made on another device is observable through the same stream as a local set.
- **cloudsync-provider-encode-failure**: When JSON encoding fails for a value with no native representation, the cloud-sync provider's set MUST return without writing and without publishing on the change stream, and SHOULD log an error naming the key. Current Apple behavior is a known limitation: it does not log either, so the caller cannot learn the write did not happen (see the pending encode-failure Design Decision).

### Settings store / shared instance

- **store-routing**: The settings store's get/set/remove/contains MUST dispatch to its secure provider when the key's is-secure flag is true and to its plain provider otherwise.
- **store-merged-changes**: The settings store's change stream MUST be the merge of both backing providers' change streams, so a single subscription observes changes from either provider.
- **store-default-providers**: Constructing a settings store with no arguments MUST default to the plain persistent provider for the plain provider and the secure persistent provider for the secure provider.
- **usersettings-shared-singleton**: The shared settings store instance MUST be a single, mutable, process-wide instance that every setting key's value/remove/exists accessor and every observable setting reads and writes through by default.
- **usersettings-shared-replacement-timing**: A host app SHOULD replace the shared settings store instance only before constructing any observable setting; see Design Decisions for the rationale and usersettings-shared-reassignment in Edge Cases for what happens otherwise.

### Observable setting / setting observer / observed-setting wrapper / color setting

- **usersetting-construction-reads-through**: Constructing an observable setting MUST synchronously read the current value for its key from the shared settings store instance before returning, so its current value reflects any already-stored value rather than always starting at the default value.
- **usersetting-value-mirror**: An observable setting's current value MUST update whenever the shared settings store instance's change stream names this instance's key, re-reading the value from the shared instance at that point.
- **usersetting-write-through**: Writing a new value to an observable setting MUST write through the shared settings store instance's set, so a subsequent read from any caller observes the new value.
- **observer-deferred-callback**: A setting observer's change callback MUST fire on the main thread on the turn after the current value changes, not synchronously inside the write that caused the change, and MUST NOT fire for the value a setting observer was constructed with.
- **observedsetting-wraps-observer**: An observed-setting wrapper MUST forward its wrapped value get/set to an internally-held setting observer and expose the underlying observable setting as its projected value.
- **colorsetting-alias**: A color setting MUST be an observable setting whose value type is a color value.
- **secure-provider-service-override-timing**: A caller SHOULD construct at most one secure persistent provider per process with a non-default service/access-group, or construct every instance with the same override; see Design Decisions.

### Threading

- **confines-to-ui-thread**: The component MUST be usable only on the UI thread. This covers the settings store, every setting and observer, and every storage provider (including the in-memory, plain persistent, secure persistent, embedded-database, and cloud-synced backends); plain value types such as colors are not confined. Consumers built on these types, such as settings-window models, are specified in their own ingredients.

Shared settings

- **shared-keys-membership**: A shared-settings key set MUST contain a key exactly when the key's name is one of its names or starts with one of its prefixes. The suite's set MUST hold the active theme id, the custom themes, the terminal font name, font size, cursor shape and cursor blink, the AI provider configuration list, and the prefix `aiplugin.config.`. The application-suite set MUST be that set plus what only an application suite shares (`system/application-suite/suite-settings`): the appearance mode (`appearance_mode`), the text size (`text_size`), rounded corners (`prefer_rounded_corners`), the ten spacing values (`pane_spacing_*` and `pane_content_spacing_*`), the selected AI provider configuration (`aiplugin.selectedConfigurationId`), the three Secrets lock settings (`secrets.lock.*`), the shared key command bindings (`shared_key_command_bindings`), the daemon's run mode (`application_suite.daemon_run_mode`) and login item status (`application_suite.daemon_login_item_status`, published by the host, `system/application-suite/suite-daemon`) and the hub session's three items (`adh.api.token`, `adh.api.token.kind`, `adh.api.refresh`).
- **routed-unrouted-to-fallback**: The routed provider MUST send every get, set, remove and contains for a key outside its key set to the provider it wraps, unchanged.
- **routed-reads-before-load**: Until a load has succeeded, a routed key MUST read the cached value when one was written through this provider, and otherwise the wrapped provider's value, so an app that cannot reach the backend still shows the values it had.
- **routed-reads-after-load**: Once a load has succeeded, every routed key MUST be answered from the cache, and a routed key the backend does not hold MUST read as its default.
- **routed-write-order**: A routed set or remove MUST update the cache at once, publish the key on the change stream, and then reach the backend after every earlier routed write, in the order written. The wrapped provider MUST NOT be written for a routed key.
- **routed-backend-change**: A backend change for a routed key MUST refetch that key; the cache MUST be updated and the key published only when the value differs, and a change for a key with a write still unanswered MUST NOT be applied, so the echo of the app's own write is silent.
- **routed-load-failure**: A failed load MUST throw and leave the wrapped provider answering; calling start again retries it.
- **routed-install-keeps-instance**: Installing a routed provider MUST replace the shared settings store instance's plain provider without replacing the instance, so observable settings constructed earlier keep reading through it and keep hearing its changes.
- **routed-install-stacks**: Installing a second routed provider (for example `NoticeSettings.install(backing:)` after the suite's shared settings) MUST wrap the provider installed before it, so each routes its own key set and every other key still reaches the original plain provider.
- **shared-store-versions**: The shared-settings store MUST give a key version 1 on its first write and one more on each later write; a key with no row is at version 0.
- **shared-store-optimistic**: A write or remove that names an expected version MUST be refused with a version-conflict error when the key is at any other version, leaving the value as it was; a write that names none always succeeds.
- **shared-store-json-only**: The shared-settings store MUST refuse a value that is not one JSON value (a fragment such as `13` or `"Menlo"` counts as one).
- **shared-store-import-if-absent**: The import's write MUST store a value only when the key has none, and MUST report whether it stored it.
- **shared-store-change-stream**: Every write or remove that changes something MUST publish the key on the store's change stream.
- **shared-secrets-read**: For a secure AI provider key (`aiplugin.config.` prefix), a read MUST try the shared Keychain group first; on a miss it MUST read the app's own secure provider and, when that holds a value, copy it into the shared group without deleting it from the app's own service.
- **shared-secrets-write-remove**: A write of such a key MUST go to the shared group only; a remove MUST clear it from both places, so a cleared secret is not copied forward again.
- **shared-secrets-other-keys**: Every other secure key MUST stay with the app's own secure provider.
- **shared-secrets-install-once**: Installing the shared-group provider twice MUST NOT stack a second provider, and a binary without the access-group entitlement MUST install nothing.
- **palette-shortcut-shared**: The command palette's shortcut section MAY be marked shared, so in an application suite it is listed in Keyboard Shortcuts' Shared card and kept in the shared preferences.
