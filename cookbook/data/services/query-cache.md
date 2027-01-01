---
id: 0fcd16c1-a8da-4184-b63f-97b68ed6378d
title: "Query Cache"
type: ingredient
version: 1.7.1
status: review
language: en
created: 2026-09-24
modified: 2027-01-01
author: Mike Fullerton
copyright: 2026 Mike Fullerton
license: MIT
summary: "Shared query-cache runtime: a singleton cache client, provider, and consumer accessor every toolkit data hook fetches through, with whole-cache clearing when the signed-in principal changes, plus a sequential batch runner that refetches the cache after a run."
platforms:
  - typescript
  - web
tags:
  - cache
  - session
  - batch
depends-on:
  - 3ea9329e-5acc-4c43-b5ce-bb8c50570104
related:
  - ec6e6ca5-8780-4ce2-8b3a-087adc50ed35
references: []
approved-by: ""
approved-date: ""
---

# Query Cache

## Overview

This ingredient is the shared query-cache runtime that every toolkit
data-fetching hook reads through, rather than any cache client a host
application mounts for its own code. It owns exactly one client-side cache
instance per tab, held at module scope specifically so it survives a
same-segment route remount that would otherwise reset a component-state
cache to empty on every navigation; a provider component for mounting that
cache declaratively, where nesting it inside another instance of itself, or
mounting it more than once, is a no-op rather than a second cache; a
consumer accessor that resolves to the same cache whether or not a provider
is mounted above the caller, and even when a host's own, differently
configured cache-provider component (built on the same underlying cache
library) is mounted above it instead; and a session-watch guard that empties
the whole cache the instant the signed-in principal changes, so a second
user on a shared machine is never served the first user's cached rows. It
has no visual surface of its own. It also carries a sequential batch runner that refetches the cache after a run (see Behavioral Requirements, Batch runner).

## Behavioral Requirements

- **resource-gc-time-constant**: The exported resource-cache retention
  constant MUST equal `30 * 60 * 1000` (1,800,000 ms).
- **query-defaults-stale-and-retry**: The cache-client factory MUST
  construct a cache client whose default query options set the staleness
  window to `5 * 60 * 1000` (300,000 ms) and the retry count to `1`. The
  staleness window MUST be exported as the default staleness constant, so a
  component that varies a prefix's staleness falls back to the same value.
- **resource-key-gc-time-pinned**: The cache-client factory MUST pin a
  retention time equal to the resource-cache retention constant for every
  query whose key begins with one of the configured long-retention key
  prefixes (see Configuration; the shipped default prefixes are
  `resource-list` and `resource-item`), before returning the client, so
  every query keyed under any such prefix — including one minted by a
  prefetch or a direct cache write with no observer of its own — uses that
  retention time rather than the client-wide retention default.
- **server-client-per-call**: The singleton cache accessor MUST return a
  newly constructed cache client from the cache-client factory on every call
  made with no interactive host environment present, and MUST NOT reuse a
  client across such calls.
- **browser-client-singleton**: The singleton cache accessor MUST return the
  identical cache-client instance on every call made with an interactive
  host environment present, for the lifetime of the module.
- **browser-client-lazy-construction**: The browser-side singleton MUST be
  constructed on the first such call to the singleton cache accessor — via
  the cache-client factory immediately followed by the session-watch guard —
  and MUST NOT be reconstructed by any later call.
- **provider-uses-singleton**: In the browser, the cache provider component
  MUST render its underlying cache-provider wrapper with the singleton cache
  accessor's return value as the client it publishes. During a server render
  it publishes the render's client instead (**server-render-client**).
- **provider-nesting-is-idempotent**: Rendering one instance of the cache
  provider component inside another MUST publish the identical cache-client
  instance to both levels, never two distinct clients.
- **provider-siblings-share-client**: In the browser, two independently
  mounted, non-nested trees each rendering the cache provider component MUST
  also resolve to the identical cache-client instance.
- **hook-ignores-ancestor-context**: In the browser, the consumer accessor
  MUST return the toolkit singleton from the singleton cache accessor regardless of any
  cache-provider component mounted above the calling component — including
  one supplying a different cache-client instance built on the same
  underlying cache library.
- **hook-usable-without-provider**: The consumer accessor MUST return a
  usable cache client when called with no cache provider component of any
  kind mounted above the caller at all.
- **server-render-client**: With no interactive host environment present (a
  server render), the cache provider component MUST publish ONE client for
  the whole render: the client an enclosing cache provider already
  publishes, when there is one, else a new client from the singleton cache
  accessor, made on the provider's first render and kept for the rest of
  that render. A client passed to the provider MUST still win. The consumer
  accessor MUST return the client the nearest enclosing provider publishes,
  else a new client from the singleton cache accessor. So a value a server
  component writes through the consumer accessor reaches every hook in the
  same render, and no client, and so no cached data, is shared between two
  renders.
- **render-time-binds-use-consumer-accessor**: Every toolkit hook that binds
  a cache client during render MUST take it from the consumer accessor, never
  straight from the singleton cache accessor, so the same hook reads the
  render's client on the server and the browser singleton in the browser.
- **session-watch-registered-once**: The session-watch guard MUST run
  exactly once per browser-side client construction, bound at the point the
  browser singleton is created, and MUST NOT be re-bound by any later call
  to the singleton cache accessor.
- **session-watch-initial-subject**: The session-watch guard MUST
  initialize its last-seen-subject value to the result of reading the
  token's subject claim at the moment it runs.
- **session-change-clears-on-subject-change**: On every session-change
  notification, the guard's comparison callback MUST compare the current
  result of reading the token's subject claim against the last-seen
  subject, and, only when the two differ, MUST clear the browser singleton's
  entire cache and update the last-seen subject to the new value.
- **session-refresh-does-not-clear**: A session-change notification whose
  subject-claim value is unchanged from the last-seen subject — the case a
  token refresh for the same signed-in principal produces, per session-change
  subscription's own contract (see [adhsdk.ingredient.data.services.auth.auth-client](cookbook:3ea9329e-5acc-4c43-b5ce-bb8c50570104)) — MUST
  NOT clear the cache.
- **cross-tab-session-watch**: The session-watch guard MUST also register
  its comparison callback against a cross-tab storage-change notification,
  so the same subject comparison and conditional clear run when another
  browser tab of the same origin writes the session storage key.


### Batch runner

The batch runner runs one action over a selection of rows. It lives here, beside the
cache it refetches, so any feature package's list can use it. Its web implementation,
`useBatchRun`, is named in Platform Notes.

The runner exposes a controller with four operations and one state value:

- `run(items, perform)`: starts a run over a list of items (`{id, label}`) and settles when the
  run ends, after any halt decisions. `perform` is the action for one item; it fails by throwing.
- `continueRun()`: resumes a halted run with the next item.
- `stop()`: ends a halted run without performing the remaining items.
- `reset()`: releases a halted run as if it were stopped, then returns the state to idle.

The state is `running`, `finished` (the run has ended, by completing every item or by a stop),
`total` (items in the run), `done` (items that succeeded), `currentLabel` (the item being
performed), `error` (set only while the run is halted on a failure: the message and the failed
item's label) and `results`. Each result is `{id, label, status, message}`, where `status` is
`ok` or `failed`, and `message` is the success message, the thrown error's message, or a
default failure message.

- **batch-sequential**: a run MUST perform its items one at a time, in order,
  reporting each item's result as it settles.
- **batch-halt-on-failure**: a failed item MUST halt the run until the caller
  continues or stops it. Items that already succeeded MUST stay reported as done.
  Continuing performs the next item; stopping ends the run.
- **batch-empty-is-no-run**: a run over no items MUST change no state, so no
  progress view opens for a run that never happened.
- **batch-single-flight**: a run started while another is in flight on the same
  controller MUST be ignored.
- **batch-release-on-reset**: reset and unmount MUST release a halted run as if it
  were stopped, so the run reaches its end and its refetch.
- **batch-invalidate-at-end**: when given an invalidation key, the runner MUST
  invalidate it once the run ends, however it ended.


### Shared react-query for hosts

- **hooks-re-exported**: the query module MUST re-export the cache library's
  whole public surface from the same copy its own hooks use, so a host needs no
  copy of its own: every type, and every runtime hook, option helper,
  component, class, hydration function and utility except those named here and
  the library's internals and experiments. It MUST NOT re-export the library's client-reading hook; the
  consumer accessor is the only way to read the client from a component. It
  MUST NOT re-export the library's provider component either: imported from
  the toolkit's copy, a host's provider with its own client would publish into
  the context the toolkit's hooks read, and every toolkit panel under it would
  fetch through a client with no session wipe and no persistence. For the same
  reason it MUST NOT re-export the library's context object or its
  restoring-state provider.
- **provider-test-client**: the cache provider component MAY take an optional
  client, for tests only, and MUST hand down the browser singleton when none is
  given.

### Persistence

The browser singleton's cache MAY be kept on the device between visits. It is
off until a host turns it on.

- **persistence-opt-in**: nothing MUST be read from or written to device
  storage until the host calls the persistence configuration entry point with a
  buster. A repeated call with the same buster MUST change nothing; one with a
  different buster MUST restart persistence under it. The call MUST work
  whether it comes before or after the browser singleton is built, and MUST do
  nothing on the server or where the device store is unavailable.
- **persistence-per-subject**: the persisted cache MUST be stored as one entry
  per signed-in subject, keyed `rq:<subject>`, in a store of its own, and the
  entry MUST record the subject it was written for. With no signed-in subject
  nothing is persisted.
- **persistence-restore-checks**: restore MUST discard, and delete, an entry
  written for a different subject, under a different buster, older than the
  maximum age, or that cannot be read. Restore MUST NOT block rendering, MUST
  NOT replace an entry holding newer data, and MUST NOT hydrate once the
  subject it started for is no longer the signed-in one. Restore MUST hydrate
  only the queries the current build would persist (the persistence-allowlist
  rules, applied again on the way in) and no mutations, so a key a later
  release denies is never painted from a blob an older one wrote.
- **persistence-save-on-watch**: when persistence starts watching a subject's
  cache after its restore, it MUST save the entry once at that moment if the
  cache already holds a query it would persist that the stored entry lacks,
  or holds with an older answer. The watch hears only later cache events, so a
  query that settled while the restore was in flight would otherwise stay
  unsaved until some other query changed. A query the restore itself
  hydrated MUST NOT count: a restore with nothing new MUST NOT rewrite the
  entry or move its timestamp, so the maximum age keeps bounding how old the
  stored rows are.
- **persistence-buster**: the buster an entry is checked against MUST be the
  toolkit's cache-schema number joined to the host's buster, so a change to
  either starts every device from an empty cache.
- **persistence-allowlist**: a query MUST be persisted only when it is a
  settled success with data, its key's first element is on the persisted
  prefix list and not on the never-persisted list, and its data is plain JSON
  (no maps, sets, dates or class instances). Inside the resource-data keys, the
  resource cache key MUST NOT match the cache-key denylist. Mutations MUST NOT
  be persisted.
- **persistence-follows-session**: on a change to another subject, the previous
  subject's persistence MUST stop before the in-memory cache is cleared, its
  entry MUST be deleted, and the next subject's entry restored and watched. On
  sign-out every entry in the store MUST be deleted and persistence MUST stop.
  The cross-tab storage notification MUST take the same path.
- **persistence-sweep**: whenever persistence is on and a subject is bound —
  when the browser singleton is built, when persistence is configured, and on
  every change of subject, including from no subject — every entry in the store
  that is not the current subject's MUST be deleted, and with no subject the
  whole store MUST be emptied. The current subject's entry is aged by restore.
  Cleanup MUST NOT depend on the sign-out deletion completing: that deletion is
  best-effort, and the next configured load of the origin removes what it
  left.
- **persistence-server-importable**: the persistence configuration entry point
  and the persistence constants MUST also be published from an entry that is
  not marked client-only, so server code that imports them gets their values.
  That entry MUST share the query module's persistence state.
- **persistence-pins-lifetime**: while persistence is on, every persisted prefix
  other than the resource-data prefixes MUST keep unobserved entries for the
  maximum age, so a restored entry no screen has read yet is not collected and
  dropped from the next write. The resource-data prefixes MUST keep the
  resource-cache retention constant: their retention covers every resource
  entry, including those the cache-key denylist refuses to persist, and
  persistence MUST NOT keep those in memory any longer.
- **prefix-defaults-merge**: pinning an option on a key prefix (the retention
  persistence pins, and the pushed staleness window below) MUST merge it into
  whatever that prefix's defaults already hold, never replace them, so two
  components that pin different options on the same prefix both keep theirs.
- **pushed-stale-time**: the pushed-staleness pin MUST set, on each prefix it
  is given, a staleness window computed by a function of the query the
  caller supplies, so a component that pushes changes for those prefixes
  (the workspace change stream) can decide per entry, by its key and fetch
  time, to lengthen the staleness of only the entries its live push keeps
  current and fall back to the default staleness constant otherwise. Each
  prefix keeps its own entry, so pinning one set of prefixes never replaces
  the pin on another. It is part of the query
  module's internal API, not the persistence entry point.
## Appearance

Not applicable — this is a headless query-cache runtime, not a visual
component.

## States

Not applicable — this is a headless query-cache runtime, not a visual
component.

## Accessibility

Not applicable — this is a headless query-cache runtime, not a visual
component.

## Conformance Test Vectors

| ID | Requirements | Input | Expected |
|----|-------------|-------|----------|
| query-cache-001 | browser-client-singleton | The singleton cache accessor called twice in the browser | Both calls return the identical cache-client instance |
| query-cache-002 | browser-client-singleton, provider-uses-singleton | Render the cache provider component wrapping a probe that captures the consumer accessor's result, unmount it, then render the same tree again and capture again | Both captured clients are the identical instance |
| query-cache-003 | hook-usable-without-provider | Render the probe with no cache-provider component of any kind anywhere above it | The consumer accessor resolves without throwing, to the same instance the singleton cache accessor returns directly |
| query-cache-004 | server-client-per-call | With no interactive host environment present, call the singleton cache accessor twice | The two returned clients are NOT the identical instance |
| query-cache-005 | provider-nesting-is-idempotent | Render one instance of the cache provider component nested inside another, each with its own client-capturing probe | The inner probe's client is the identical instance as the outer probe's client |
| query-cache-006 | provider-siblings-share-client | Render two separate, non-nested trees each rendering the cache provider component, each with its own probe | Both probes resolve to the identical client instance |
| query-cache-007 | hook-ignores-ancestor-context | Mount a host's own cache-provider wrapper around a distinct cache client (staleness window 30,000 ms, retry count 3) wrapping the cache provider component and a probe | The probe's client is not the host's client, and its resolved staleness window is 300,000 ms, not 30,000 ms |
| query-cache-008 | query-defaults-stale-and-retry | Inspect a freshly constructed client's resolved default query options | Staleness window is 300,000 ms and retry count is `1` |
| query-cache-009 | resource-gc-time-constant | Read the exported resource-cache retention constant | `1,800,000` (30 minutes) |
| query-cache-010 | resource-key-gc-time-pinned | Inspect the resolved defaults for a key beginning with each configured long-retention prefix (by default `['resource-list', ...]` and `['resource-item', ...]`) on a freshly constructed client | Both resolve their retention time to the resource-cache retention constant; a key under none of the configured prefixes resolves the client's unpinned default instead |
| query-cache-011 | browser-client-lazy-construction | Call the singleton cache accessor a first time in the browser, then a second time | The cache-client factory and the session-watch guard each run exactly once, on the first call only |
| query-cache-012 | session-watch-initial-subject | With a valid access token for subject `'user-1'` already stored, trigger the first browser call to the singleton cache accessor | The internal last-seen subject is initialized to `'user-1'` |
| query-cache-013 | session-change-clears-on-subject-change | With the singleton already constructed for subject `'user-1'`, change the stored token to subject `'user-2'` and invoke the session-change notification | The browser singleton's cache is cleared and the last-seen subject becomes `'user-2'` |
| query-cache-014 | session-refresh-does-not-clear | With the singleton already constructed for subject `'user-1'`, refresh the token for the SAME subject `'user-1'` and invoke the session-change notification | The cache is NOT cleared |
| query-cache-015 | cross-tab-session-watch | With the singleton constructed for subject `'user-1'`, dispatch a cross-tab storage-change notification (simulating another tab writing subject `'user-2'`'s token) without ever invoking the session-change notification directly | The same comparison runs and clears the cache exactly as vector 013 |
| query-cache-016 | provider-uses-singleton | Render the cache provider component and inspect the client it passes to its underlying cache-provider wrapper | It is exactly the singleton cache accessor's current return value |
| query-cache-017 | batch-sequential, batch-invalidate-at-end | Run three items that all succeed, with an invalidation key | Results ok, ok, ok in order; `done` 3; the key invalidated once |
| query-cache-018 | batch-halt-on-failure | The second of three items fails, then the caller stops | Run ends with one ok and one failed; the third is never performed |
| query-cache-019 | batch-empty-is-no-run | Run zero items | State stays idle |
| query-cache-020 | batch-single-flight | Start a second run while the first is halted | The second run is ignored |
| query-cache-021 | batch-halt-on-failure | The second of three items fails, then the caller continues | The third item is performed; results are ok, failed, ok; `done` is 2; the run ends |
| query-cache-022 | batch-release-on-reset | The second of three items fails, the run is halted, then `reset()` is called (or the owner unmounts) | The halted run is released as if stopped: the third item is never performed, the run reaches its end, and the invalidation key is invalidated; after `reset()` the run's results and error are cleared and the state is not running |
| query-cache-023 | batch-invalidate-at-end | The second of three items fails, then the caller stops, with an invalidation key | The key is invalidated once after the stop, even though the run did not complete |
| query-cache-024 | persistence-allowlist | Ask whether queries under a listed prefix, an unlisted one, a non-string head and each never-persisted prefix may be persisted | Listed: yes; unlisted, non-string and never-persisted: no |
| query-cache-025 | persistence-allowlist | Ask the same for resource-list and resource-item keys under kept and denied resource cache keys, and with no cache key | Kept keys: yes; every denied key, and a missing one: no |
| query-cache-026 | persistence-allowlist | Ask for an unsettled or failed query, undefined data, and data holding a map, a set or a date | No in each case; plain JSON data: yes |
| query-cache-027 | persistence-opt-in, persistence-save-on-watch | Write an allowlisted query and wait past the throttle, then configure and write again | Nothing is stored before configuration; afterwards the subject's entry is stored with the full buster |
| query-cache-028 | persistence-opt-in | Configure twice with the same buster before the browser singleton exists, then build it | The stored entry is restored into the new client |
| query-cache-029 | persistence-opt-in | Configure with no interactive host environment | Persistence stays off |
| query-cache-030 | persistence-restore-checks | Restore an entry under the subject's key written for another subject | It is deleted and nothing is hydrated |
| query-cache-031 | persistence-restore-checks, persistence-buster | Restore an entry written under an older host buster | It is deleted and nothing is hydrated |
| query-cache-032 | persistence-restore-checks | Restore an entry older than the maximum age | It is deleted and nothing is hydrated |
| query-cache-033 | persistence-restore-checks, persistence-pins-lifetime | Restore the subject's own current entry | Its queries are hydrated, and persisted prefixes resolve their retention to the maximum age |
| query-cache-034 | persistence-follows-session | Change from subject `'user-1'` to `'user-2'` with both entries stored, then wait past the throttle | `'user-1'`'s entry is deleted and stays deleted; `'user-2'`'s queries are hydrated |
| query-cache-035 | persistence-follows-session | Change subject through the cross-tab storage notification | The previous subject's entry is deleted |
| query-cache-036 | persistence-follows-session | Sign out with two entries stored, then write a query and wait past the throttle | The store is empty, the memory cache is cleared, and nothing more is written |
| query-cache-037 | hooks-re-exported | Seed the singleton, then render a component using the re-exported query hook under the cache provider | The hook returns the seeded data, the consumer accessor returns the singleton, and neither the client-reading hook nor the library's provider is exported |
| query-cache-045 | hooks-re-exported | Compare the query module's runtime exports with the library's | Every listed hook, helper, component, class and hydration function is the library's own value; the client-reading hook, the provider, the context object and the restoring-state provider are absent |
| query-cache-038 | provider-test-client | Render one cache provider given a test client and one given none, and read the context under each | The first hands down the test client; the second hands down the browser singleton |
| query-cache-039 | persistence-sweep | Configure with the subject's entry and another subject's entry stored | The other entry is deleted; the subject's entry is kept and hydrated |
| query-cache-040 | persistence-sweep | Configure with no signed-in subject and an entry stored | The store is emptied |
| query-cache-041 | persistence-sweep | Sign in from no subject before persistence is configured, then configure, with another subject's entry stored | Nothing is deleted before configuration; afterwards the other entry is deleted and the new subject's is kept |
| query-cache-042 | persistence-sweep | With persistence on and no subject, store another subject's entry, then sign in | The other entry is deleted |
| query-cache-043 | persistence-pins-lifetime | Turn persistence on and read the retention of resource-list and resource-item keys (one denylisted) and of a non-resource persisted prefix | The resource keys keep the resource-cache retention constant; the other resolves to the maximum age |
| query-cache-044 | persistence-restore-checks | Restore the subject's current entry holding an allowlisted query, a denylisted resource key, a never-persisted prefix and an unlisted prefix | Only the allowlisted query is hydrated |
| query-cache-046 | persistence-server-importable | Read the server-safe persistence entry, then configure persistence through it | It carries no client-only marker, its constants are real values, and the query module reports persistence configured |
| query-cache-047 | prefix-defaults-merge | Turn persistence on, then pin a pushed staleness function on resource-list; read the prefix's defaults | Both the retention and the staleness function are present |
| query-cache-048 | pushed-stale-time | Pin a staleness function returning 1,800,000 ms on a prefix, then switch it to return the default staleness constant | A query under the prefix resolves to 1,800,000 ms, then to 300,000 ms |
| query-cache-049 | server-render-client, render-time-binds-use-consumer-accessor | With no interactive host environment, render the toolkit's item, list, workspace-rows and workspace-ecosystem hooks to a string under one cache provider, after writing each one's key through the consumer accessor (test "every toolkit hook under the provider reads what was written to its client") | Every hook renders the written value |
| query-cache-050 | server-render-client | With no interactive host environment, read the consumer accessor in two components of one render and inside a nested cache provider (test "hands every hook in one render the same client, and a nested provider reuses it") | All three are the identical client |
| query-cache-051 | server-render-client | Render the same tree to a string twice, the first time writing a value through the consumer accessor (tests "never shares a client between two renders" and "does not leak one render seed into the next") | The two renders see different clients; the second does not see the first's value |
| query-cache-052 | server-render-client | With no interactive host environment, render a cache provider given a client (test "honours a client passed to the provider") | The consumer accessor under it returns that client |
| query-cache-053 | hook-usable-without-provider, server-render-client | With no interactive host environment and no provider of any kind, render a component that reads the consumer accessor (test "renders a hook with no provider above it without throwing, on a fresh client") | It renders without throwing, on a client that holds no entries |
| query-cache-055 | persistence-save-on-watch, persistence-restore-checks | Restore the subject's own current entry, written an hour ago, change nothing, and wait past the throttle | Its queries are hydrated, nothing is written, and the stored entry keeps its timestamp |
| query-cache-054 | hook-ignores-ancestor-context, provider-uses-singleton | In the browser, read the consumer accessor under the cache provider, with no provider, and under a host's own provider holding another client (test "is the singleton under a ToolkitQueryProvider, with none, and under a foreign provider") | All three are the browser singleton |
## Edge Cases

- **Null/empty input**: the session-watch guard's initial last-seen subject
  MUST be nothing when reading the token's subject claim returns nothing at
  singleton-construction time — no signed-in principal. A later sign-in (the
  subject moving from nothing to a non-null value) MUST be treated as an
  ordinary subject change by the comparison callback's equality check, which
  carries no null-special-case, and so MUST also clear the cache.
- **Boundary values**: this component exposes no caller-adjustable numeric
  input with a valid range; the resource-cache retention constant
  (1,800,000 ms), the default staleness window (300,000 ms), and the retry
  count (`1`) are hardcoded constants in the cache-client factory, not
  boundaries on a caller-supplied value.
- **Concurrent access**: every rendering shape this component's own tests
  cover — nested cache provider components, two sibling cache-provider
  trees, and the consumer accessor with no provider at all — MUST resolve to
  the SAME browser singleton, never a second independently constructed
  client. A call to the singleton cache accessor that re-enters synchronously
  while the singleton is under construction MUST see the browser singleton
  already assigned, because the assignment on the line before the
  session-watch guard runs completes, in the runtime's single-threaded
  execution model, before any re-entrant call can execute — this is a fact
  about that execution model, not a race the code guards against
  separately. Two browser tabs of the same origin changing the signed-in
  principal at overlapping times MUST each independently clear their own
  tab's cache: the tab that wrote the change via its own session-change
  path, and every other tab of that origin via the cross-tab storage-change
  notification.
- **Error states**: this component calls no network, file-system, or
  database dependency of its own — its only external calls are reading the
  token's subject claim, session-change subscription, registering the
  cross-tab storage-change listener, and cache-client construction, none of
  which this component's tests or the authentication client's ([adhsdk.ingredient.data.services.auth.auth-client](cookbook:3ea9329e-5acc-4c43-b5ce-bb8c50570104)) own
  documented contract for reading the token's subject claim (guaranteed to
  return nothing rather than throw on a malformed token) show as failing.
  This component therefore defines no dependency-failure path of its own; a
  downstream query's network failure is documented by the spec for that
  query (e.g. [adhsdk.ingredient.data.services.resource-data](cookbook:ec6e6ca5-8780-4ce2-8b3a-087adc50ed35)), not here.
- **Offline/disconnected state**: the cache-client factory sets one default
  retry policy (a single retry) applied to every query built on the
  singleton cache accessor, but this component implements no
  network-reachability detection, reconnect listener, or offline queue of
  its own, and leaves the underlying cache library's own default
  reconnect-triggered refetch behavior unmodified. A caller needing offline
  resilience beyond one retry MUST layer it on its own query function, not
  on this shared client.


- **A throttled write pending when the user changes**: the stopped run's
  storage write is a no-op, so a write queued for the previous subject cannot
  re-create the entry the change just deleted.
- **A restore in flight when the user changes**: the restore checks the run is
  still live in the same step as the hydrate and drops its rows otherwise.
- **An entry under the right key for the wrong subject**: treated as unreadable
  and deleted.
- **A blob holding a key a later release denies**: written before the key was
  denied, under a buster nobody changed. Restore filters every query through
  the current rules, so the denied key is dropped rather than hydrated.
- **A sign-out whose deletion never commits**: the page navigates away in the
  same tick, or the tab that saw the sign-out never configured persistence. The
  entry is left on the device until the next configured load of the origin,
  which sweeps every entry but the signed-in subject's (all of them, with no
  one signed in).
- **A first write racing the restore**: the subscription starts only after the
  restore settles, so an emptier cache never overwrites the stored entry before
  it is read.
## Configuration

| Option | Type | Default | Description |
|--------|------|---------|-------------|
| The resource-cache retention constant | exported constant | `1,800,000` ms (30 min) | Retention time every query entry under a long-retention key prefix uses, pinned by the cache-client factory |
| The long-retention key prefixes | list of cache-key prefixes, fixed in the cache-client factory | `resource-list`, `resource-item` | The key prefixes whose entries are pinned to the retention constant; these are the keys the resource-data component writes, and a host with different resource key names changes this list rather than the requirement |
| The default staleness window | exported constant, used by the cache-client factory | `300,000` ms (5 min) | Client-wide default staleness for every query built on this client |
| The default retry count | hardcoded in the cache-client factory | `1` | Client-wide default retry count for every query built on this client |
| The mounted subtree | required prop of the cache provider component | none (required) | Subtree the provider mounts its underlying cache-provider wrapper around |
| The test client | optional prop of the cache provider component, for tests only | the browser singleton | A client to hand down instead of the singleton, so a test gets an isolated cache without the library's own provider |

None of these values is exposed through a caller-facing setter (no
configuration function exists in this component, unlike the [adhsdk.ingredient.data.services.resource-data](cookbook:ec6e6ca5-8780-4ce2-8b3a-087adc50ed35)
ingredient's own configuration entry point); changing any of them requires
editing the source module itself.


### Persistence

| Option | Type | Default | Description |
|--------|------|---------|-------------|
| The host's buster | required field of the persistence configuration entry point | none | The host's release; a change empties every device's persisted cache |
| The cache-schema number | exported constant | `1` | The toolkit's half of the buster; raised when a persisted key's or value's shape changes |
| The store name | exported constant | `adh-query-cache` | The device store (database and object store) the entries live in |
| The maximum age | exported constant | `86,400,000` ms (24 h) | Oldest entry restore accepts, and the retention pinned on persisted prefixes other than the resource-data ones |
| The write throttle | fixed | `1,000` ms | At most one write per second |
| The persisted prefixes | exported list | see Platform Notes | Query-key first elements that may be persisted |
| The never-persisted prefixes | exported list | see Platform Notes | First elements never persisted, checked before the allowlist |
| The resource cache-key denylist | exported list of patterns | see Platform Notes | Resource cache keys never persisted |
## Deep Linking

Not applicable: this component defines no app URL scheme, platform
deep-link registration, or inbound-URL parsing of any kind.

## Localization

Not applicable: this component renders no user-facing text. Its only
string literals are the default internal cache-key prefixes (see Configuration) and the name of the cross-tab storage-change event it
listens for, none of which is user-facing.

## Accessibility Options

Not applicable: this module renders no UI and defines no Reduce Motion,
Increase Contrast, or Differentiate-Without-Color behavior.

## Feature Flags

Not applicable: no part of this component defines or reads a feature-flag
key; every conditional path (whether an interactive host environment is
present, whether the browser singleton is already set, whether the subject
changed) is derived from the runtime environment or stored session state,
never from a flag this module owns.

## Analytics

Not applicable: this component emits no client-side analytics or
product-telemetry event, and calls no reporting sink of its own.

## Privacy

- **Data collected**: This component collects no new personal data. It
  reads the already-stored access token's subject claim, via reading the
  token's subject claim (documented by [adhsdk.ingredient.data.services.auth.auth-client](cookbook:3ea9329e-5acc-4c43-b5ce-bb8c50570104)),
  solely to compare it against the previously seen value; it never displays,
  re-derives, or persists that claim itself.
- **Storage**: The last-seen subject lives in an in-memory, module-scope
  variable — never written to a persistent or session-scoped client-side
  store, or a cookie, and gone the moment the page/module is reloaded. The
  cache entries under the long-retention key prefixes this client governs live
  only in the in-memory query cache.
- **Transmission**: This component makes no network call of its own.
- **Retention**: The last-seen subject persists only for the life of the
  browser tab holding the module; the entire query cache it guards is
  discarded outright the instant the signed-in principal changes — the
  mechanism that keeps a second principal on a shared machine from ever
  reading rows cached under the first.

- **Persistence (opt-in)**: when a host turns it on, an allowlisted slice of the
  cache is written to the device's IndexedDB, one entry per signed-in subject,
  for at most 24 hours. Secrets, tokens, credentials, operator and support
  data, the account's own security records, and other people's personal data
  (an ecosystem's customers, email lists, billing, registry submissions) are
  never written. A change of user deletes the previous user's entry; sign-out
  deletes every entry. That deletion is best-effort (a sign-out that leaves the
  page can abort it), so every configured load of the origin also sweeps the
  store, deleting every entry but the signed-in user's.
## Logging

Not applicable: this component contains no logging call of any kind.

## Platform Notes

- **React/Web**: This is the reference implementation. `useBatchRun` is in
  `src/query/use-batch-run.ts` and exported from `@adh-sdk/data/query`; it reads
  the context's client through `useQueryClient`, like the feature panes' own hooks.
  `@tanstack/react-query` v5's `QueryClient`/`QueryClientProvider`/
  `useQueryClient` back the cache and its React binding; a module-scope
  `let` binding backs the one-per-tab singleton; `window.addEventListener
  ('storage', ...)` backs the cross-tab session watch;
  `@adh-sdk/auth/client`'s `onSessionChange`/`readTokenSubject`
  supply the same-tab session signal and the principal comparison value.
- **SwiftUI**: A `final class` or `actor`-isolated cache
  object (an `NSCache`- or `Dictionary`-backed store keyed the same way the
  react-query keys are) held as a singleton (a static property, or an
  `EnvironmentObject`/`ObservableObject` injected once at the app's root)
  replaces the module-scope `QueryClient`; `NotificationCenter.default`
  (posting and observing a custom notification name) or a Combine
  `PassthroughSubject` replaces `onSessionChange`; there is no
  same-origin-other-tab analog to port, since an Apple app is a single
  process — a second window of the same app sharing the cache singleton
  in-process already covers that case without any storage-event equivalent.

- **AppKit / UIKit**: Same design as SwiftUI: a `final class` or `actor`-isolated cache singleton replaces the module-scope `QueryClient`, `NotificationCenter` or a Combine `PassthroughSubject` replaces `onSessionChange`, and a second window of the same app already shares the singleton in-process, so no storage-event equivalent is needed.

- **Compose / Android**: A Kotlin `object` (Kotlin's own module-scope
  singleton) holding a `MutableStateFlow`- or coroutine-`Deferred`-backed
  cache map replaces the `QueryClient` singleton; a `SharedFlow`/`Channel`
  emitted on sign-in/sign-out/refresh replaces `onSessionChange`; as with
  Apple, there is no cross-tab analog to port on a single-process Android
  app.
- **WinUI 3**: A cache service — `Microsoft.Extensions.Caching.Memory`'s
  `IMemoryCache`, or a hand-rolled `ConcurrentDictionary`-backed store keyed
  identically to the react-query keys — registered as a DI `Singleton` (via
  `IServiceCollection.AddSingleton`) is the idiomatic replacement for the
  module-scope `QueryClient`, constructed once at app startup rather than
  lazily on "first browser call" (a WinUI 3 app has no server/browser split
  to distinguish; every launch is the "browser" case). A C# `event` (or an
  `IObservable<Unit>` via `System.Reactive`, to avoid the listener-leak a
  `WeakEventManager` exists to prevent) raised by the same code that writes
  or clears the stored tokens replaces `onSessionChange`; the handler MUST
  apply the identical "compare the subject, only clear on an actual change"
  guard this ingredient's comparison callback implements here, so a token
  refresh for the same signed-in user does not needlessly discard the
  cache. There is no `window` `'storage'`-event equivalent for a
  single-process WinUI 3 app; if the app supports multiple top-level
  windows in one process, they already share the one DI-scoped singleton
  in-process, so no cross-window signal is needed at all — a genuinely
  separate-process scenario (e.g. a companion process) would instead need
  an explicit IPC channel, which has no counterpart in this source.


### Persistence on the web

`configureQueryPersistence({ buster })` in `@adh-sdk/data/query`
(`src/query/persist.ts`). The persistence API and its constants also ship from
`@adh-sdk/data/query-persist` (`src/query-persist/index.ts`), which has no
`"use client"`, so a Next.js server component gets real values rather than
client references; `@adh-sdk/data/query` is `"use client"`, and its react-query
re-exports are for client components only. Both entries share one
`persist.ts` module state through the build's split chunk. Storage is idb-keyval with a custom store; writes use
`persistQueryClientSubscribe` and `createAsyncStoragePersister` from TanStack's
persist packages, pinned to the same version as query-core. The persisted
prefixes, the never-persisted prefixes and the resource cache-key denylist are
exported as `PERSISTED_QUERY_PREFIXES`, `NEVER_PERSISTED_QUERY_PREFIXES` and
`RESOURCE_CACHE_KEY_DENYLIST`; the audit of every resource cache key sits in the
comment above the denylist.
## Reference Implementations

| Platform | Location | Conformance |
|----------|----------|-------------|
| web | `packages/web/packages/data/src/query/index.tsx` | confirmed (1.7.0) |
| web | `packages/web/packages/data/src/query/use-batch-run.ts` | confirmed (1.7.0) |
| web | `packages/web/packages/data/src/query/__tests__/toolkit-query-provider.test.tsx` | confirmed (1.7.0) |
| web | `packages/web/packages/data/src/__tests__/query-client.test.tsx` | confirmed (1.7.0) |
| web | `packages/web/packages/data/src/query/persist.ts` | confirmed (1.7.0) |

## Design Decisions

**Decision**: The browser `QueryClient` is held in a module-scope `let`
binding rather than component state, and is constructed lazily on the first
browser call to `getToolkitQueryClient()` rather than eagerly at module
load.
**Rationale**: The Next.js App Router folds a dynamic route segment's value
into React's remount key, so a component-state client is destroyed and
rebuilt — with an empty cache — on every same-segment navigation; a
module-scope client outlives that remount. Lazy construction means the
server bundle importing this module never allocates a browser client it
will never use.
**Approved**: pending

**Decision**: `getToolkitQueryClient()` returns a brand-new client on every
call when `typeof window === 'undefined'`, rather than a server-side
singleton.
**Rationale**: A shared server-side client would leak one request's cached
data into another request's render; a fresh client per call is the only
safe choice for a runtime that may serve concurrent requests from the same
process.
**Approved**: pending

**Decision**: `useToolkitQueryClient()` passes the toolkit singleton
explicitly to react-query's `useQueryClient(client)` rather than relying on
`useContext`/`QueryClientContext` alone.
**Rationale**: Dozens of call sites across `@adh-sdk/*` packages use
this hook, and requiring every one of them to be wrapped in a
`ToolkitQueryProvider` — or trusting that a host's own `QueryClientProvider`
resolves to the toolkit's physical copy of `@tanstack/react-query` rather
than the host's own — would reintroduce exactly the "No QueryClient set" and
silent-cross-copy failures the module's own header comment documents.
**Approved**: pending

**Decision**: `watchSession()` binds `check` to `onSessionChange` once, at
singleton construction, and the unsubscribe function `onSessionChange`
returns is discarded; the `window` `'storage'` listener registered
alongside it is likewise never removed via `removeEventListener`.
**Rationale**: The singleton — and the listener pair that keeps it
correctly scoped to the current principal — is meant to live for exactly as
long as the browser tab holding the module does; there is no earlier point
in that lifetime at which either listener should stop watching, so no
cleanup path exists.
**Approved**: pending

**Decision**: `check` compares `readTokenSubject()`'s value against
`cachedFor` and clears the cache only when they differ, rather than
clearing on every `onSessionChange` notification.
**Rationale**: `onSessionChange` fires identically for a sign-in, a
sign-out, and a same-user token refresh (per `auth-client`'s own documented
contract, which explicitly calls out that a listener doing something
expensive must compare first); clearing unconditionally would wipe the
entire cache — and force every mounted panel to refetch cold — on every
routine token refresh, not only on an actual principal change.
**Approved**: pending

**Decision**: The cross-tab guard subscribes the SAME `check` function to
the `window` `'storage'` event, in addition to `onSessionChange`, rather
than relying on `onSessionChange` alone.
**Rationale**: `onSessionChange` is an in-memory, same-module signal — it
never fires in a second tab of the same origin that did not itself perform
the write. A browser `'storage'` event fires only in tabs that did NOT
write the change, which is exactly the complementary set `onSessionChange`
cannot reach; together the pair cover every tab.
**Approved**: pending

**Decision**: `query/index.tsx` never dehydrates a server-rendered client's
cache into the browser singleton — there is no `dehydrate`/`HydrationBoundary`
call anywhere in this file — so any data fetched while rendering on the
server is discarded, and the browser singleton's first read of the same
key starts from whatever the browser itself holds. The one path that carries
a server read to the browser is the workspace bootstrap's server seed
(`WorkspaceServerSeed`, see the Workspace Bootstrap recipe), which hands the
browser the wire body and hydrates only for the same user.
**Rationale**: This is the direct, and non-obvious, consequence of the
fresh-per-request server client decision above: since a server-rendered
client is never reused, nothing exists at the point a request finishes to
hand its data to a later browser singleton that did not exist yet. A
developer reading only the browser-side singleton behavior could otherwise
expect server-fetched data to "already be there" on first paint.
**Approved**: pending

**Decision**: During a server render the provider pins one client in
component state (made once, on its first render) and publishes it through
the library's context, and the consumer accessor reads that context on the
server only.
**Rationale**: `getToolkitQueryClient()` answers every server call with a new
client, so before this each hook in a server render bound a client of its
own, and a server component's seed could reach none of them. Pinning one
client per provider instance keeps one render's data in one client and
shares nothing between renders; reading context on the server only leaves
the browser exactly as it was (the singleton, whatever a host mounts). A
nested provider reuses the enclosing one's client, whoever made it, so a
seed written under the outer provider is visible under the inner one.
(workspace-load-perf phase 7.)
**Approved**: pending

**Decision**: The long-retention cache-key prefixes are fixed in the cache-client factory and not exposed through a caller-facing setter.
**Rationale**: The two default prefixes name the entries the resource-data component writes, and the factory applies them directly, so a host with different key names must edit the source; the requirement is stated over "configured prefixes" so the behavior survives that change. Closing the gap would take a configuration entry point (for example a factory option) that the resource-data component and this one share.
**Approved**: pending


**Decision**: The query module re-exports the cache library's hooks and classes, and hosts import them from it instead of keeping their own copy.
**Rationale**: Two copies of the library mean two contexts and two caches. A host's invalidation then silently misses every toolkit query, its cache is never cleared on a change of user, and it is never persisted. One copy, reached through one module, removes the class of bug rather than one instance of it. The client-reading hook is left out so a host cannot resolve a different client than the toolkit's, and the library's provider is left out so a host cannot publish its own client into the toolkit's context; the toolkit's cache provider is the only provider, and its optional client exists for tests.
**Approved**: pending

**Decision**: Persistence is opt-in per host, allowlisted by key, and denylisted inside the resource-data keys.
**Rationale**: Writing to the device is a privacy decision a host makes, not a library default. An allowlist means a new query stays in memory until someone decides it may be stored. Inside the resource-data keys, which hold most of the toolkit's data, the cache keys holding secrets, tokens or other people's personal data are denied by name, with the audit beside the list in the source.
**Approved**: pending

**Decision**: Restore is implemented in the component rather than with the persistence library's restore helper; writes use the library's subscriber and storage persister.
**Rationale**: The read is asynchronous and the signed-in subject can change while it is in flight. The check that the restore's subject is still the live one has to run in the same synchronous step as the hydrate, and the library's helper puts microtask hops between them. The library's rules (maximum age, buster, delete on discard) are kept.
**Approved**: pending
## Compliance

| Check | Status | Category |
|-------|--------|----------|
| should-separate-ui-logic-and-data ([adc.principle.separation-of-concerns](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/1357be12-5a58-4143-a570-849c114770c5)) | passed | Best Practices |
| must-unit-test-business-logic ([adc.guideline.implementing.testing.testing](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/42220186-4305-45cd-8e7d-a8d1172b6fbd)) | passed | Best Practices |
| [adc.guideline.implementing.networking.caching](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/3416a359-e01c-40b2-8876-4a8634d4395e) | passed | Performance |
| should-fail-gracefully-in-production-loudly-in-debug ([adc.principle.fail-fast](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/425271ea-92b6-4df6-9a83-94795f1be377)) | passed | Reliability |
| must-detect-corrupt-data ([adc.guideline.implementing.security.input-validation](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/4ca8a3d5-cdcc-4f74-a2ec-3a198608b419)) | passed | Reliability |
| should-collect-only-what-is-needed ([adc.guideline.implementing.security.privacy](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/29057cf0-a38b-4c35-8b8b-52e12bf54784)) | passed | Privacy and Data |

`should-separate-ui-logic-and-data` **passed**: this file is pure data-layer
infrastructure — a cache client, a provider, and a subscription guard — with
no presentation code and no domain-specific fetch logic of its own; every
concrete query lives in a sibling file (see [adhsdk.ingredient.data.services.resource-data](cookbook:ec6e6ca5-8780-4ce2-8b3a-087adc50ed35) and the other data components that consume this client). `must-unit-test-business-logic` is **passed**: `query-client.test.tsx`, `toolkit-query-provider.test.tsx` and `use-batch-run.test.tsx` assert all 23 conformance vectors, including `watchSession`'s initial subject capture, compare-then-clear guard and cross-tab `'storage'` listener (vectors 012-015) and the batch runner (vectors 017-023).
`caching` **passed**: this file is the single place that defines
the shared invalidation policy (5-minute `staleTime`, single retry, a
30-minute `gcTime` pinned by key prefix so a prefetch or a post-write
`setQueryData` survives as long as an observed read) every toolkit query
inherits, plus the whole-cache invalidation on principal change; the actual
remote fetches these policies govern are documented by the specs for the
queries that make them. `should-fail-gracefully-in-production-loudly-in-debug` **passed**: the module tolerates
every unpredictable-state shape its own tests exercise — server vs. browser
execution, a provider nested inside another, sibling providers, no provider
at all, and a host's own differently-configured `QueryClientProvider` —
without ever throwing or adopting the wrong client. `must-detect-corrupt-data`
**passed**: `watchSession`'s whole-cache clear on a principal change is
exactly a corrupt-data guard — it exists specifically to stop a second
signed-in principal from reading data cached under the first, and it is a
second, independent layer against that on top of the tenant-keyed cache
segments the resource-data ingredient describes. `should-collect-only-what-is-needed` **passed**: the
only identity value this file reads, `readTokenSubject()`'s `sub` claim, is
held only in an in-memory comparison variable and is never persisted,
transmitted, or exposed beyond that comparison.

`must-detect-corrupt-data` and `should-collect-only-what-is-needed` are **passed** because both rest on `watchSession`, whose behavior (vectors 012-015) is now tested.
## Change History

| Version | Date | Author | Summary |
|---------|------|--------|---------|
| 1.7.1 | 2027-01-01 | Mike Fullerton | Compliance cites guideline rules in place of the retired compliance checks |
| 1.7.0 | 2026-12-03 | Mike Fullerton | persistence-save-on-watch: when persistence starts watching a subject's cache after its restore, it saves the entry once if the cache already holds a persistable query, so a query that settled during the restore is not left unsaved (vector 027) |
| 1.6.0 | 2026-12-03 | Mike Fullerton | One query client per server render: the provider pins one client for the render (an enclosing provider's, else a new one), the consumer accessor reads it on the server only, and every render-time bind goes through the consumer accessor; the browser is unchanged; vectors 049-054. |
| 1.5.0 | 2026-12-03 | Mike Fullerton | The default staleness window is exported; prefix pins merge rather than replace; the pushed-staleness pin for the workspace change stream |
| 1.4.0 | 2026-12-03 | Mike Fullerton | Host-facing react-query re-exports, and opt-in IndexedDB persistence of an allowlisted slice of the cache |
| 1.3.0 | 2026-11-13 | Mike Fullerton | useBatchRun moves to @adh-sdk/data/query, shared by the admin console and the hub |
| 1.2.1 | 2026-10-04 | Mike Fullerton | Hub framing removed: vector ids take this spec's own name, and the ADH host's default names move to Platform Notes as the web implementation's shipped values. |
| 1.2.0 | 2026-10-04 | Mike Fullerton | Make the long-retention cache-key prefixes configuration instead of hard-coded ADH keys; drop ADH-specific references. |
| 1.1.0 | 2026-09-27 | Mike Fullerton | Platform-neutral description; platform specifics in Platform Notes; moved to data/services/. |
| 1.0.1 | 2026-09-25 | Mike Fullerton | Moved into the library cookbook; added Reference Implementations. |
| 1.0.0 | 2026-09-24 | Mike Fullerton | Initial recipe. |
