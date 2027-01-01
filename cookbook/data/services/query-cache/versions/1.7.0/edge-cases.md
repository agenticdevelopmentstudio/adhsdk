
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
