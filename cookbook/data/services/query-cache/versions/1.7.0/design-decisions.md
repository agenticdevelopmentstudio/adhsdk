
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
