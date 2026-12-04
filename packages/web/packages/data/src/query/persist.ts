// Persistence for the toolkit's query cache: what the hub paints from on a return visit.
//
// OPT-IN PER HOST. Nothing here runs until a host calls `configureQueryPersistence`; a host that
// never calls it never opens IndexedDB, so no other site starts writing to the device.
//
// WHERE: IndexedDB through idb-keyval, in a store of its own (`adh-query-cache`), one entry per
// signed-in user under `rq:<sub>`. The entry is TanStack's `PersistedClient` wrapped in an envelope
// that also names the `sub` it was written for.
//
// HOW: writes go through `persistQueryClientSubscribe` and `createAsyncStoragePersister` (throttled
// to one a second), both pinned to the same query-core as the client (see the package.json
// comment). Restore is done here rather than by `persistQueryClientRestore`, for one reason: the
// read is asynchronous, the signed-in user can change while it is in flight, and the check "is
// this session still the live one" has to sit in the SAME synchronous step as `hydrate`. TanStack's
// restore puts microtask hops between its last await and its hydrate, which is a window for the
// previous user's rows to land in the next user's cache. The rules are TanStack's: a blob that is
// expired, busted, unreadable or written for someone else is deleted, never hydrated.
//
// CLEANUP does not depend on the sign-out wipe. That wipe is fire-and-forget, a sign-out that
// navigates the page away in the same tick can abort it, and a tab that never configured
// persistence does not run it at all. So every time a configured tab binds a subject — at attach,
// at configure, and on every change of user — it SWEEPS the store: every `rq:*` entry that is not
// the current subject's is deleted, and with no subject the store is emptied. The current
// subject's own entry is aged by restore, which reads its timestamp and deletes it past
// PERSIST_MAX_AGE. A device a user signed out of is therefore cleaned by the next configured load
// of this origin, whoever signs in.
//
// WHAT: an allowlist on `queryKey[0]` (a key nobody listed stays in memory), a denylist on the
// resource cache key inside `resource-list` / `resource-item`, and only plain-JSON values.

import { hydrate, type Query, type QueryClient, type QueryKey, type StaleTime } from "@tanstack/react-query";
import {
  persistQueryClientSave,
  persistQueryClientSubscribe,
  type PersistedClient,
  type Persister,
} from "@tanstack/query-persist-client-core";
import { createAsyncStoragePersister } from "@tanstack/query-async-storage-persister";
import { clear, createStore, del, delMany, get, keys, set, type UseStore } from "idb-keyval";

/**
 * The toolkit's half of the buster. Bump it whenever the SHAPE of a persisted query's data or key
 * changes in this package, so a device never hydrates rows a new build cannot read. The host's half
 * (its release) is appended by `configureQueryPersistence`.
 */
export const TOOLKIT_CACHE_SCHEMA = 1;

/** The IndexedDB database (and its one object store) the persisted cache lives in. */
export const QUERY_CACHE_STORE_NAME = "adh-query-cache";

/** How old a persisted entry may be and still be restored. */
export const PERSIST_MAX_AGE = 24 * 60 * 60 * 1000;

/** At most one write to IndexedDB per this many milliseconds. */
export const PERSIST_THROTTLE_MS = 1000;

/** The entry one user's cache is stored under. */
export function persistedEntryKey(sub: string): string {
  return `rq:${sub}`;
}

const CHANGED_MARKER_ROOT = "rq-changed:";

/** The localStorage prefix of one user's change markers. The subject is encoded, so no `:` in it
 *  can make one user's prefix a prefix of another's. */
export function changedMarkerPrefix(sub: string): string {
  return `${CHANGED_MARKER_ROOT}${encodeURIComponent(sub)}:`;
}

/**
 * The localStorage key under which one user's latest known change to one persisted query is
 * stamped (see {@link markChanged}).
 *
 * WHY: the IndexedDB write is throttled to one a second and nothing flushes it when the page
 * unloads, so a reload right after a change restores the entry from BEFORE it. Hydrated queries
 * keep their stored `dataUpdatedAt`, which is inside the client's five-minute `staleTime`, so
 * without this the page would paint the pre-change rows and keep them for minutes. localStorage is
 * written synchronously, so this stamp cannot lag the way the entry can.
 *
 * WHAT: per query, the `dataUpdatedAt` an answer must be at least as new as to be current. Restore
 * doubts a hydrated query only when the answer the entry holds for it is older than its stamp, so
 * - one change re-reads that one query, not everything the entry hydrated;
 * - the comparison is with the query's own answer, never the entry's write time, so a later write
 *   from another tab that never saw the change (old rows, newer timestamp) is still doubted, and an
 *   entry whose writes keep failing re-reads only the queries that really changed since.
 * One key per query (rather than one map per user) so two tabs stamping at once cannot lose each
 * other's stamp in a read-modify-write.
 */
export function changedMarkerKey(sub: string, queryHash: string): string {
  return `${changedMarkerPrefix(sub)}${queryHash}`;
}

// localStorage can be absent or throw (a disabled or full store, a sandboxed frame): the marker is
// best-effort, and without it restore behaves exactly as it did before the marker existed.
function markChanged(sub: string, queryHash: string, currentFrom: number): void {
  try {
    globalThis.localStorage?.setItem(changedMarkerKey(sub, queryHash), String(currentFrom));
  } catch {
    // Best-effort.
  }
}

/**
 * One user's stamps, by query hash. A stamp is kept for PERSIST_MAX_AGE, the longest an entry is
 * restored, and deleted on the way once older, so the stamps of writes that did land do not pile
 * up in localStorage.
 */
function readChanged(sub: string): ReadonlyMap<string, number> {
  const changed = new Map<string, number>();
  try {
    const ls = globalThis.localStorage;
    if (!ls) return changed;
    const prefix = changedMarkerPrefix(sub);
    const oldest = Date.now() - PERSIST_MAX_AGE;
    const expired: string[] = [];
    for (let i = 0; i < ls.length; i++) {
      const k = ls.key(i);
      if (k === null || !k.startsWith(prefix)) continue;
      const at = Number(ls.getItem(k));
      if (!Number.isFinite(at) || at < oldest) expired.push(k);
      else changed.set(k.slice(prefix.length), at);
    }
    for (const k of expired) ls.removeItem(k);
  } catch {
    // Best-effort.
  }
  return changed;
}

/** Remove the markers of every user but those in `keep` (every marker when `keep` is empty). */
function sweepChangedMarkers(keep: ReadonlySet<string>): void {
  try {
    const ls = globalThis.localStorage;
    if (!ls) return;
    const keepPrefixes = [...keep].map(changedMarkerPrefix);
    const stale: string[] = [];
    for (let i = 0; i < ls.length; i++) {
      const k = ls.key(i);
      if (k !== null && k.startsWith(CHANGED_MARKER_ROOT) && !keepPrefixes.some((p) => k.startsWith(p))) {
        stale.push(k);
      }
    }
    for (const k of stale) ls.removeItem(k);
  } catch {
    // Best-effort.
  }
}

/**
 * The query-key prefixes (`queryKey[0]`) that are persisted. The workspace topology the shell and
 * rail paint from, and nothing else: a key nobody listed is never written.
 *
 * Each toolkit name was checked against where the key is built:
 *  - `workspaces`, `workspace-rows`: data/src/workspaces.ts (WORKSPACES_QUERY_KEY, WORKSPACE_ROWS_QUERY_KEY)
 *  - `organizations`: data/src/organizations/organizations.ts (ORGANIZATIONS_QUERY_KEY)
 *  - `personas`: features/personas/src/first-read.ts
 *  - `workspace-members`, `workspace-roles`, `workspace-assignments`: features/organizations/src/members-keys.ts
 *  - `ecosystem-feature-flags`: features/ecosystem-config/src/first-read.ts
 *  - `workspace-default-ecosystem`: data/src/ecosystems/use-workspace-default-ecosystem.ts (workspaceDefaultEcosystemKey)
 *  - `workspace-hub-ecosystem`: data/src/ecosystems/use-workspace-hub-ecosystem.ts (workspaceHubEcosystemKey)
 *  - `eco-features`: data/src/ecosystems/ecosystem-features.ts (ecosystemFeatureKeys)
 *  - `resource-list`, `resource-item`: data/src/use-resource-list.ts, use-resource-item.ts — filtered
 *    further by {@link RESOURCE_CACHE_KEY_DENYLIST}
 * and two the hub builds itself (adhubwebsite `api/ecosystems.ts`): `workspace-ecosystems`,
 * `workspace-organization-ecosystem`.
 */
export const PERSISTED_QUERY_PREFIXES: readonly string[] = [
  "workspaces",
  "workspace-rows",
  "organizations",
  "personas",
  "workspace-ecosystems",
  "workspace-organization-ecosystem",
  "workspace-members",
  "workspace-roles",
  "workspace-assignments",
  "ecosystem-feature-flags",
  "workspace-default-ecosystem",
  "workspace-hub-ecosystem",
  "eco-features",
  "resource-list",
  "resource-item",
];

/**
 * Never persisted, whatever else is decided: secrets, tokens, operator and support data, the
 * account's own security and personal records, and the hub's email-list members. Checked BEFORE
 * the allowlist, so adding one of these to it by mistake still writes nothing.
 */
export const NEVER_PERSISTED_QUERY_PREFIXES: readonly string[] = [
  "api-tokens",
  "api-token-scopes",
  "token-principals",
  "status-tokens",
  "ecosystem-server-bags",
  "admin",
  "support",
  "account",
  "profile",
  "auth",
  "audience",
];

/**
 * Resource cache keys (`queryKey[2]` of a `resource-list` / `resource-item` key) that are never
 * persisted: anything holding a secret, a token, a credential or a capability, and anything
 * holding OTHER people's personal data (an ecosystem's customers, email lists, billing).
 *
 * AUDIT (2026-12-03) — every cache key passed to useResourceList, useResourceItem,
 * useResourceItemQuery, useResourceItemWriter, useResourceItemPrefetch, prefetchResourceList,
 * prefetchResourceItem, resourceListQueryKey and resourceItemQueryKey in packages/web/packages
 * (the hub passes none of its own):
 *
 * DENIED
 *  - `billing:context:<ws>`, `billing:<eco>:events|offers|prices|accounts` (`@adh-features/billing`) — billing
 *    and payers' accounts
 *  - `application:<app>:access-tokens` (adh-ecosystem-panes AccessTokensSection) — tokens
 *  - `ecosystem:<eco>:applications` (adh-ecosystem-panes ApplicationsPane) — rows carry a tokens field
 *  - `ecosystem:<eco>:users` (adh-ecosystem-panes UsersPane) — the ecosystem's customers
 *  - `ecosystem:<eco>:access-principal-users`, `ecosystem:<eco>:access-principal-apps`
 *    (authentication AccessPane) — customers, and app principals beside them
 *  - `<target>:access-subjects`, `<target>:access-assignments` (ecosystem-config ProductRolesPane,
 *    teams ItemAccessPanel) — people and who holds what; on an ecosystem target, customers
 *  - `bucket-markdown-rows:…` (adh-ecosystem-panes MarkdownRowsView) — customer rows in a bucket
 *  - `ecosystem:<eco>:integrations` (integrations) — provider configs, which carry secret fields
 *  - `ecosystem:<eco>:integration-connections` (integrations) — linked accounts
 *  - `ecosystem-client-auth`, `application-client-auth` (ecosystem-config) — sign-in configuration
 *  - `signup-list:<eco>` (ecosystem-config SignupListPane) — an email list
 *  - `storage-download-url` (adh-registries EntryPhotoField) — a signed URL is a bearer capability
 *  - `registries/<id>/entries[?status=…]` (adh-registries) — providers' entries and pending
 *    submissions, with their contact details
 *
 * KEPT (the user's own workspace content and configuration, or shared vocabulary)
 *  - `workspaces`, `workspace-prefs`, `workspace-org`, `workspace:default-ecosystem-id`
 *  - route-keyed lists (`/<ws>/projects|registries|teams|products|games|ecosystems`)
 *  - `persona-services` (rows say `hasApiKey`, never the key), `persona-service-templates`,
 *    `personas:mine`, `personas:actable-for-me`, `persona:<id>:user-tools|special-interests|
 *    interest:…:documents`, `persona-tools:<id>`, `persona-may-act:<id>`, `persona-approvals:<id>`
 *  - `ecosystem:<eco>:buckets`, `bucket:access-groups`, `sets:<eco>`, `feature-catalog`,
 *    `<target>:access-roles`, `<target>:access-features`, `workspace:<ws>:item-access:…`,
 *    `workspace:<ws>:effective-access:…`
 *  - `integrations:providers`, `integrations::personas::<ws>`, `integrations::products::<ws>`
 *  - `realm-config`, `realm-catalog`, `realm:<eco>:event-types`, `game-for-ecosystem`,
 *    `game:<id>:<collection>`
 *  - `registry-my-entry`, `registry-content`, `registry-form`, `registry-services/<id>/<entry>`
 *  - `workspace:<ws>:monitored-site-groups|monitored-sites|iterations|programs|templates`
 *  - `project:projects`, `project:<id>:*`, `program:<id>:projects`, `iteration:<id>:work-items`,
 *    `work-item:<id>:comments|comment-reactions|relations`, `subject-project`
 *  - `notes:<ws>:…`, `docs:<ws>:…`, `research:<ws>:…`
 *  - `team:<id>:members` (colleagues, as `workspace-members` above)
 *
 * A NEW cache key is persisted unless it matches here, so a feature that caches anything listed
 * above in kind must add its key to this list.
 */
export const RESOURCE_CACHE_KEY_DENYLIST: readonly RegExp[] = [
  /^billing:/,
  /:access-tokens$/,
  /^ecosystem:[^:]*:applications$/,
  /^ecosystem:[^:]*:users$/,
  /:access-principal-(users|apps)$/,
  /:access-subjects$/,
  /:access-assignments$/,
  /^bucket-markdown-rows:/,
  /^ecosystem:[^:]*:integrations$/,
  /:integration-connections$/,
  /^(ecosystem|application)-client-auth$/,
  /^signup-list:/,
  /^storage-download-url$/,
  /^registries\/[^/]+\/entries/,
];

const RESOURCE_PREFIXES = new Set(["resource-list", "resource-item"]);

/** Whether a resource cache key may be persisted. */
export function isPersistableResourceCacheKey(cacheKey: unknown): boolean {
  if (typeof cacheKey !== "string") return false;
  return !RESOURCE_CACHE_KEY_DENYLIST.some((re) => re.test(cacheKey));
}

// Memo for `isPlainJson`, by data identity: a query's data object is replaced, never mutated, on
// every update, so one walk per value is enough even though dehydrate runs on every cache event.
const plainJsonMemo = new WeakMap<object, boolean>();

/**
 * Whether `value` survives `JSON.stringify` → `JSON.parse` unchanged in kind: primitives, arrays
 * and plain objects all the way down. A `Map` or `Set` would come back as `{}`, a `Date` as a
 * string, a class instance without its prototype — each a different value than the code reading
 * the cache expects, so a query holding one is not persisted.
 */
export function isPlainJson(value: unknown): boolean {
  return walkJson(value, new Set());
}

function walkJson(value: unknown, path: Set<object>): boolean {
  if (value === null) return true;
  const t = typeof value;
  if (t === "string" || t === "boolean") return true;
  if (t === "number") return Number.isFinite(value as number);
  if (t !== "object") return false; // undefined (as a value), function, bigint, symbol
  const obj = value as object;
  const memo = plainJsonMemo.get(obj);
  if (memo !== undefined) return memo;
  if (path.has(obj)) return false; // a cycle cannot be serialised
  let ok: boolean;
  if (Array.isArray(obj)) {
    path.add(obj);
    ok = obj.every((v) => walkJson(v, path));
    path.delete(obj);
  } else {
    const proto = Object.getPrototypeOf(obj);
    if (proto !== Object.prototype && proto !== null) {
      ok = false;
    } else {
      path.add(obj);
      ok = Object.values(obj).every((v) => v === undefined || walkJson(v, path));
      path.delete(obj);
    }
  }
  plainJsonMemo.set(obj, ok);
  return ok;
}

/** Whether a query key's shape allows it to be persisted: allowlisted, not on the never-list, and
 *  inside `resource-*` not on the cache-key denylist. */
export function isPersistedQueryKey(queryKey: QueryKey): boolean {
  const head = queryKey[0];
  if (typeof head !== "string") return false;
  if (NEVER_PERSISTED_QUERY_PREFIXES.includes(head)) return false;
  if (!PERSISTED_QUERY_PREFIXES.includes(head)) return false;
  if (RESOURCE_PREFIXES.has(head)) return isPersistableResourceCacheKey(queryKey[2]);
  return true;
}

/** The `shouldDehydrateQuery` the persister writes with: a settled success, with data, under a
 *  persisted key, holding plain JSON. */
export function shouldPersistQuery(query: Pick<Query, "queryKey" | "state">): boolean {
  if (query.state.status !== "success") return false;
  if (query.state.data === undefined) return false;
  if (!isPersistedQueryKey(query.queryKey)) return false;
  return isPlainJson(query.state.data);
}

export interface QueryPersistenceOptions {
  /** The host's release (a commit sha or version). A deploy that changes it starts every device
   *  from an empty cache. */
  buster: string;
}

// ── Module state ──────────────────────────────────────────────────────────────────────────────
//
// One browser client, one live user at most. A PersistRun is one user's restore + subscription;
// it is stopped (and can never write again) before the cache it watched is cleared.

interface PersistRun {
  sub: string;
  live: boolean;
  persister: Persister;
  unsubscribe?: () => void;
  unsubscribeMarker?: () => void;
}

let config: { buster: string } | null = null;
let boundClient: QueryClient | null = null;
let boundSubject: string | null = null;
let run: PersistRun | null = null;
let store: UseStore | null = null;

function persistenceAvailable(): boolean {
  return typeof window !== "undefined" && typeof indexedDB !== "undefined";
}

// Lazy: `createStore` opens the database, which must not happen on a host that never opted in.
function idbStore(): UseStore {
  if (!store) store = createStore(QUERY_CACHE_STORE_NAME, QUERY_CACHE_STORE_NAME);
  return store;
}

function fullBuster(): string {
  return `${TOOLKIT_CACHE_SCHEMA}:${config?.buster ?? ""}`;
}

/** What one entry holds: the user it was written for, and TanStack's persisted client. */
interface PersistedEntry {
  sub: string;
  client: PersistedClient;
}

/** A blob that restore must delete rather than hydrate. */
const DISCARD: PersistedClient = { timestamp: 0, buster: "", clientState: { queries: [], mutations: [] } };

function makePersister(r: Pick<PersistRun, "sub" | "live">): Persister {
  return createAsyncStoragePersister({
    key: persistedEntryKey(r.sub),
    throttleTime: PERSIST_THROTTLE_MS,
    storage: {
      getItem: (key) => get<string>(key, idbStore()),
      // A stopped run writes nothing: a throttled write still queued when the user changed would
      // otherwise re-create the entry the change just deleted.
      setItem: (key, value) => (r.live ? set(key, value, idbStore()) : undefined),
      removeItem: (key) => del(key, idbStore()),
    },
    serialize: (client) => JSON.stringify({ sub: r.sub, client } satisfies PersistedEntry),
    deserialize: (text) => {
      const parsed = JSON.parse(text) as Partial<PersistedEntry> | null;
      // Written under this user's key for somebody else (or not by this code at all): never read.
      if (!parsed || parsed.sub !== r.sub || !parsed.client) return DISCARD;
      return parsed.client;
    },
  });
}

/** What the stored entry already holds: each hydrated query's hash, with the `dataUpdatedAt` it
 *  was stored at. Empty when nothing was hydrated. */
type StoredAnswers = ReadonlyMap<string, number>;

const NOTHING_STORED: StoredAnswers = new Map();

async function restore(r: PersistRun, client: QueryClient, buster: string): Promise<StoredAnswers> {
  let blob: PersistedClient | undefined;
  try {
    blob = await r.persister.restoreClient();
  } catch {
    if (r.live) await r.persister.removeClient();
    return NOTHING_STORED;
  }
  // The user changed while the read was in flight: these rows are not the live user's.
  if (!r.live || !blob) return NOTHING_STORED;
  const expired = !blob.timestamp || Date.now() - blob.timestamp > PERSIST_MAX_AGE;
  if (expired || blob.buster !== buster) {
    await r.persister.removeClient();
    return NOTHING_STORED;
  }
  // The write-side rules are applied again on the way in. A toolkit release can deny a key (or a
  // whole prefix) that an older build wrote, and a blob under an unchanged buster would otherwise
  // paint it: only what THIS build would persist is hydrated, and never a mutation.
  const queries = (blob.clientState.queries ?? []).filter((q) => shouldPersistQuery(q));
  // Synchronous with the `live` check above. `hydrate` never overwrites an entry holding newer
  // data, so a query already answered (or the workspace bootstrap's seed) keeps its own answer.
  hydrate(client, { queries, mutations: [] });
  // A page stamped a change to a query after the answer this blob holds for it: the write that
  // carried the change never landed (the page unloaded first), or a tab that never saw it wrote
  // over it. That query's rows still paint now, but are marked stale so a mounted reader re-reads
  // them at once and an unmounted one on its first read — rather than the old rows standing for the
  // whole `staleTime`. Every other hydrated query is trusted. Only entries still holding the stored
  // answer: one `hydrate` left alone because memory had newer data is not the blob's to doubt.
  const stored = new Map(queries.map((q) => [q.queryHash, q.state.dataUpdatedAt]));
  const changed = readChanged(r.sub);
  const doubted = new Set(
    [...stored].filter(([hash, at]) => (changed.get(hash) ?? -Infinity) > at).map(([hash]) => hash),
  );
  if (doubted.size > 0) {
    void client
      .invalidateQueries({
        predicate: (q) => doubted.has(q.queryHash) && stored.get(q.queryHash) === q.state.dataUpdatedAt,
      })
      .catch(() => {});
  }
  return stored;
}

/**
 * The persistable queries memory holds that the stored entry does not: ones it lacks, or ones that
 * settled after the answer it holds. A query `restore` just hydrated carries the stored
 * `dataUpdatedAt`, so a plain restore with nothing new yields none and does not rewrite (and
 * re-timestamp) the entry, which would stop PERSIST_MAX_AGE bounding how old its rows are.
 */
function unsavedAnswers(client: QueryClient, stored: StoredAnswers): Query[] {
  return client.getQueryCache().getAll().filter((q) => {
    if (!shouldPersistQuery(q)) return false;
    const storedAt = stored.get(q.queryHash);
    return storedAt === undefined || q.state.dataUpdatedAt > storedAt;
  });
}

/**
 * Delete what the store holds for anyone but `keep`: every other `rq:*` entry, or with no subject
 * every entry. `keep`'s own entry is left for restore, which checks its age, buster and owner (and
 * which a sweep racing it must not delete from under). Never throws.
 */
async function sweepStore(keep: string | null): Promise<void> {
  try {
    const db = idbStore();
    if (keep === null) {
      sweepChangedMarkers(new Set());
      await clear(db);
      return;
    }
    const all = await keys(db);
    // Re-read the live subject AFTER the await: a change of user while the listing was in flight
    // makes that user's entry the one to keep, and their fresh write must not be swept.
    const keepKeys = new Set([persistedEntryKey(keep)]);
    if (boundSubject !== null) keepKeys.add(persistedEntryKey(boundSubject));
    // A deleted user's change marker goes with their entry; it would only ever doubt a blob that
    // no longer exists.
    sweepChangedMarkers(new Set([...keepKeys].map((k) => k.slice("rq:".length))));
    const stale = all.filter(
      (k): k is string => typeof k === "string" && k.startsWith("rq:") && !keepKeys.has(k),
    );
    if (stale.length > 0) await delMany(stale, db);
  } catch {
    // Best-effort: the next configured load sweeps again.
  }
}

function startRun(): void {
  if (!config || !boundClient || boundSubject === null || run) return;
  const client = boundClient;
  const buster = fullBuster();
  const r = { sub: boundSubject, live: true } as PersistRun;
  r.persister = makePersister(r);
  run = r;
  // Not awaited: restore never blocks a render. Subscribing waits for it, so the first write
  // cannot replace the stored entry with an emptier cache before that entry has been read.
  void restore(r, client, buster)
    .catch(() => NOTHING_STORED)
    .then((stored) => {
      if (!r.live) return;
      const props = {
        queryClient: client,
        persister: r.persister,
        buster,
        dehydrateOptions: {
          shouldDehydrateQuery: shouldPersistQuery,
          shouldDehydrateMutation: () => false,
        },
      };
      // Stamp every new answer a persisted query gets (a fetch that settles, or `setQueryData` —
      // both a `success` action) synchronously, before the throttled write that carries it, with
      // the answer's own `dataUpdatedAt`. If the page unloads before that write lands, the next
      // restore finds the blob's answer for that query older than the stamp and re-reads it (see
      // restore); a write that did land carries that same `dataUpdatedAt`, so it is not doubted.
      //
      // A change can also arrive with no new answer: `invalidateQueries` after a mutation (its
      // refetch still in flight at unload, or the query inactive and never refetched), or
      // `removeQueries` after a delete. Either supersedes the answer the query holds, so it is
      // stamped one past that answer's `dataUpdatedAt`: a blob still holding it is doubted, and the
      // next answer (newer by definition) restamps it.
      r.unsubscribeMarker = client.getQueryCache().subscribe((event) => {
        if (!r.live) return;
        const q = event.query;
        if (event.type === "updated" && event.action.type === "success") {
          if (shouldPersistQuery(q)) markChanged(r.sub, q.queryHash, q.state.dataUpdatedAt);
          return;
        }
        const superseded =
          event.type === "removed" || (event.type === "updated" && event.action.type === "invalidate");
        if (superseded && q.state.data !== undefined && isPersistedQueryKey(q.queryKey)) {
          markChanged(r.sub, q.queryHash, q.state.dataUpdatedAt + 1);
        }
      });
      r.unsubscribe = persistQueryClientSubscribe(props);
      // The subscription hears only changes from here on, and a query that settled while the
      // restore was in flight (or before persistence was configured) changed before it. Save once
      // now, so that data is kept even if nothing else changes this session. Skipped when memory
      // holds nothing the stored entry lacks: a run with no data writes no empty entry, and a
      // plain restore does not rewrite the entry it just read. That save is throttled too, so it
      // is stamped like any other change.
      const unsaved = unsavedAnswers(client, stored);
      if (unsaved.length > 0) {
        for (const q of unsaved) markChanged(r.sub, q.queryHash, q.state.dataUpdatedAt);
        void persistQueryClientSave(props).catch(() => {});
      }
    });
}

function stopRun(): void {
  if (!run) return;
  run.live = false;
  run.unsubscribeMarker?.();
  run.unsubscribe?.();
  run = null;
}

// So an entry restored but not yet observed is not collected after five minutes and dropped from
// the next write. Applied only when persistence is on, so other hosts keep their lifetimes.
//
// NOT on `resource-list` / `resource-item`. Those defaults cover every resource entry, including
// the ones RESOURCE_CACHE_KEY_DENYLIST refuses to write (access tokens, billing, signed download
// URLs, customers), and gcTime is per prefix, not per cache key. Raising it would keep exactly the
// data persistence refuses in memory for a day — an expired signed URL painted from cache — for no
// persistence benefit. They keep the client's RESOURCE_GC_TIME; a restored resource entry nobody
// reads within that window is dropped, and the next visit refetches it.
function pinPersistedLifetimes(client: QueryClient): void {
  for (const prefix of PERSISTED_QUERY_PREFIXES) {
    if (RESOURCE_PREFIXES.has(prefix)) continue;
    mergeQueryDefaults(client, [prefix], { gcTime: PERSIST_MAX_AGE });
  }
}

/**
 * Add `options` to the defaults registered under `queryKey`, keeping what is already there.
 *
 * `setQueryDefaults` REPLACES the entry for a key, and two things here pin the same prefixes for
 * different reasons: persistence their `gcTime`, the workspace change stream their `staleTime`
 * ({@link pinPushedStaleTimes}). Either can run first, so each merges rather than overwrites.
 * `getQueryDefaults` folds every registered prefix of the key, so the merged entry also carries a
 * shorter prefix's options; that is the value the key resolves to anyway.
 */
function mergeQueryDefaults(
  client: QueryClient,
  queryKey: QueryKey,
  options: Parameters<QueryClient["setQueryDefaults"]>[1],
): void {
  client.setQueryDefaults(queryKey, { ...client.getQueryDefaults(queryKey), ...options });
}

/**
 * Pin `staleTime` on every query under each of `prefixes` (a key prefix, as `setQueryDefaults` takes
 * it), merged with whatever lifetime is already pinned there.
 *
 * For the workspace change stream (`../workspace-changes.ts`): while it is live, its keys are kept
 * fresh by push and need not refetch every five minutes. `staleTime` is a function of the query, so
 * it decides per entry (by key and fetch time); pass the same function for every prefix, and a pin
 * for one workspace's prefixes leaves another's in place, because each prefix has its own entry. Pinned on the CLIENT, by prefix, for the
 * reason {@link pinPersistedLifetimes} is: the readers of these keys sit in three tiers and some
 * entries have no reader at all (the bootstrap seed, the idle warmers, a post-write
 * `setQueryData`). A hook that passes its own `staleTime` still wins. Idempotent.
 */
export function pinPushedStaleTimes(
  client: QueryClient,
  prefixes: readonly QueryKey[],
  staleTime: (query: Query<unknown, unknown>) => StaleTime,
): void {
  for (const prefix of prefixes) mergeQueryDefaults(client, prefix, { staleTime });
}

/**
 * Turn on persistence of the toolkit's query cache for this browser tab.
 *
 * Idempotent: a second call with the same buster changes nothing; one with a different buster
 * restarts under it. Works whether it runs before or after `getToolkitQueryClient()` mints the
 * client. Browser only — on the server (or without IndexedDB) it does nothing.
 */
export function configureQueryPersistence({ buster }: QueryPersistenceOptions): void {
  if (!persistenceAvailable()) return;
  if (config && config.buster === buster) return;
  const restarting = config !== null;
  config = { buster };
  if (!boundClient) return;
  if (restarting) stopRun();
  pinPersistedLifetimes(boundClient);
  void sweepStore(boundSubject);
  startRun();
}

/** Whether `configureQueryPersistence` has been called in this tab. */
export function isQueryPersistenceConfigured(): boolean {
  return config !== null;
}

/**
 * Bind the browser client, and the subject its cache is for. Called once, by the module that
 * mints the client (query/index.tsx) — never by a host.
 */
export function attachQueryPersistence(client: QueryClient, subject: string | null): void {
  if (!persistenceAvailable()) return;
  boundClient = client;
  boundSubject = subject;
  if (!config) return;
  pinPersistedLifetimes(client);
  void sweepStore(subject);
  startRun();
}

/**
 * The signed-in principal changed from `previous` to `next`. Stops the previous user's run, calls
 * `clearMemory` (the caller's in-memory wipe — after the stop, so the wipe's own cache events
 * cannot write), sweeps the store for `next`, and starts the next user's run.
 *
 * Sign-out (`next === null`) empties the whole store; a change to another user deletes every entry
 * but the next user's — the previous user's, and any a past sign-out failed to delete. Returns the
 * deletion, for tests; callers need not wait on it.
 */
export function changeQueryPersistenceSubject(
  previous: string | null,
  next: string | null,
  clearMemory: () => void,
): Promise<void> {
  void previous; // Swept with every other entry that is not `next`'s.
  stopRun();
  clearMemory();
  boundSubject = next;
  if (!config || !persistenceAvailable()) return Promise.resolve();
  const swept = sweepStore(next);
  startRun();
  return swept;
}
