---
id: 6363b5ff-f511-4e21-9ba7-6850787dba62
title: "Settings Storage"
type: ingredient
version: 1.9.1
status: review
language: en
created: 2026-09-24
modified: 2027-01-01
author: Mike Fullerton
copyright: 2026 Mike Fullerton
license: MIT
summary: "Typed key/value settings contract with six backends: in-memory, in-memory secure, plain persistent, secure persistent, embedded-database, and cloud-synced."
platforms:
  - swift
  - macos
  - ios
tags:
  - settings
  - persistence
  - storage
  - logic
depends-on: []
related:
  - 432e8d4b-43c3-49fd-b481-036a759e7c55
  - 62abe97d-75f7-48c0-83cd-6df02a48515e
  - 846ec786-5b96-4ee0-b7db-d6ae4bd6e333
references: []
approved-by: ""
approved-date: ""
---

# Settings Storage

## Overview

`settings-storage` is the toolkit's typed key/value persistence layer for user preferences and secrets. A setting key is a typed descriptor: a stable name, a default value, and an is-secure flag. A storage provider is the pluggable backend contract — get/set/remove/contains plus a change stream that names which key changed, with a per-key live view and a per-key value stream derived from it. Six concrete backends implement the contract: an in-memory backend and its secure variant (for tests and previews), a plain persistent backend, a secure persistent backend, an embedded-database backend (SQLite), and a cloud-synced backend. A settings store — and its process-wide shared instance — routes each key to a secure or plain backend by the key's is-secure flag and merges both backends' change streams into one. Call sites almost never touch a provider directly: they declare a static observable setting (a live mirror of the store's value for that key) and read/write it through a value accessor, or wrap it in a setting-observer/observed-setting wrapper for a plain callback outside the reactive UI layer. A color setting is an observable setting whose value type is a color value.

Settings the apps of a suite share (the theme, the terminal's look, the AI provider registry) are kept outside any one app. A shared-settings key set names them, by exact name or name prefix. A routed provider wraps the provider it replaces, sends the shared keys to a shared-settings backend (a daemon's store, reached through its client) through a cache of their JSON values, and sends every other key to the provider it wraps; a host installs it into the shared settings store instance without replacing that instance. The suite's shared settings (`SharedAppSettings`) are one installer; `NoticeSettings.install(backing:)` (`notifications-ui/notice-settings`) is a second, routing only the notification styles to a host's own backend, and a later install wraps the earlier one. The daemon's side is a shared-settings store: one SQLite table of key, JSON value and version. Secret AI provider fields stay in the secure store, in a Keychain access group every app of the suite shares, copied forward from the app's own service on first read and never deleted from it.
## Behavioral Requirements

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
## Appearance

Not applicable — this is a settings persistence layer (typed keys and pluggable key/value backends), not a visual component.

## States

Not applicable — this is a settings persistence layer, not a visual component; its runtime states (constructed, subscribed, memoized, read-through) are covered under Behavioral Requirements, not a visual-state table.

## Accessibility

Not applicable — this is a settings persistence layer, not a visual component.

## Conformance Test Vectors

| ID | Requirements | Input | Expected |
|----|-------------|-------|----------|
| settings-storage-001 | key-name, key-default-value | A setting key of integer type named `"launchCount"` with default `0` | `.name == "launchCount"`, `.defaultValue == 0` (the change-stream vectors below use the same key under the test name `test.launchCount`) — `SettingsKeyTests.testKeyStoresNameAndDefault` |
| settings-storage-002 | key-secure-routing, store-routing | Set a plain key and a secure key through the shared settings store instance | Plain key's value is only readable from the plain persistent provider; secure key's only from the secure persistent provider — traced to the provider-selection logic |
| settings-storage-003 | provider-get-fallback | Fresh in-memory provider, `get(launchCount)` | `0` — `testReturnsDefaultValueWhenEmpty` |
| settings-storage-004 | provider-set-persists, provider-change-notification-on-set | `store.set(1, for: launchCount)`, then `store.set("hi", for: displayName)` while subscribed to the change stream | `get` returns `1`/`"hi"`; the change stream emits `["test.launchCount", "test.displayName"]` in order — `testSetEmitsChange` |
| settings-storage-005 | provider-remove-restores-default, provider-change-notification-on-remove, provider-contains | `store.set(99, for: launchCount)`, then `store.remove(launchCount)` | `contains == false`, `get == 0`, one change-stream emission of `"test.launchCount"` — `testRemoveClearsValueAndReturnsDefault` |
| settings-storage-006 | provider-publisher-replay, provider-publisher-ignores-other-keys | `store.set(5, for: launchCount)`; subscribe to its live view; `set("ignored", for: displayName)`; `set(99, for: launchCount)` | Received `[5, 99]`; no emission for the `displayName` write — `testPublisherIgnoresOtherKeys` |
| settings-storage-007 | provider-values-stream | `store.set(10, for: launchCount)`; iterate its value stream; concurrently `set(11, ...)` | Yields `10` then `11` — `testAsyncStreamYieldsValues` |
| settings-storage-008 | provider-plain-not-secure, secure-provider-is-secure | `isSecure` of a freshly constructed in-memory provider; `isSecure` of a freshly constructed secure persistent provider | `false`; `true` — `testProviderReportsSecure` |
| settings-storage-009 | inmemory-concurrent-access | Many concurrent `set` calls for distinct keys against one in-memory provider | Every key reads back its own written value afterward, none dropped or corrupted — traced to the serialized-access implementation; not exercised by a test in the given suite |
| settings-storage-010 | inmemory-seeded-initial-values | In-memory provider constructed with seed value `7` for `launchCount`, then `.get(launchCount)` | `7` — `testInitialValuesArePreserved` |
| settings-storage-011 | inmemory-secure-delegates | `isSecure` of the in-memory secure provider, delegating storage to its private in-memory provider | `isSecure == true`; get/set/remove/contains behave exactly like the wrapped in-memory provider — traced to its delegation; not exercised by a test in the given suite |
| settings-storage-012 | plain-provider-native-fast-path | Plain persistent provider `set(true, for: hasCompletedOnboarding)` | The backing store holds a non-nil native boolean for that key — `testBoolRoundTrip` |
| settings-storage-013 | plain-provider-json-fallback | `set(["alpha", "beta", "gamma"], for: recentSearches)` | The backing store holds non-nil binary data for that key and `get` round-trips the array — `testStringArrayRoundTrip` |
| settings-storage-014 | plain-provider-corrupted-decode-fallback | Inject garbage data under the `userPreferences` key, then `get(userPreferences)` | Returns `userPreferences`'s default value — `testCodableStructFallsBackToDefaultOnCorruptedData` |
| settings-storage-015 | secure-provider-string-fast-path | `store.set("hello", for: displayName)`; read the raw secure-store entry for that key | Raw string is `hello`, not a JSON-quoted string — `testStringValueIsStoredRawNotJSONQuoted` |
| settings-storage-016 | secure-provider-codable-path | `store.set(a structured preferences value, for: userPreferences)` | `get` round-trips an equal value — `testCodableStructRoundTrip` |
| settings-storage-017 | secure-provider-encode-failure-logged, secure-provider-write-failure-invalidates-memo | A value whose encoding fails during `set` | An error is logged; `set` returns without writing or notifying the change stream — traced to the encode-failure branch; not exercised by a test in the given suite |
| settings-storage-018 | secure-provider-remove-failure-invalidates-memo | A forced secure-store delete failure inside `remove` | Memo entry is dropped; no change-stream emission — traced to `remove`'s failure branch; not exercised by a test in the given suite |
| settings-storage-019 | secure-provider-read-memoization | `store.set("first", for: displayName)`; delete the item behind the provider directly in the secure store; `store.get(displayName)` | `"first"` — `testRepeatReadsAreServedFromTheMemoNotTheKeychain` |
| settings-storage-020 | secure-provider-memo-per-instance | Provider A sets `"owned"` for `displayName`; construct provider B on the same service; `B.get(displayName)` | `"owned"`, read through B's own empty memo — `testMemoizedValuesAreScopedToTheProviderInstance` |
| settings-storage-021 | secure-provider-contains-bypasses-memo | `store.get(displayName)` memoizes absence; a value is written behind the provider directly into the secure store; `store.contains(displayName)` | `true` — reflects live secure-store state, not the memo — traced to `contains` and `testAnAbsentKeyIsMemoizedToo` |
| settings-storage-022 | secure-provider-global-service-override, secure-provider-service-override-timing | Construct a provider with service `"A"`, then a second with service `"B"` | Current Apple behavior: the process-wide secure-store service identifier becomes `"B"` for both instances' subsequent calls — traced to the constructor's unconditional assignment |
| settings-storage-023 | sqlite-schema-creation, sqlite-json-storage, sqlite-close-on-deinit | Embedded-database provider opened on a temp file, `set(42, for: launchCount)`; drop the instance; open a second provider on the same file; `.get(launchCount)` | `42` — `testValuesPersistAcrossInstances` |
| settings-storage-024 | sqlite-serialized-access | `set(true, ...)`, `set(42, ...)`, `set("Hello, world!", ...)` issued back-to-back on one instance | All three round-trip correctly with no cross-contamination — `testBoolRoundTrip`/`testIntRoundTrip`/`testStringRoundTrip` |
| settings-storage-025 | sqlite-transient-binding | `set("Hello, world!", for: displayName)` where the bound string is a temporary value | The stored value survives after the temporary is deallocated, not exercised by a test in the given suite (the round-trip tests cannot fail for this reason) |
| settings-storage-026 | sqlite-encode-failure-logged, sqlite-write-failure-no-notification | An encode-failing value, or a forced SQL prepare/step failure | An error is logged and the change stream does not fire — traced to the write path's failure branches; not exercised by a test in the given suite |
| settings-storage-027 | cloudsync-provider-native-fast-path, cloudsync-provider-int-promotion | Cloud-synced provider `set(5, for: anIntKey)` | Stored as a 64-bit integer, not a native plain integer — traced to the promotion step; no test file exists for this provider (see Compliance) |
| settings-storage-028 | cloudsync-provider-explicit-synchronize | `set("v", for: aKey)` | The backing store's synchronize operation is called, and the change stream fires — traced to `set`'s body |
| settings-storage-029 | cloudsync-provider-external-change-forwarding | Post the backing store's external-change notification with a changed-keys payload of `["someKey"]` | The provider's own change stream emits `"someKey"` — traced to the notification observer set up at construction |
| settings-storage-030 | store-merged-changes, usersettings-shared-singleton | Subscribe to the shared settings store instance's change stream; set a plain key then a secure key | Both keys' names are observed on the one subscription — traced to the merged-stream implementation |
| settings-storage-031 | store-default-providers | A settings store constructed with no arguments | A plain key round-trips through the plain persistent provider; a secure key round-trips through the secure persistent provider — traced to the constructor's default arguments |
| settings-storage-032 | usersetting-construction-reads-through, usersetting-value-mirror | The shared settings store instance is set to `7` via one observable setting, then construct a second, independent observable setting for the same name/default | The second instance's current value is `7` immediately on construction, not its own default value — traced to its constructor |
| settings-storage-033 | usersetting-write-through | `mySetting`'s value is set to a new value | A subsequent read of that key from any reader returns the new value — traced to the value accessor's setter |
| settings-storage-034 | observer-deferred-callback | Construct a setting observer on a setting with a change callback, then write a new value to that setting | The callback has still not fired synchronously after the write, and fires only after the next main-thread turn — traced to the deferred-dispatch implementation |
| settings-storage-035 | observedsetting-wraps-observer, colorsetting-alias | An observed-setting wrapper around a setting; read its wrapped and projected values; a color setting used as an observable setting over a color value | Wrapped value proxies the observer's value, projected value is the underlying observable setting; the color setting type-checks as an observable setting over a color value — traced to the wrapper and the color-setting alias |
| settings-storage-036 | usersettings-shared-replacement-timing | Replace the shared settings store instance before constructing any observable setting | Every subsequently-constructed observable setting reads and subscribes against the new instance consistently, contrasting with `usersettings-shared-reassignment` in Edge Cases — traced to the shared instance's declaration as a mutable, replaceable reference |
| settings-storage-037 | confines-to-ui-thread | Use a confined part from a thread other than the UI thread | The use is rejected, at build time or by a runtime check; the component's state is unchanged |
| settings-storage-038 | shared-keys-membership, routed-unrouted-to-fallback | A routed provider over the suite's set; set an unrouted key, then an `aiplugin.config.<uuid>.model` key | The first lands in the wrapped provider only; the second is routed (`RoutedSettingsStorageProviderTests.testAnUnroutedKeyGoesToTheFallback`, `testTheAIConfigPrefixIsRouted`) |
| settings-storage-039 | routed-write-order | Set, then remove, a routed key | Each is readable at once and reaches the backend; the remove reads the default (`testARoutedWriteIsVisibleAtOnceAndReachesTheBackend`, `testARoutedRemoveReadsTheDefaultAndReachesTheBackend`) |
| settings-storage-040 | routed-reads-after-load, routed-backend-change | Load from a backend holding values; then change one in the backend | Reads answer the loaded values; the change updates the cache and an observable setting hears it (`testTheLoadedValuesAnswerRoutedReads`, `testABackendChangeUpdatesTheCacheAndFiresUserSettingsChanges`) |
| settings-storage-041 | routed-backend-change | Write a routed key and let the backend echo it | No second change is published (`testTheEchoOfItsOwnWriteIsSilent`) |
| settings-storage-042 | routed-load-failure, routed-reads-before-load | A backend whose load throws | The wrapped provider's values still answer (`testALoadFailureLeavesTheFallbacksValues`) |
| settings-storage-043 | routed-install-keeps-instance | Construct an observable setting, install a routed provider, then change the key | The setting hears the change (`testTheStaticInstallKeepsExistingSettingsListening`) |
| settings-storage-044 | shared-store-versions | Set a key, set it again; read an unset key | Versions 1 then 2; the unset key reads nil and is at version 0 (`SharedSettingsStoreTests.testSetThenReadReturnsTheValueAtVersionOne`, `testEachWriteBumpsTheVersion`, `testAnUnsetKeyReadsNil`, `testAnUnsetKeyIsAtVersionZero`) |
| settings-storage-045 | shared-store-optimistic | Write at the current version; write and remove at a stale one | The first succeeds; the stale ones throw a version conflict and leave the value (`testAWriteAtTheCurrentVersionSucceeds`, `testAStaleWriteIsRefusedAndLeavesTheValue`, `testAStaleRemoveIsRefused`) |
| settings-storage-046 | shared-store-json-only | Store bytes that are not JSON | Refused (`testAValueThatIsNotJSONIsRefused`) |
| settings-storage-047 | shared-store-import-if-absent, shared-store-change-stream | Import over an existing value; write a key while listening | The import stores nothing and answers false; the write is announced (`testImportIfAbsentNeverOverwrites`, `testAWriteIsAnnouncedOnTheChangeStream`) |
| settings-storage-048 | shared-secrets-read | A secret only in the app's own service, then in the shared group | Read from the shared group first; a miss copies forward without deleting; neither reads empty (`AIProviderSecretSharedGroupTests.testTheSharedGroupIsReadFirst`, `testAMissReadsTheBundleServiceAndCopiesForwardWithoutDeleting`, `testASecretInNeitherPlaceReadsEmpty`) |
| settings-storage-049 | shared-secrets-write-remove, shared-secrets-other-keys, shared-secrets-install-once | Write, remove, a non-AI secure key, installing twice | Write to the group only; remove clears both; the other key stays in the fallback; one provider (`testAWriteGoesToTheSharedGroupOnly`, `testARemoveClearsBothSoNothingIsCopiedForwardAgain`, `testAnotherSecureKeyStaysWithTheFallback`, `testInstallingTwiceDoesNotStack`) |
## Edge Cases

- **empty-collection-vs-absent**: Setting an empty array for a key MUST be distinguishable from never having set it: `contains` MUST return `true` after storing an empty array even though `get` also returns an empty array for an absent key whose `defaultValue` happens to be empty — traced to `testEmptyArrayRoundTrip`.
- **key-name-collision-across-types**: No provider detects or rejects two setting keys that share the same name but declare different value types; each key's `get` still returns that key's own default value when the stored representation cannot be cast or decoded as its value type, so a collision surfaces as "always reads as freshly defaulted" rather than as a crash or a visible error. Callers SHOULD give every key a process-unique name; traced to `SettingsKeyTests.testKeysWithDifferentValueTypesAreDistinctTypes` and every provider's cast-or-decode-else-default `get` path.
- **inmemory-untyped-seed**: The in-memory provider's seed-values constructor accepts an untyped map; seeding a key with a value of the wrong runtime type for that key MUST behave exactly like an absent key on the next typed `get` — the cast fails and the default value is returned — never a crash.
- **boundary-int64-on-64-bit**: A plain integer and a 64-bit integer share the same width on the platform this component ships to, so the cloud-synced provider's bridge from a stored 64-bit integer back to a plain integer MUST always succeed for a value this component itself ever wrote; the source defines no behavior for a stored 64-bit integer outside a plain integer's range, because nothing here can produce one.
- **concurrent-inmemory-access**: Concurrent `get`/`set`/`remove`/`contains` calls on one in-memory provider instance are governed by `inmemory-concurrent-access`.
- **concurrent-sqlite-access**: Concurrent calls on one embedded-database provider instance are governed by `sqlite-serialized-access`.
- **concurrent-system-backed-providers**: The plain persistent, secure persistent, and cloud-synced providers add no locking of their own around the system store each wraps. Because every provider is confined to the UI thread (see `confines-to-ui-thread`), their calls are never concurrent in the first place; the in-memory and embedded-database providers additionally serialize their own internal state as defense in depth.
- **sqlite-open-failure**: If opening the database or creating the schema fails, constructing the embedded-database provider MUST throw an open error or a schema error respectively, leaving no provider instance constructed.
- **secure-provider-write-or-delete-failure**: If the underlying secure-store write or delete fails, `set`/`remove` MUST leave the previously-stored value observably unchanged from the caller's perspective on the next `get`/`contains` — the memo is invalidated, forcing a fresh read-through — and MUST NOT publish on the change stream.
- **usersettings-shared-reassignment**: The shared settings store instance's documentation ("client apps should create and set this") makes setting it at startup the caller's job. Replacing it after an observable setting exists leaves that observable setting subscribed to the old instance's change stream, captured once at construction, while its value accessor and the subscription's re-read target the current shared instance; there is no way to re-subscribe an existing observable setting.
- **offline-cloud-sync**: The cloud-synced provider does not itself detect or report connectivity loss; the backing cloud key-value store is responsible for queuing local writes and syncing them once connectivity returns, and this component's change stream fires only for a local `set`/`remove` or an externally-delivered change notification — never to report a sync attempt, a sync failure, or a reconnection.

## Configuration

Constructor parameters (dependency injection) per backend:

| Option | Type | Default | Description |
|--------|------|---------|-------------|
| Settings store's plain-provider override | provider | the plain persistent provider | Backend for keys with `isSecure == false` |
| Settings store's secure-provider override | provider | the secure persistent provider | Backend for keys with `isSecure == true` |
| In-memory provider's seed values | key/value map | empty | Seed values for tests/previews |
| In-memory secure provider's seed values | key/value map | empty | Seed values, forwarded to its internal in-memory provider |
| Plain persistent provider's backing store | system store | the platform default | Backing store selection |
| Secure persistent provider's service identifier | text or none | none (keeps the default service, the app's bundle identifier) | Secure-store service identifier override |
| Secure persistent provider's access group | text or none | none | Shared secure-store access group |
| Embedded-database provider's path | text | none (required) | Filesystem path of the embedded database |
| Cloud-synced provider's backing store | system store | the platform default | Backing key-value store |
| JSON encoder/decoder (plain persistent, secure persistent, embedded-database, and cloud-synced providers) | encoder/decoder | the default encoder/decoder | Injected for testability |

Example setting keys declared on the shared settings store in the given sources (illustrative; each belongs to the consuming ingredient, not to this storage layer):

| Option | Type | Default | Description |
|--------|------|---------|-------------|
| `editor.show_line_numbers` | boolean | `true` | Show line numbers in the editor |
| `editor.show_overview` | boolean | `true` | Show the overview strip in the editor |
| `editor.show_invisibles` | boolean | `false` | Show invisible characters in the editor |
| `git.executable_path` | text | `/usr/bin/git` | Path to the git executable |
| `git.status_timeout_seconds` | integer | `5` | Timeout, in seconds, for a git status query |
| `git.status_includes_submodules` | boolean | `false` | Whether a git status query includes submodules |
| `theme.active_theme_id` | text | the toolkit's default built-in theme identifier | Active theme identifier; built-in themes are never stored under this key |
| `theme.custom_themes` | array of color themes | empty | User-defined custom themes |
| `launchAtLogin` | boolean | `false` | Whether the app launches at login |
| `launchAtLoginPromptShown` | boolean | `false` | Whether the launch-at-login prompt has been shown |
| `launchAtLoginHintDismissed` | boolean | `false` | Whether the launch-at-login hint has been dismissed |

## Deep Linking

Not applicable: this component exposes no URL scheme or route; it is a storage layer with no navigable surface of its own.

## Localization

The embedded-database provider's own error type supplies two hardcoded English description strings: one describing the failed-open case with the path and the underlying error message, and one describing the failed-schema case with the underlying error message. Neither is looked up from a localization table, so every consumer sees the same English text regardless of locale. No other user-facing string originates from the given sources.

## Accessibility Options

Not applicable: no UI; nothing in the given sources reads Reduce Motion, Increase Contrast, or Differentiate Without Color.

## Feature Flags

Not applicable: no flag lookup gates any behavior in the given sources — every provider and every observable setting is unconditionally active once constructed.

## Analytics

Not applicable: the given sources call a logging facility for diagnostics (see Logging) but never an analytics or event-tracking API.

## Privacy

- **Data collected**: None of the given sources collect data on their own; they persist values a caller supplies for its own keys — including, for a key with `isSecure == true`, secrets such as the API keys the secure persistent provider's own documentation cites as a target use case.
- **Storage**: A plain key (`isSecure == false`) is stored, by default, in the platform's plain preferences store (a property list on local disk, by default) or, if the caller supplies the embedded-database provider, in a SQLite file at a caller-chosen path — neither encrypted by this component. A secure key is stored in the platform's secure credential store, which the OS encrypts at rest and which can be scoped to a shared access group for a co-signed daemon. The in-memory provider and in-memory secure provider never touch disk and are ephemeral for the life of the process. The given sources treat a failed secure-store read/write as an ordinary error — logged, memo invalidated — rather than a detected security violation; there is no lockout, alert, or revocation behavior for repeated secure-store failures.
- **Transmission**: Every backend except the cloud-synced provider is local-device-only. The cloud-synced provider syncs its values off-device through the platform's cloud key-value store to the user's cloud account and back down to their other devices; it is used only for plain (non-secure) settings in the given sources — nothing routes a secure key through it.
- **Retention**: A value set through any backend persists until explicitly removed or the underlying store is cleared (app-data reset, secure-store item deletion, or an uninstall — secure-store items can outlive an uninstall on some platforms); the in-memory backends retain nothing past the process's lifetime. The cloud-synced provider resolves a conflicting concurrent edit from two devices last-write-wins, per its own documentation, with the cloud store performing the resolution.

## Logging

Subsystem: the app's bundle identifier (current behavior, a known defect: falls back to the literal string `nil` if absent; a port SHOULD use a meaningful fallback) | Category: the conforming provider's role name (e.g. the secure persistent provider, the embedded-database provider)

| Event | Level | Message |
|-------|-------|---------|
| Secure-store non-string encode failure | error | Failed to encode value for secure key, naming the key |
| Embedded-database encode failure | error | Failed to encode value for key, naming the key |
| Embedded-database `SELECT` prepare failure | error | prepare SELECT failed, with the underlying error message |
| Embedded-database `UPSERT` prepare failure | error | prepare UPSERT failed, with the underlying error message |
| Embedded-database blob bind failure | error | bind blob failed, with the underlying error message |
| Embedded-database `UPSERT` step failure | error | UPSERT step failed, with the underlying error message |

The in-memory provider, in-memory secure provider, plain persistent provider, and cloud-synced provider emit no log lines in the given sources.

## Platform Notes

- **SwiftUI**: `UserSetting` is already an `ObservableObject`, so a SwiftUI view binds directly to `currentValue` with `@ObservedObject`/`@StateObject` on an instance the view (or its model) holds. The retired `StoredSetting` property wrapper in `StoredSettingPropertyWrapper.swift` sketched a `@propertyWrapper`/`DynamicProperty` alternative, but the whole file is compiled out with `#if false` and is not the live surface.
- **Compose**: Translate `SettingsStorageProvider` to a small Kotlin interface backed by Jetpack `DataStore<Preferences>` for plain keys and `EncryptedSharedPreferences`/Android Keystore for secure keys; `changes: AnyPublisher<String, Never>` becomes a `SharedFlow<String>`; `UserSetting` becomes a `MutableStateFlow`-backed delegate collected with `collectAsState()`, mirroring the eager, read-on-construction behavior of `UserSetting.init`.
- **React/Web**: Translate `SettingsStorageProvider` to a small interface backed by `localStorage`/`IndexedDB` for plain keys and a platform credential store (or a server-side secret proxy) for secure keys; `changes` becomes an `EventTarget`, or an observable keyed by name; `UserSetting` becomes a hook built on `useSyncExternalStore` over the same store.
- **AppKit / UIKit**: This is the source's own consumer story. `AppearanceManager`, `LaunchAtLoginManager`, and the `ComposableSettingsWindow` view models (`ChoiceViewModel`, `ColorViewModel`, `FontViewModel`, `RangeViewModel`) all bind to `UserSetting`/`UserSettingObserver` rather than to any storage provider directly, and `UserSettingObserver` deliberately hops to `DispatchQueue.main` — not `RunLoop.main` — so it still fires while AppKit is running a mouse-tracking loop in `.eventTracking` mode. Every settings-storage type is `@MainActor`-isolated by declaration or by conforming to the `@MainActor` `SettingsStorageProvider`/`StorableSetting` protocols, including `InMemorySettingsStorageProvider` and `UserDefaultsSettingsStorageProvider`, which carry no annotation of their own but inherit it from the protocol (their internal concurrent `DispatchQueue` with a barrier flag on writes, and `UserDefaults`' own thread-safety, are defense in depth rather than a license to call them off the main actor). The only unconfined types are `LaunchAtLoginServiceProtocol` and plain values such as `RGBAColor` and `ChoiceViewModel.Choice`. `SqliteStorageProvider`'s `database` pointer is declared `nonisolated(unsafe)` so `deinit` — which runs outside actor isolation — can close it synchronously without an `await`. `SqliteStorageProvider` itself serializes access on a private serial `DispatchQueue`; `UserDefaultsSettingsStorageProvider`, `KeychainSecureSettingsStorageProvider`, and `iCloudSettingsStorageProvider` add no locking of their own, relying on `UserDefaults`, the Keychain, and `NSUbiquitousKeyValueStore`'s own thread-safety plus their `@MainActor` isolation. Swift's `Int` is 64 bits wide on every Apple platform this ships to, which is what makes `iCloudSettingsStorageProvider`'s bridge from a stored `Int64` back to `Int` lossless (see `boundary-int64-on-64-bit` in Edge Cases). The Configuration constructor parameters map to `SettingsStore.settingsProvider`/`.secureSettingsProvider`; `InMemorySettingsStorageProvider.initial`/`InMemorySecureSettingsStorageProvider.initial` (`[String: Any]`); `UserDefaultsSettingsStorageProvider.defaults` (`UserDefaults`, default `.standard`); `KeychainSecureSettingsStorageProvider.service`/`.accessGroup` (`String?`); `SqliteStorageProvider.path` (`String`, required); `iCloudSettingsStorageProvider.store` (`NSUbiquitousKeyValueStore`, default `.default`); and `encoder`/`decoder` (`JSONEncoder`/`JSONDecoder`) on every backend with a JSON fallback. Each persisted key in Configuration is exposed as a camelCase static accessor on `UserSettings` (e.g. `editor.show_line_numbers` → `UserSettings.editorShowLineNumbers`). Platform split: The storage base — `StorableSetting`, `SettingsStorageProvider`, `SecureSettingsStorageProvider`, `SettingsStore`, `UserSettings`, and the `UserDefaults`, `InMemory`, `InMemorySecure` and `Keychain` providers — lives in the foundation `AgenticDeveloperHubSDK` framework, which builds for macOS, iOS, watchOS, tvOS and visionOS, so a UIKit app reads and writes the same keys as the macOS app. `iCloudSettingsStorageProvider`, `SqliteStorageProvider`, `LayeredSettingsStore`, `UserSetting`/`UserSettingObserver` and the `UserSettings+*` key extensions stay in the macOS `AgenticDeveloperHubSDKCore`, which re-exports the foundation framework so its call sites are unchanged. An iOS consumer declares its own `UserSettings` keys beside its code. Threading: On Apple platforms the confined types are `@MainActor`-isolated, so the compiler enforces the rule.
- **WinUI 3**: `StorableSetting`/`SettingsStorageProvider` map to a small C# interface with `Get<T>`/`Set<T>`/`Remove<T>`/`Contains<T>` plus a `changes` event, backed by `Windows.Storage.ApplicationData.Current.LocalSettings` (an `ApplicationDataContainer`, natives stored directly and complex types JSON-encoded via `System.Text.Json`, mirroring the native/JSON split here) for plain keys and the Windows Credential Locker (`Windows.Security.Credentials.PasswordVault`) in place of the Keychain for secure keys. `SqliteStorageProvider`'s hand-rolled `sqlite3` calls map to `Microsoft.Data.Sqlite`. `changes` becomes a plain `event Action<string>` or `IObservable<string>`. `UserSetting<T>` becomes an `ObservableObject`/`INotifyPropertyChanged` wrapper exposing a `T Value` property, and `UserSettingObserver`'s main-queue hop becomes `DispatcherQueue.TryEnqueue` from the setting's change handler, so an update still lands on the UI thread while WinUI is inside a modal input loop — the same reason the source hops to a dispatch queue rather than a run loop.

## Reference Implementations

| Platform | Location | Conformance |
|----------|----------|-------------|
| apple | `packages/apple/AgenticDeveloperHubSDK/Core/SettingStorage/ColorSetting.swift` | confirmed (1.8.0) |
| apple | `packages/apple/AgenticDeveloperHubSDK/SDK/Sources/Settings/Providers/InMemorySecureSettingsStorageProvider.swift` | confirmed (1.8.0) |
| apple | `packages/apple/AgenticDeveloperHubSDK/SDK/Sources/Settings/Providers/InMemorySettingsStorageProvider.swift` | confirmed (1.8.0) |
| apple | `packages/apple/AgenticDeveloperHubSDK/SDK/Sources/Settings/Providers/KeychainSecureSettingsStorageProvider.swift` | confirmed (1.8.0) |
| apple | `packages/apple/AgenticDeveloperHubSDK/SDK/Sources/Settings/Providers/SecureStoredSettingsStorageProvider.swift` | confirmed (1.8.0) |
| apple | `packages/apple/AgenticDeveloperHubSDK/Core/SettingStorage/SettingsStorageProviders/SqliteStorageProvider.swift` | confirmed (1.8.0) |
| apple | `packages/apple/AgenticDeveloperHubSDK/SDK/Sources/Settings/Providers/UserDefaultsSettingsStorageProvider.swift` | confirmed (1.8.0) |
| apple | `packages/apple/AgenticDeveloperHubSDK/Core/SettingStorage/SettingsStorageProviders/iCloudSettingsStorageProvider.swift` | confirmed (1.8.0) |
| apple | `packages/apple/AgenticDeveloperHubSDK/SDK/Sources/Settings/SettingsStore.swift` | confirmed (1.8.0) |
| apple | `packages/apple/AgenticDeveloperHubSDK/SDK/Sources/Settings/StorableSetting.swift` | confirmed (1.8.0) |
| apple | `packages/apple/AgenticDeveloperHubSDK/Core/SettingStorage/StoredSettingPropertyWrapper.swift` | confirmed (1.8.0) |
| apple | `packages/apple/AgenticDeveloperHubSDK/SDK/Sources/Settings/StoredSettingsStorageProvider.swift` | confirmed (1.8.0) |
| apple | `packages/apple/AgenticDeveloperHubSDK/Core/SettingStorage/UserSetting.swift` | confirmed (1.8.0) |
| apple | `packages/apple/AgenticDeveloperHubSDK/Core/SettingStorage/UserSettings+Editor.swift` | confirmed (1.8.0) |
| apple | `packages/apple/AgenticDeveloperHubSDK/Core/SettingStorage/UserSettings+Git.swift` | confirmed (1.8.0) |
| apple | `packages/apple/AgenticDeveloperHubSDK/Core/SettingStorage/UserSettings+Theme.swift` | confirmed (1.8.0) |
| apple | `packages/apple/AgenticDeveloperHubSDK/SDK/Sources/Settings/UserSettings.swift` | confirmed (1.8.0) |
| apple | `packages/apple/AgenticDeveloperHubSDK/macOS/Features/CommandPalette/CommandPaletteCoordinator.swift` | confirmed (1.8.0) |
| apple | `packages/apple/AgenticDeveloperHubSDK/macOS/Features/CommandPalette/CommandPaletteModel.swift` | confirmed (1.8.0) |
| apple | `packages/apple/AgenticDeveloperHubSDK/macOS/SystemIntegration/Appearance/AppearanceManager.swift` | confirmed (1.8.0) |
| apple | `packages/apple/AgenticDeveloperHubSDK/macOS/SystemIntegration/ComposableSettingsWindow/ViewModels/AbstractViewModel.swift` | confirmed (1.8.0) |
| apple | `packages/apple/AgenticDeveloperHubSDK/macOS/SystemIntegration/ComposableSettingsWindow/ViewModels/ButtonViewModel.swift` | confirmed (1.8.0) |
| apple | `packages/apple/AgenticDeveloperHubSDK/macOS/SystemIntegration/ComposableSettingsWindow/ViewModels/ChoiceViewModel.swift` | confirmed (1.8.0) |
| apple | `packages/apple/AgenticDeveloperHubSDK/macOS/SystemIntegration/ComposableSettingsWindow/ViewModels/ColorViewModel.swift` | confirmed (1.8.0) |
| apple | `packages/apple/AgenticDeveloperHubSDK/macOS/SystemIntegration/ComposableSettingsWindow/ViewModels/FontViewModel.swift` | confirmed (1.8.0) |
| apple | `packages/apple/AgenticDeveloperHubSDK/macOS/SystemIntegration/ComposableSettingsWindow/ViewModels/ProgressViewModel.swift` | confirmed (1.8.0) |
| apple | `packages/apple/AgenticDeveloperHubSDK/macOS/SystemIntegration/ComposableSettingsWindow/ViewModels/RangeViewModel.swift` | confirmed (1.8.0) |
| apple | `packages/apple/AgenticDeveloperHubSDK/macOS/SystemIntegration/ComposableSettingsWindow/ViewModels/ThemeChoiceViewModel.swift` | confirmed (1.8.0) |
| apple | `packages/apple/AgenticDeveloperHubSDK/macOS/SystemIntegration/ComposableSettingsWindow/ViewModels/ViewModel.swift` | confirmed (1.8.0) |
| apple | `packages/apple/AgenticDeveloperHubSDK/macOS/SystemIntegration/LaunchAtLogin/LaunchAtLoginManager.swift` | confirmed (1.8.0) |
| apple | `packages/apple/AgenticDeveloperHubSDK/Core/SettingStorage/SharedSettingKeys.swift` | confirmed (1.8.0) |
| apple | `packages/apple/AgenticDeveloperHubSDK/Core/SettingStorage/SharedSettingsBackend.swift` | confirmed (1.8.0) |
| apple | `packages/apple/AgenticDeveloperHubSDK/Core/SettingStorage/RoutedSettingsStorageProvider.swift` | confirmed (1.8.0) |
| apple | `packages/apple/AgenticDeveloperHubSDK/Database/Daemon/SharedSettings/SharedSettingsStore.swift` | confirmed (1.8.0) |
| apple | `packages/apple/AgenticDeveloperHubSDK/Agents/Providers/AIProviderSharedSecrets.swift` | confirmed (1.8.0) |
| apple | `packages/apple/AgenticDeveloperHubSDK/Core/SettingStorage/InMemoryUserDefaults.swift` | confirmed (1.8.0) |

## Design Decisions

**Decision**: Replace `UserSettings.shared` — if a host app needs a different provider configuration at all — only before constructing any `UserSetting`. (Apple/Swift implementation.)
**Rationale**: `UserSetting.init` captures `UserSettings.shared` once, to read the initial value and subscribe to its `changes`; replacing `shared` afterward leaves that instance's subscription pinned to the old store while its `value` accessor and the subscription's own re-read both target whichever instance is current — an inconsistency the source leaves to the caller's setup order (see `usersettings-shared-reassignment` in Edge Cases).
**Approved**: pending

**Decision**: Construct at most one `KeychainSecureSettingsStorageProvider` per process with a non-default `service`/`accessGroup`, or construct every instance with the same override. (Apple platform — Keychain-backed secure provider.)
**Rationale**: `init` assigns its `service` and `accessGroup` arguments to the process-wide statics `KeychainHelper.service`/`KeychainHelper.accessGroup`, including assigning `nil` unconditionally, so a later default-argument instance silently clears an override an earlier instance made intentionally; this is documented in the inline comment inside `KeychainSecureSettingsStorageProvider.init`, and a second, differently-configured instance changes keychain routing for every existing instance too, not only the new one. Revisit when a second differently-configured provider is needed in one process, or when `KeychainHelper` gains per-instance configuration.
**Approved**: pending

**Decision**: `KeychainSecureSettingsStorageProvider` memoizes every read — a hit or a confirmed miss — for the life of the instance rather than reading through on every `get`. (Apple platform — Keychain-backed secure provider.)
**Rationale**: the doc comment on `KeychainSecureSettingsStorageProvider` in `KeychainSecureSettingsStorageProvider.swift` traces this to a measured cost — a keychain miss walks the access-group query, the legacy no-group query, and every retired service before returning, and bulk-resolving many AI-provider settings on the main thread pinned the app above 100% CPU inside the keychain query call. The provider owns every write to the keys it serves, so the memo can be exact rather than time-based. Revisit when a co-signed daemon sharing the access group writes the same items, because the memo then goes stale.
**Approved**: pending

**Decision**: `UserSettingObserver` defers `onChange` to the next `DispatchQueue.main` turn rather than calling it synchronously or scheduling through `RunLoop.main`. (AppKit / Apple platform.)
**Rationale**: `@Published` publishes before the new value is assigned, so a synchronous observer would see the property's old value; and `RunLoop.main` schedules in the default run-loop mode only, which AppKit does not service while a mouse-down or a slider drag runs the run loop in its event-tracking mode. The main dispatch queue is drained in every run-loop mode, so this is the scheduling choice that keeps a live-dragging preview working, documented in the `UserSettingObserver` source comment as the same fix an earlier observer needed for an identical failure.
**Approved**: pending

**Decision**: Treat `StoredSetting` and its `Observer`, in `StoredSettingPropertyWrapper.swift`, as excluded from this ingredient's contract. (Swift implementation.)
**Rationale**: the entire file is wrapped in a disabled compile-time condition and does not build into the product; the live property-observation surface for a `UserSetting` is `UserSettingObserver`/`ObservedSetting` in `UserSetting.swift`.
**Approved**: pending

**Decision**: Both the plain persistent provider and the cloud-sync provider drop a value whose JSON encoding fails, silently: nothing is written, logged, or published.
**Rationale**: It stands today because `set` has no failure channel and every stored type is expected to encode; closing the gap would mean a logged error or a throwing `set` across every provider, which is an interface change. See `plain-provider-encode-failure` and `cloudsync-provider-encode-failure`. Revisit when `set` gains a failure channel or a stored type can fail to encode.
**Approved**: pending

**Decision**: Shared settings are routed by an explicit key set through a provider that wraps the app's own, served from a cache.
**Rationale**: The settings layer is synchronous on the UI thread and the daemon is neither; a cache keeps every read synchronous, and the wrapped provider answers until the daemon does, so an app that cannot reach it loses nothing.
**Approved**: pending

**Decision**: Values and secrets are copied forward and never deleted from where an app kept them before.
**Rationale**: An older build of an app still reads its own defaults domain and Keychain service, so the move is reversible until every app has moved.
**Approved**: pending
## Compliance

| Check | Status | Category |
|-------|--------|----------|
| should-separate-ui-logic-and-data ([adc.principle.separation-of-concerns](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/1357be12-5a58-4143-a570-849c114770c5)) | passed | Best Practices |
| must-unit-test-business-logic ([adc.guideline.implementing.testing.testing](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/42220186-4305-45cd-8e7d-a8d1172b6fbd)) | partial | Best Practices |
| must-use-platform-secure-storage ([adc.guideline.implementing.security.secure-storage](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/926dff1a-dc12-46a4-b8c1-bdedbc142afd)) | partial | Security |
| [adc.guideline.implementing.networking.caching](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/3416a359-e01c-40b2-8876-4a8634d4395e) | partial | Performance |
| should-return-typed-errors ([adc.principle.fail-fast](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/425271ea-92b6-4df6-9a83-94795f1be377)) | partial | Best Practices |
| must-detect-corrupt-data ([adc.guideline.implementing.security.input-validation](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/4ca8a3d5-cdcc-4f74-a2ec-3a198608b419)) | partial | Reliability |

The `SettingsStorageProvider` contract cleanly separates the key/value contract from six independent backends, and `SettingsStore`/`UserSettings` route by `key.isSecure` with no backend-specific branching in the router (should-separate-ui-logic-and-data: passed). `InMemorySettingsStorageProvider`, `UserDefaultsSettingsStorageProvider`, `KeychainSecureSettingsStorageProvider`, and `SqliteStorageProvider` each have a dedicated XCTest file covering defaults, round trips, contains/remove, and change notifications, and `SettingsStorageConformanceTests.swift` covers the remaining vectors, including `iCloudSettingsStorageProvider` through a fake key-value store (must-unit-test-business-logic: partial, because vectors 009, 018, 025, 031 and 037 are skipped: 009, the in-memory provider is main-actor isolated so no concurrent call can reach it; 018, a Keychain delete failure cannot be forced; 025, a bound-string lifetime cannot be told apart by a round trip; 031, the default providers are `UserDefaults.standard` and the real Keychain; 037, the UI-thread confinement is a compile-time guarantee). Secrets route exclusively through `KeychainSecureSettingsStorageProvider`, which stores them in the OS-encrypted Keychain rather than plain `UserDefaults` or SQLite (must-use-platform-secure-storage: partial, because the process-wide service and access-group override can route secrets to the wrong service or access group). The same provider memoizes every keychain read, hit or confirmed miss, to avoid repeat round-trips to the keychain daemon (caching: partial, because the memo assumes this provider owns every write and a shared access group lets a co-signed daemon write the same items). `KeychainSecureSettingsStorageProvider` and `SqliteStorageProvider` log every encode/SQL failure through `Loggable`, but `UserDefaultsSettingsStorageProvider.set` and `iCloudSettingsStorageProvider.set` return silently with no log call when JSON encoding fails, which this ingredient records as open questions rather than passing requirements (should-return-typed-errors: partial). `SqliteStorageProvider`'s `settings_kv` table declares a primary-key `key` column and a `NOT NULL` `value` column, and every write goes through one upsert statement, so a key can never end up with more than one row or a null value (must-detect-corrupt-data: partial, because the plain persistent and cloud-synced providers silently drop a write whose JSON encoding fails, even though the SQLite schema guarantees hold).

## Change History

| Version | Date | Author | Summary |
|---------|------|--------|---------|
| 1.9.1 | 2027-01-01 | Mike Fullerton | Compliance cites guideline rules in place of the retired compliance checks |
| 1.9.0 | 2026-12-14 | Mike Fullerton | Application-suite phase 5: the Kitchen apps join the suite |
| 1.8.0 | 2026-12-14 | Mike Fullerton | Application suite phase 4: the daemon's run mode and login item status keys |
| 1.7.0 | 2026-12-14 | Mike Fullerton | Application suite phase 3: the application-suite key set holds every Shared-card setting |
| 1.6.0 | 2026-12-14 | Mike Fullerton | The application-suite shared key set: the suite's set plus the appearance mode |
| 1.5.1 | 2026-12-09 | Mike Fullerton | InMemoryUserDefaults, the stand-in a test home gives code that would otherwise write UserDefaults.standard; AppearanceManager pushes a text size change to ThemeManager.textScale (Phase 10). |
| 1.5.0 | 2026-12-06 | Mike Fullerton | NoticeSettings.install(backing:) as a second routed-provider installer; routed-install-stacks. |
| 1.4.1 | 2026-11-25 | Mike Fullerton | LocalChatSession and AIProviderSharedSecretsProvider moved to AgenticDeveloperHubSDKAgents (Agents/Providers/); changeNotificationName is nonisolated. No behavior change. |
| 1.4.0 | 2026-11-23 | Mike Fullerton | Apps suite Phase 4: shared settings: SharedSettingKeys, RoutedSettingsStorageProvider, SharedSettingsStore and AI provider secrets in the shared Keychain group. |
| 1.3.0 | 2026-11-14 | Mike Fullerton | Storage base moved to the foundation SDK for every Apple platform |
| 1.2.1 | 2026-10-04 | Mike Fullerton | Swift-only constructs in normative sections restated as platform-neutral behavior; the Apple mechanism is in Platform Notes; added confines-to-ui-thread and corrected the provider-concurrency claims to match the code. |
| 1.2.0 | 2026-10-04 | Mike Fullerton | Resolved NEEDS REVIEW markers as current behavior plus a pending design decision |
| 1.1.0 | 2026-09-27 | Mike Fullerton | Platform-neutral description; platform specifics in Platform Notes; moved to foundation/. |
| 1.0.1 | 2026-09-25 | Mike Fullerton | Moved into the library cookbook; added Reference Implementations. |
| 1.0.0 | 2026-09-24 | Mike Fullerton | Initial creation |
