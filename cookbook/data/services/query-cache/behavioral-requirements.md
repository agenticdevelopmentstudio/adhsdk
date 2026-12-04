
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
