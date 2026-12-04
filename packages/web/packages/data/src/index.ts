// @adh-sdk/data — unified headless data model.
//
// The `.` entry surfaces the cross-cutting substrate (authed HTTP, tenant,
// FTD persistence, the resource-list cache). Feature domains ship on subpaths
// (e.g. `@adh-sdk/data/projects`).

// Authed HTTP transport + the status-error helpers the resource views read: the
// raw `httpStatus` extractor, the 404/403/409/503 predicates, the friendly
// message fallback, the conflict rethrow, and the client-side refusal constructor a
// pre-flight check throws so the shared reporter drops it. A host (the hub) re-exports
// these rather than keeping a byte-identical copy.
export {
  authedJson,
  authedRequest,
  httpStatus,
  isNotFound,
  isConflict,
  isForbidden,
  isServiceUnavailable,
  errMsg,
  clientRefusal,
  rethrowConflict,
  readTokenSubject,
} from "./http";

// Where the browser sends the data calls. Every client names a same-origin `/api/...` path;
// by default that is what is sent (a site's `/api` rewrite forwards it), and a host with no
// rewrite (the product site) calls `configureApiBase(<backend origin>)` once at bootstrap to
// send them to the backend directly. One setting, read where requests are made; the cookie
// session's sign-in routes stay same-origin (the full contract is in @adh-sdk/auth's api-base.ts).
export { apiBase, apiUrl, configureApiBase } from "./http";

// A PUT of bytes to a presigned storage URL with upload progress (no credentials: the storage
// origin, not the API). Generic; a site's file upload is the first caller.
export { putPresigned } from "./presigned-put";

// Request/response shaping shared by the CRUD clients.
export { compact, enc, narrow, scopeByOwner, sortByText } from "./client-helpers";

// The /v1 wire boundary for a client that keeps camelCase row types: map a snake_case /v1
// object to its camelCase row (and `FromV1<T>`, that row's type), and a camelCase body back.
// Published so a host's own /v1 clients use the same mapping as the toolkit's.
// `v1Id` reads an expandable id (`V1Id`: the id, or its object under `expand[]`) as the id.
export {
  fromV1,
  toV1Body,
  v1Id,
  v1Json,
  v1List,
  v1Page,
  v1Write,
  type FromV1,
  type V1Id,
} from "./v1-case";

// Host-injectable runtime config (the FTD storage-key prefix, default "adh").
export { configureData, dataConfig } from "./config";
export type { DataRuntimeConfig } from "./config";

// The current access token's tenant (its own React hook for consumers).
export { decodeJwtClaims, tenantIdFromToken, useTenantId } from "./tenant";

// Per-collection FTD UI persistence.
export {
  readLastId,
  clearLastId,
  writeLastId,
  readViewMode,
  writeViewMode,
  type ViewMode,
} from "./ftd-storage";

// Shared, tenant-scoped list cache for a resource tab, plus the reusable
// delete-with-confirm handler its rows wire to a trash affordance.
export {
  useResourceList,
  resourceListQueryKey,
  revalidateResources,
  makeEntityDeleteHandler,
  type ResourceList,
  type ResourceListOptions,
} from "./use-resource-list";

// One cached item — instant paint from a seed, revalidated behind it, plus the hover prefetcher
// and the writer a mutation posts its response through.
export {
  useResourceItemQuery,
  resourceItemQueryKey,
  useResourceItemPrefetch,
  useResourceItemWriter,
  revalidateResourceItems,
  type ResourceItem,
  type ResourceItemQuery,
} from "./use-resource-item";

// Warm a pane's first read outside React (the hub's idle rail warmers): the hooks' keys and
// options, a fresh entry left alone, a failure left nowhere for the pane to paint.
export {
  prefetchResourceList,
  prefetchResourceItem,
  prefetchQueryQuietly,
  workspaceFeaturePath,
} from "./prefetch";
export type { FirstReadQuery, WorkspaceWarmContext, WorkspaceWarmer } from "./prefetch";

// The caller's owner-scopable workspaces (personal + orgs) — the root of a feature
// site's stack, and what `?workspace=<slug>` pins a list/create to. Its cache key ships too:
// a rename invalidates the list from outside this module. `checkWorkspaceSlugAvailable` asks
// whether a handle is free in the one URL namespace users and orgs share.
export {
  workspacesApi,
  checkWorkspaceSlugAvailable,
  workspaceCursor,
  WORKSPACES_QUERY_KEY,
  WORKSPACE_ROWS_QUERY_KEY,
  WORKSPACES_CHANGED_EVENT,
  notifyWorkspacesChanged,
  onWorkspacesChanged,
  type SlugAvailability,
  type Workspace,
  type WorkspaceRow,
  type WorkspaceType,
} from "./workspaces";

// Every workspace row (teams included) on the toolkit client, subscribed to the change event, and
// the pure helpers every workspace switcher names, labels and de-duplicates rows with — moved from
// the hub so the hub's header menu and a satellite's are fed by one copy.
export { useWorkspaces } from "./use-workspaces";
export {
  workspaceCompositeId,
  workspaceListLabel,
  firstWorkspacePerSlug,
} from "./workspace-rows";

// Everything a workspace page reads first, in one request (`GET /v1/workspaces/{slug}/bootstrap`).
// Each field seeds a query a hook already reads; the key builders ship on `./ecosystems`
// (`ecosystemFeatureKeys`, `workspaceDefaultEcosystemKey`, `workspaceHubEcosystemKey`), and every
// one of those keys lives on `getToolkitQueryClient()`, so that is the one client to seed.
export {
  fetchWorkspaceBootstrap,
  toWorkspaceBootstrap,
  type WorkspaceBootstrap,
  type WorkspaceBootstrapRow,
  type WorkspaceBootstrapRowRead,
  type WorkspaceBootstrapRowWire,
  type WorkspaceBootstrapWire,
} from "./workspace-bootstrap";
// …and the seed that writes it into those keys (a fresher entry left alone), plus the early start
// `/auth/callback` and `/home` share: one request per tenant and slug (or `~home`), never throwing.
export {
  HOME_WORKSPACE,
  seedWorkspaceBootstrap,
  startWorkspaceBootstrap,
  workspaceBootstrapKey,
  writeWorkspaceBootstrap,
} from "./workspace-bootstrap-seed";
// …and the same bootstrap read by a SERVER component (`@adh-sdk/data/server`'s
// `fetchWorkspaceBootstrapWire`), handed to the client tree: seeds the server render's client and,
// for the same user only, the browser's, and lends `useTenantId` the session's tenant meanwhile.
export {
  WorkspaceServerSeed,
  useServerSeedWorkspaces,
  type WorkspaceServerSeedData,
  type WorkspaceServerSeedProps,
} from "./workspace-server-seed";

// The workspace change stream (`GET /v1/workspaces/{slug}/changes`): each `changed` event invalidates
// the cache keys its kinds name, and while a watch is open the entries it pushes to get a 30-minute `staleTime`.
// A host calls `useWorkspaceChanges(slug, { extra })` once, where the open workspace is mounted, and
// passes its own keys per kind in `extra`.
export {
  WORKSPACE_CHANGE_KINDS,
  WORKSPACE_PUSHED_STALE_MS,
  WORKSPACE_CHANGE_FEATURE_KEYS,
  WORKSPACE_ECOSYSTEM_LIST_SEGMENTS,
  workspaceEcosystemListCacheKeys,
  workspaceChangeFilters,
  parseWorkspaceChange,
  invalidateWorkspaceChanges,
  workspacePushedPrefixes,
  workspaceChangesUrl,
  watchWorkspaceChanges,
  useWorkspaceChanges,
  type WorkspaceChangeKind,
  type WorkspaceChangesEvent,
  type WorkspaceChangeContext,
  type WorkspaceChangeExtra,
  type WatchWorkspaceChangesOptions,
} from "./workspace-changes";

// Which of those workspaces the user last chose — the server row that makes the choice follow
// them across the family's many domains, plus its per-browser localStorage cache, and the row's
// identity in the shared item cache (cache key, id, loader) that every reader and writer of it
// shares: /home's route, the header's menu, the workspace bootstrap's seed.
export {
  workspacePrefsApi,
  readCachedWorkspace,
  writeCachedWorkspace,
  loadWorkspacePrefs,
  WORKSPACE_PREFS_CACHE_KEY,
  WORKSPACE_PREFS_ID,
  type WorkspacePrefs,
} from "./workspace-prefs";
// The same preference as one shared cache entry, for a surface that records a pick without
// navigating (a satellite's header workspace menu).
export { useWorkspacePreference, type WorkspacePreference } from "./use-workspace-preference";
