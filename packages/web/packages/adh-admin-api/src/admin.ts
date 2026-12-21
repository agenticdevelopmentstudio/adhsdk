"use client";

import { useMemo } from "react";
import {
  useQuery,
  useMutation,
  useQueryClient,
  type QueryClient,
  type UseMutationResult,
  type UseQueryResult,
} from "@tanstack/react-query";
import type { RequestBody, SuccessBody } from "@adh-sdk/adh-api-types";
import { AuthHttpError, isoToUnix } from "@adh-sdk/auth/client";
import {
  authedJson,
  authedRequest,
  listAllV1,
  listV1Page,
  unixToIso,
  withV1Query,
} from "./http";
import type { AdminRequestBody, AdminSuccessBody } from "./types";
import { HUB_ECOSYSTEM_ID, OPERATOR_ECOSYSTEM_ID } from "./ecosystem-ids";
import { v1Id } from "@adh-sdk/data";
import {
  adminEcosystemFeatureFlagsKey,
  adminEcosystemServerBagsKey,
  ecosystemFeatureFlagsApi,
  ecosystemServerBagsApi,
  invalidateEcosystemFeatureFlags,
  invalidateEcosystemServerBags,
  type AdminEcosystemFeatureFlagsKey,
  type EcosystemServerBag,
} from "@adh-sdk/data/ecosystem-config";
import { fetchMemberships, type UserEcosystem } from "./memberships";
import { useWindowedList, type WindowPage, type WindowedList } from "./windowed";

// Two surfaces, one module.
//
// ADMIN calls (capabilities, the identifier registry, the platform's messaging providers, the
// access audit and the operator log) use the legacy routes of the admin document,
// `openapi.admin.json`: `/api/<path>` with no `/v1`, camelCase bodies, often a bare array or a
// route-specific envelope, updates as PUT/PATCH. They are typed by `AdminSuccessBody` /
// `AdminRequestBody` from `./types`.
//
// PUBLIC reads and writes (accounts, customers, content feedback, feature flags, server bag,
// messaging messages/status/templates) stay on `/api/v1` (Stripe-style: snake_case bodies,
// `{object:'list', data, has_more}` collections, `created` as unix seconds, update as POST on the
// item path), typed by adh-api-types.
//
// Either way, each function keeps the shape it always returned: the adaptation to the pane's
// type happens here, so the consuming pages stay unchanged.

// ── Users ────────────────────────────────────────────────────────────────
//
// Hub accounts (developers and staff) live on the PLATFORM side since phase 3: their rows are in
// `platform.accounts`, served at `GET /api/v1/accounts`. A developer's END-USERS are product users
// and stay on the CUSTOMER side, in `customer.customers` behind `/api/v1/customers` - the product
// panes and the transfer flow (`users/transfer.ts`) keep reading that door. `platform.accounts`
// also holds the Operators ecosystem's accounts, and an admin caller bypasses tenant scoping, so
// the list is filtered to the hub ecosystem to keep this page's meaning: the hub's own accounts.
// The whole list is fetched once and narrowed in the browser - there is no server-side page.
//
// Capabilities for the Roles column come from the admin route `GET /api/auth/capabilities`
// (a bare array of every {userId, capability}); the join by id still holds because the collapse
// preserved each developer's UUID.

export interface AdminUserSummary {
  id: string;
  email: string;
  name: string;
  avatarUrl: string;
  capabilities: string[];
  createdAt: string;
  /** The customer's canonical address, or null when the registry has none for them. */
  rdid: string | null;
  /**
   * Every ecosystem this person is a customer of, hub account first.
   *
   * A SET, not a field: `customer.customers` is per-ecosystem, so the same human has one row per
   * ecosystem joined by email. Empty until the membership lookup lands — the rows themselves
   * arrive first and the column fills in.
   */
  ecosystems: UserEcosystem[];
}

// The raw `platform.accounts` row from `GET /api/v1/accounts`, sourced
// from the OpenAPI spec (@adh-sdk/adh-api-types) rather than hand-written —
// so a backend schema change surfaces here as a type error, not at runtime.
type BackendUser = SuccessBody<"/v1/accounts", "get">["data"][number];

/**
 * Every hub account, from the platform side, walking the /v1 list envelope.
 *
 * Narrowed HERE, not by a query parameter: `/v1/accounts` declares no `ecosystem_id` filter, and
 * the generic list behind it matches a query key against a column's property name
 * (`ecosystemId`), so `?ecosystem_id=` is dropped as a stray param. An admin bypasses tenant
 * scoping, so without this the Operators ecosystem's accounts would be listed as hub users.
 */
export async function fetchHubAccounts(): Promise<BackendUser[]> {
  const rows = await listAllV1<BackendUser>("/api/v1/accounts");
  return rows.filter((row) => row.ecosystem_id === HUB_ECOSYSTEM_ID);
}

/** Delete one hub account. The backend answers 409 `last_operator` rather than remove the last one. */
export function deleteHubAccount(id: string): Promise<void> {
  return authedRequest(`/api/v1/accounts/${encodeURIComponent(id)}`, { method: "DELETE" });
}

/** One grant from `GET /api/auth/capabilities`, in the `{user_id, capability}` shape the join reads. */
export interface CapabilityGrant {
  user_id: string;
  capability: string;
}

// The fixed ecosystem ids live in ./ecosystem-ids (no imports, so cheap to import alone); they are
// re-exported here for the panes that already import them from this module.
export { HUB_ECOSYSTEM_ID, OPERATOR_ECOSYSTEM_ID };

/** One row of `GET /api/registry/identifiers`, in the camelCase shape the pages consume. */
export interface RdidMapping {
  rdid: string;
  entityType: string;
  entityId: string;
}

type IdentifierWire = AdminSuccessBody<"/registry/identifiers", "get">[number];

/** A query key as the legacy route spells it: `entity_type` → `entityType`, `q` stays `q`. */
function camelParam(key: string): string {
  return key.replace(/_([a-z])/g, (_, c: string) => c.toUpperCase());
}

/**
 * Every identifier matching `params`, mapped to `RdidMapping`.
 *
 * Callers name the filters in either spelling (`entity_type`/`entityType`, `entity_ids`/`entityIds`,
 * `q`, `limit`); each key is sent under the legacy route's camelCase name. The route answers one bare
 * array, rdid-ascending, with no cursor: a batch lookup (`entityIds`) returns every known id in the
 * batch, and a prefix search (`q`) is bounded by `limit`. `signal` cancels the request (a picker
 * whose query moved on).
 */
export async function listIdentifiers(
  params: Record<string, string | number | undefined>,
  signal?: AbortSignal,
): Promise<RdidMapping[]> {
  const query: Record<string, string | number | undefined> = {};
  for (const [key, value] of Object.entries(params)) query[camelParam(key)] = value;
  const rows = await authedJson<IdentifierWire[]>(withV1Query("/api/registry/identifiers", query), {
    signal,
  });
  return rows.map((r) => ({ rdid: r.rdid, entityType: r.entityType, entityId: r.entityId }));
}

/**
 * The hub ecosystem's canonical address — the users' SOURCE for a transfer, and the exact string
 * the operator has to type to release one.
 *
 * RESOLVED, never hardcoded, and that is not caution for its own sake: this address has already
 * been renamed once (`com.agenticdeveloperhub` → `ecosystem.agenticdeveloperhub`, migration 0056),
 * and the confirmation gate compares against it CASE-SENSITIVELY. A stale constant would not fail
 * loudly — it would make the Transfer button impossible to enable, with the dialog showing the
 * operator a string that is not the one it is checking.
 *
 * `null` while it is unresolved (or if the hub somehow holds no mapping); the gate stays shut on
 * an empty source rather than treating "nothing typed" as a match.
 */
export function useHubEcosystemRdid() {
  return useQuery({
    queryKey: ["admin", "hub-ecosystem-rdid"],
    // An ecosystem's address changes about once a migration. Refetching it per mount buys nothing
    // and costs a request on every visit to the page.
    staleTime: Infinity,
    queryFn: async (): Promise<string | null> => {
      const found = await listIdentifiers({
        entity_type: "ecosystem",
        entity_ids: HUB_ECOSYSTEM_ID,
      });
      return found[0]?.rdid ?? null;
    },
  });
}

/** entityId → rdid, for joining a page of users to their addresses. */
export function rdidMapFrom(mappings: RdidMapping[]): Map<string, string> {
  return new Map(mappings.map((m) => [m.entityId, m.rdid]));
}

/**
 * The JOIN, and nothing else: one raw customer row plus its capabilities, its address and its
 * ecosystems becomes one `AdminUserSummary`.
 *
 * Searching, filtering, sorting and paging all used to live here, because the page paginated in
 * the browser and every one of them had to run BEFORE the slice or it would arrange page one
 * rather than the list. Nothing pages now — `useEditableList` narrows and orders the whole list on
 * screen — so this is back to being what its name says, and the ordering hazard is gone with the
 * slice that created it.
 */
export function toUserRows(
  rows: BackendUser[],
  caps: CapabilityGrant[],
  // OPTIONAL and last, so a call site that has only the rows still compiles. Absent, every row's
  // rdid is null and its ecosystems empty — which is what a page rendered before those two
  // lookups land should show.
  rdidByUserId?: Map<string, string>,
  ecosystemsByUserId?: Map<string, UserEcosystem[]>,
): AdminUserSummary[] {
  const capsByUser = new Map<string, string[]>();
  for (const { user_id: userId, capability } of caps) {
    const list = capsByUser.get(userId);
    if (list) list.push(capability);
    else capsByUser.set(userId, [capability]);
  }
  return rows.map((u) => ({
    id: u.id,
    email: u.email ?? "",
    name: u.display_name ?? "",
    avatarUrl: u.avatar_url ?? "",
    capabilities: capsByUser.get(u.id) ?? [],
    createdAt: unixToIso(u.created),
    rdid: rdidByUserId?.get(u.id) ?? null,
    ecosystems: ecosystemsByUserId?.get(u.id) ?? [],
  }));
}

type CapabilitiesWire = AdminSuccessBody<"/auth/capabilities", "get">;

/**
 * Every capability grant, from the admin route.
 *
 * `GET /api/auth/capabilities` answers one bare array of every `{userId, capability}`, unpaged, so
 * the whole set arrives in one request and the Roles column cannot be missing a page of grants.
 * The route's other answer, a list of capability NAMES, comes only with `?userId`, which this never
 * sends; a stray string is dropped rather than joined to nobody.
 */
export async function fetchCapabilityGrants(): Promise<CapabilityGrant[]> {
  const rows = await authedJson<CapabilitiesWire>("/api/auth/capabilities");
  const grants: CapabilityGrant[] = [];
  for (const row of rows) {
    if (typeof row === "string") continue;
    grants.push({ user_id: row.userId, capability: row.capability });
  }
  return grants;
}

/** Everything the users page needs from the network, before any of it is arranged. */
export interface AdminUserSource {
  rows: BackendUser[];
  caps: CapabilityGrant[];
  rdidByUserId: Map<string, string>;
  ecosystemsByUserId: Map<string, UserEcosystem[]>;
}

/**
 * The FETCH, keyed by nothing the operator can type.
 *
 * The search box, the role filter, the ecosystem filter and the sort are all applied in the
 * browser, so none of them changes what has to be downloaded — and none of them belongs in the
 * query key. It used to be keyed by page/search/pageSize, which made every keystroke in the search
 * box a fresh miss: two requests plus one per chunk of user ids, against a full list this hook had
 * already fetched and cached under a neighbouring key.
 */
export function useAdminUsersSource() {
  return useQuery({
    queryKey: ["admin", "users", "source"],
    queryFn: async (): Promise<AdminUserSource> => {
      const [rows, caps] = await Promise.all([
        fetchHubAccounts(),
        fetchCapabilityGrants(),
      ]);
      const userIds = rows.map((u) => u.id);
      // Both lookups are keyed on the SAME id list and neither feeds the other, so they run
      // together rather than in series. Both degrade internally, so `Promise.all` here cannot
      // reject and take the rows down with a column.
      const [rdidByUserId, ecosystemsByUserId] = await Promise.all([
        fetchRdids(userIds),
        fetchMemberships(userIds),
      ]);
      return { rows, caps, rdidByUserId, ecosystemsByUserId };
    },
  });
}

/**
 * ONE lookup for the whole set, not one per row. The registry's prefix search cannot answer "what
 * is THIS user's address", so the reverse shape resolves them a batch at a time; a per-row fetch
 * would be a request per visible user against a table with no RLS.
 *
 * Resolved for every user, not just the visible page, because the search matches on the rdid —
 * filtering to the page first would make an address findable only once it was already on screen.
 *
 * ⚠️ CHUNK is bounded by the URL, not by the backend's cap. The backend accepts 500 ids, but 500
 * uuids percent-encode to roughly 19.5 KB of query string and Node's default `maxHeaderSize` is
 * 16 KB — a request that never reaches a handler and fails as a socket error rather than a 431.
 * 200 keeps the line near 8 KB with room for the rest of the URL and the auth header.
 */
async function fetchRdids(userIds: string[]): Promise<Map<string, string>> {
  const CHUNK = 200;
  const mappings: RdidMapping[] = [];
  for (let i = 0; i < userIds.length; i += CHUNK) {
    const ids = userIds.slice(i, i + CHUNK).join(",");
    try {
      mappings.push(...(await listIdentifiers({ entity_type: "customer", entity_ids: ids })));
    } catch (err) {
      // DEGRADE, don't fail. An unguarded await here made the address column's lookup able to
      // take the user list down with it: one chunk erroring left the page with no users at all,
      // reported as a failed query, when the rows themselves had already arrived. A missing
      // address renders as the em dash the column already draws for a user who has none.
      console.warn("admin users: rdid lookup failed for a chunk of users", err);
    }
  }
  return rdidMapFrom(mappings);
}

/**
 * The users page's ONE list, joined — every user, in fetch order.
 *
 * Takes no arguments any more. Narrowing and ordering belong to `useEditableList` on the page,
 * which holds the search text, the role facet, the ecosystem filter and the sort; this hook's job
 * ends at "here is everybody". Recomputed only when the fetch changes, so typing in the search box
 * re-runs the filter and not the join.
 */
export function useAdminUsers() {
  const { data: source, isLoading, isError, error, refetch } = useAdminUsersSource();
  const data = useMemo(
    () =>
      source
        ? toUserRows(source.rows, source.caps, source.rdidByUserId, source.ecosystemsByUserId)
        : undefined,
    [source],
  );
  return { data, isLoading, isError, error, refetch };
}

// ── Operators ────────────────────────────────────────────────────────────
//
// `GET /api/auth/capabilities/operators` (admin route): every live account in the Operators
// ecosystem, oldest first, and whether each holds the `admin` capability, as `{operators: [...]}`.
// Its row comes from the generated admin schema, so a backend change surfaces as a type error;
// `toOperator` copies it onto the shape the pane reads.

/** One operator row as the admin route serves it (camelCase, `createdAt` already a timestamp string). */
export type OperatorWire = AdminSuccessBody<
  "/auth/capabilities/operators",
  "get"
>["operators"][number];

/** One operator account, as the Operators pane shows it. */
export interface Operator {
  id: string;
  email: string;
  name: string;
  /** ISO timestamp the account was created. */
  createdAt: string;
  /** Whether the account holds the `admin` capability. */
  holdsAdmin: boolean;
}

function toOperator(w: OperatorWire): Operator {
  return {
    id: w.id,
    email: w.email,
    name: w.name,
    createdAt: w.createdAt,
    holdsAdmin: w.holdsAdmin,
  };
}

const OPERATORS_KEY = ["admin", "operators"];

/** Every operator account, read whole in one request (the list is a handful of people). */
export async function listOperators(): Promise<Operator[]> {
  const res = await authedJson<AdminSuccessBody<"/auth/capabilities/operators", "get">>(
    "/api/auth/capabilities/operators",
  );
  return res.operators.map(toOperator);
}

export function useOperators(): UseQueryResult<Operator[]> {
  return useQuery({ queryKey: OPERATORS_KEY, queryFn: listOperators });
}

// Grant/revoke a capability via the admin-gated capabilities endpoints, which
// target any user (a plain create would stamp the caller). Both the Users and the
// Operators panes show who holds `admin`, so a change refreshes both lists.

function invalidateRoleHolders(qc: ReturnType<typeof useQueryClient>): Promise<void> {
  return Promise.all([
    qc.invalidateQueries({ queryKey: ["admin", "users"] }),
    qc.invalidateQueries({ queryKey: OPERATORS_KEY }),
  ]).then(() => undefined);
}

/** What a grant names: the user, and the capability (`role` is the older spelling of it). */
export interface GrantRoleVars {
  userId: string;
  role?: string;
  capability?: string;
}

export function useGrantRole(): UseMutationResult<unknown, Error, GrantRoleVars> {
  const qc = useQueryClient();
  return useMutation({
    mutationFn: (data: GrantRoleVars) => {
      const capability = data.capability ?? data.role;
      if (!capability) throw new Error("grant requires a capability or role");
      const body: AdminRequestBody<"/auth/capabilities/grant", "post"> = {
        userId: data.userId,
        capability,
      };
      return authedJson<AdminSuccessBody<"/auth/capabilities/grant", "post", 201>>(
        "/api/auth/capabilities/grant",
        { method: "POST", body: JSON.stringify(body) },
      );
    },
    onSuccess: () => invalidateRoleHolders(qc),
  });
}

/** What a revoke names: the user, and the capability to take away. */
export interface RevokeRoleVars {
  userId: string;
  role: string;
}

export function useRevokeRole(): UseMutationResult<unknown, Error, RevokeRoleVars> {
  const qc = useQueryClient();
  return useMutation({
    mutationFn: ({ userId, role }: RevokeRoleVars) => {
      const body: AdminRequestBody<"/auth/capabilities/revoke", "post"> = {
        userId,
        capability: role,
      };
      // The legacy revoke answers 204 with no body, so it is a request, not a JSON read.
      return authedRequest("/api/auth/capabilities/revoke", {
        method: "POST",
        body: JSON.stringify(body),
      });
    },
    onSuccess: () => invalidateRoleHolders(qc),
  });
}

export function useDeleteUser() {
  const qc = useQueryClient();
  return useMutation({
    mutationFn: (id: string) => deleteHubAccount(id),
    onSuccess: () => qc.invalidateQueries({ queryKey: ["admin", "users"] }),
  });
}

// ── Feature Flags ────────────────────────────────────────────────────────
//
// `/api/v1/feature_flags` with no `ecosystem` param reads the backend's `GET /system/feature-flags`,
// which is the site-wide `system.feature_flags` rows UNION the hub ecosystem's own product flags
// (`ecosystem.feature_flags` under HUB_ECOSYSTEM_ID, relocated there by backend migration 0123).
// The two halves live in different tables and are written through different routes:
//
//   - a SYSTEM row carries its serial `id`, and its item routes take that id in the `{key}`
//     segment (`POST|DELETE /v1/feature_flags/{id}`) — the key is editable, so it can't address it;
//   - a HUB row is projected with `id: 0` (it has no serial) and is addressed by its KEY on the
//     hub ecosystem's flag route (`/v1/feature_flags/{key}` with `ecosystem=<hub>`), through the
//     same `ecosystemFeatureFlagsApi` the per-ecosystem Feature Flags pane writes with. The
//     ecosystem route keeps the key immutable.
//
// `id: 0` is therefore NOT an identity: fourteen hub rows all carried it, and a list keyed by id
// selected, toggled and rendered them as one row. The row identity is the KEY — unique across both
// halves (the backend's GET merges by key, and migration 0344's guard keeps the two tables from
// sharing one) — and `scope` says which write route a row belongs to, so nothing below has to read
// meaning into a magic id.
//
// The exported shape stays the camelCase one the panes consume; `toFlag` is the explicit mapper
// (`created`/`updated` unix seconds → ISO strings).
//
// The READ stays on `/v1/feature_flags` (it still replaces `GET /system/feature-flags`). A SYSTEM
// row's WRITES go to the admin document's legacy routes, `POST /api/system/feature-flags` and
// `PUT|DELETE /api/system/feature-flags/{id}`: the public `/v1/feature_flags` writes now replace
// only the ecosystem routes. Those answer the camelCase row, which `fromSystemFlag` maps.

type FlagWire = SuccessBody<"/v1/feature_flags", "get">["data"][number] & { id: number };
type SystemFlagWire = AdminSuccessBody<"/system/feature-flags", "post", 201>;

function fromSystemFlag(w: SystemFlagWire): FeatureFlag {
  return {
    id: w.id,
    key: w.key,
    description: w.description,
    enabled: w.enabled,
    scope: "system",
    createdAt: w.createdAt,
    updatedAt: w.updatedAt,
  };
}

/** Which table — and therefore which write route — a flag row belongs to: `system` is
 *  system.feature_flags, `hub` the hub ecosystem's own flags, and `admin` the admin site's own
 *  flags, which are the Operators ecosystem's (adhbackend migration 0358). An admin flag shares a
 *  key with a hub or system flag (one key can be in all three), so `admin` rows are kept out of
 *  the key-uniqueness that holds between `system` and `hub`. */
export type FlagScope = "system" | "hub" | "admin";

/** A row of the admin flag list: a system.feature_flags row, or an ecosystem flag (id 0) of the
 *  hub's or of the admin site's. */
export interface FeatureFlag {
  /** The system serial; `0` for an ecosystem flag, which has none. Never a row identity. */
  id: number;
  key: string;
  description: string;
  enabled: boolean;
  scope: FlagScope;
  createdAt: string;
  updatedAt: string;
}
/**
 * The create body: `key` required, `description`/`enabled` optional. The body says nothing about
 * scope; the hook does: {@link useCreateFlag} creates a SYSTEM flag, {@link useCreateHubFlag} a
 * flag of the hub ecosystem's own.
 */
// The create body is the admin document's (`/system/feature-flags`): the public `/v1/feature_flags`
// create is now ecosystem-scoped and demands an `ecosystem` the system flag has no use for.
export type CreateFlagBody = AdminRequestBody<"/system/feature-flags", "post">;
/** The update body: every field optional (partial patch). A hub flag's `key` cannot change. */
export type UpdateFlagBody = {
  key?: string;
  description?: string;
  enabled?: boolean;
};

/** How a write addresses one flag: a system row by serial id, an ecosystem flag (the hub's or
 *  the admin site's) by key. */
export type FlagRef =
  | { scope: "system"; id: number }
  | { scope: "hub"; key: string }
  | { scope: "admin"; key: string };

/** The write address of a listed flag. */
export function flagRef(flag: Pick<FeatureFlag, "id" | "key" | "scope">): FlagRef {
  switch (flag.scope) {
    case "hub":
      return { scope: "hub", key: flag.key };
    case "admin":
      return { scope: "admin", key: flag.key };
    case "system":
      return { scope: "system", id: flag.id };
  }
}

/** The ecosystem whose flag table an ecosystem-scoped ref writes. */
function ecosystemOf(scope: "hub" | "admin"): string {
  return scope === "hub" ? HUB_ECOSYSTEM_ID : OPERATOR_ECOSYSTEM_ID;
}

/** A `system.feature_flags` serial: a positive integer. Hub rows carry `0`. */
function isSystemSerial(id: unknown): id is number {
  return typeof id === "number" && Number.isInteger(id) && id > 0;
}

function toFlag(w: FlagWire): FeatureFlag {
  return {
    id: w.id,
    key: w.key,
    description: w.description,
    enabled: w.enabled,
    // The backend's one marker for "not a system row" (systemConfig.ts projects hub rows with
    // id 0; a system serial starts at 1). Read here, once, into an explicit field. Only a positive
    // integer is a system serial: anything else (0, or an id the wire dropped) is addressed by key on
    // the hub route, never sent to `/feature_flags/0` or `/feature_flags/undefined`.
    scope: isSystemSerial(w.id) ? "system" : "hub",
    createdAt: unixToIso(w.created),
    updatedAt: unixToIso(w.updated),
  };
}

/**
 * The admin list reads the current keys only. Between the backend's flag-key rename migrations
 * (0346 copies each renamed flag under its new key, 0347 deletes the old rows) every renamed flag
 * exists twice; `current=true` asks the backend to leave out the old-key twin, so the list shows
 * each flag once. The public read, which builds not yet shipped still use, keeps both.
 */
export const ADMIN_FLAGS_URL = "/api/v1/feature_flags?current=true";

/**
 * The merged list's cache key. It holds the hub ecosystem's flags, which the per-ecosystem Feature
 * Flags pane (`@adh-sdk/ecosystem-config`) also reads and writes, under a key of its own. So the
 * key is spelled in the data tier both packages import, carrying the hub id, and a write on either
 * page reaches the other's entry. `["admin", "flags"]` is still a prefix of it.
 */
function adminFlagsKey(): AdminEcosystemFeatureFlagsKey {
  return adminEcosystemFeatureFlagsKey(HUB_ECOSYSTEM_ID);
}

/**
 * Refresh what a flag write changed, and the ONE place the flag hooks invalidate. A hub write
 * changed the hub ecosystem's table, so it refreshes the merged list and the per-ecosystem pane's
 * read of the hub ecosystem together; a system write changed only the merged list.
 */
function invalidateFlags(qc: QueryClient, scope: FlagScope): Promise<void> {
  if (scope === "system") return qc.invalidateQueries({ queryKey: adminFlagsKey() });
  return invalidateEcosystemFeatureFlags(qc, ecosystemOf(scope));
}

export function useAdminFlags() {
  return useQuery({
    queryKey: adminFlagsKey(),
    queryFn: async (): Promise<FeatureFlag[]> =>
      (await listAllV1<FlagWire>(ADMIN_FLAGS_URL)).map(toFlag),
  });
}

/**
 * The admin site's own flags: the Operators ecosystem's flag table, which the admin login reads
 * (its sign-in methods) and which no hub read ever sees. Read through the same ecosystem client
 * the hub's flags are written with, under the data tier's key for that ecosystem, so a write
 * refreshes it through {@link invalidateFlags}. `enabled` is false on the pages that do not list
 * them (Hub Configuration's Feature Flags), which then make no request for them.
 */
export function useOperatorFlags(enabled = true): UseQueryResult<FeatureFlag[]> {
  return useQuery({
    queryKey: adminEcosystemFeatureFlagsKey(OPERATOR_ECOSYSTEM_ID),
    enabled,
    queryFn: async (): Promise<FeatureFlag[]> =>
      (await ecosystemFeatureFlagsApi.get(OPERATOR_ECOSYSTEM_ID)).map((f) => ({
        id: 0,
        key: f.key,
        description: f.description,
        enabled: f.enabled,
        scope: "admin" as const,
        createdAt: f.createdAt,
        updatedAt: f.updatedAt,
      })),
  });
}

export function useCreateFlag() {
  const qc = useQueryClient();
  return useMutation({
    mutationFn: async (data: CreateFlagBody): Promise<FeatureFlag> =>
      fromSystemFlag(
        await authedJson<SystemFlagWire>("/api/system/feature-flags", {
          method: "POST",
          body: JSON.stringify(data),
        }),
      ),
    onSuccess: () => invalidateFlags(qc, "system"),
  });
}

/**
 * Create a HUB flag: a row of the hub ecosystem's own flag table, through the same client
 * {@link updateAdminFlag} and {@link deleteAdminFlag} use for it. The three fields are picked out
 * by name so nothing else a caller put on the body (an `ecosystem` of its own, say) can re-aim the
 * write. The key is unique across both scopes, and the ecosystem route answers 409 for one a
 * system flag holds. Both scopes are one list under one cache key, so this refreshes the key the
 * system create does, and with it the per-ecosystem pane's read of the hub ecosystem.
 */
export function useCreateHubFlag(): UseMutationResult<void, Error, CreateFlagBody> {
  const qc = useQueryClient();
  return useMutation({
    mutationFn: async ({ key, enabled, description }: CreateFlagBody): Promise<void> => {
      await ecosystemFeatureFlagsApi.create(HUB_ECOSYSTEM_ID, { key, enabled, description });
    },
    onSuccess: () => invalidateFlags(qc, "hub"),
  });
}

/**
 * Write one flag's changes to the route its scope owns. An ecosystem flag's `key` (the hub's or
 * the admin site's) is immutable on the ecosystem route, so a key change aimed at one is refused
 * here rather than silently dropped. A write the backend refuses (409: turning off the admin
 * site's last sign-in method would lock operators out) throws its `AuthHttpError`, whose message
 * is the backend's.
 */
export async function updateAdminFlag(ref: FlagRef, changes: UpdateFlagBody): Promise<void> {
  if (ref.scope !== "system") {
    if (changes.key !== undefined && changes.key !== ref.key) {
      const whose = ref.scope === "hub" ? "a hub flag" : "an admin site flag";
      throw new Error(`"${ref.key}" is ${whose}; its key can't be renamed here.`);
    }
    await ecosystemFeatureFlagsApi.update(ecosystemOf(ref.scope), ref.key, {
      enabled: changes.enabled,
      description: changes.description,
    });
    return;
  }
  const body: AdminRequestBody<"/system/feature-flags/{id}", "put"> = changes;
  await authedJson<SystemFlagWire>(`/api/system/feature-flags/${ref.id}`, {
    method: "PUT",
    body: JSON.stringify(body),
  });
}

/** Delete one flag through the route its scope owns. */
export async function deleteAdminFlag(ref: FlagRef): Promise<void> {
  if (ref.scope !== "system") {
    await ecosystemFeatureFlagsApi.delete(ecosystemOf(ref.scope), ref.key);
    return;
  }
  await authedRequest(`/api/system/feature-flags/${ref.id}`, { method: "DELETE" });
}

export function useUpdateFlag() {
  const qc = useQueryClient();
  return useMutation({
    mutationFn: ({ ref, changes }: { ref: FlagRef; changes: UpdateFlagBody }) =>
      updateAdminFlag(ref, changes),
    onSuccess: (_data, { ref }) => invalidateFlags(qc, ref.scope),
  });
}

export function useDeleteFlag() {
  const qc = useQueryClient();
  return useMutation({
    mutationFn: (ref: FlagRef) => deleteAdminFlag(ref),
    onSuccess: (_data, ref) => invalidateFlags(qc, ref.scope),
  });
}

// ── Server Bag ─────────────────────────────────────────────────────────────
//
// TWO stores behind one route. `/api/v1/server_bag` with no `ecosystem` is `system.server_bag`
// (global, no owner scope; public GET, admin mutations): Admin Configuration's. With
// `ecosystem=<hub id>` the gateway binds the same route to the hub ecosystem's rows of
// `ecosystem.server_bag`: Hub Configuration's, read and written through the same
// `ecosystemServerBagsApi` the per-ecosystem pane uses. They are two tables: no row is in both, so
// (unlike feature flags) there is no merged list and no shared key space, and each store has its
// own read under its own cache key.
//
// The sibling of feature flags, but the value is arbitrary JSON instead of a boolean toggle. Rows
// are addressed by their `key` (the table's PK), which — unlike a system flag's key — is immutable
// in both stores: set once at create, and the update changes only value/description. A row has no
// `id`, so a list walk pages by `key`.
//
// The system store's READ stays on `/v1/server_bag`; its WRITES go to the admin document's legacy
// routes, `POST /api/system/server-bag` and `PUT|DELETE /api/system/server-bag/{key}`, since the
// public `/v1/server_bag` writes now replace only the ecosystem routes. They answer the camelCase
// row, the pane's own shape.

type BagWire = SuccessBody<"/v1/server_bag", "get">["data"][number];
type SystemBagWire = AdminSuccessBody<"/system/server-bag", "post", 201>;

function fromSystemBag(w: SystemBagWire): ServerBag {
  return {
    key: w.key,
    value: w.value,
    description: w.description,
    createdAt: w.createdAt,
    updatedAt: w.updatedAt,
  };
}

/** A server bag row of either store (key, value, description, createdAt, updatedAt). */
export interface ServerBag {
  key: string;
  value: unknown;
  description: string;
  createdAt: string;
  updatedAt: string;
}

/** Which table a bag lives in: the global `system.server_bag`, or the hub ecosystem's own bags. */
export type BagStore = "system" | "hub";

/**
 * The cache key of one store's bag list, and the ONE spelling of it. The pane's batch delete used
 * to invalidate a key of its own spelling (`server-bags`) that no query was cached under, so the
 * list went stale after a delete; every reader and writer takes the key from here instead.
 */
export function serverBagsKey(store: BagStore): readonly ["admin", "server-bag", string] {
  // The hub store's key is spelled in the data tier and carries the hub id: the per-ecosystem
  // Server Bags pane (`@adh-sdk/ecosystem-config`) reads and writes the same rows under a key of
  // its own, and that shared spelling is how a write on either page reaches the other's entry.
  return store === "hub"
    ? adminEcosystemServerBagsKey(HUB_ECOSYSTEM_ID)
    : ["admin", "server-bag", "system"];
}

/**
 * Refresh what a bag write changed, and the ONE place the bag hooks invalidate. A hub write
 * refreshes this console's hub list and the per-ecosystem pane's read of the hub ecosystem
 * together; a system write changed only the global list.
 */
function invalidateBags(qc: QueryClient, store: BagStore): Promise<void> {
  return store === "hub"
    ? invalidateEcosystemServerBags(qc, HUB_ECOSYSTEM_ID)
    : qc.invalidateQueries({ queryKey: serverBagsKey(store) });
}

/** The create body: `key` + `value` required, `description` optional. */
// The admin document's body (`/system/server-bag`); the public create is ecosystem-scoped.
export type CreateBagBody = AdminRequestBody<"/system/server-bag", "post">;
/** The update body: `value`/`description`, both optional (partial patch). */
export type UpdateBagBody = { value?: unknown; description?: string };

function toBag(w: BagWire): ServerBag {
  return {
    key: w.key,
    value: w.value,
    description: w.description,
    createdAt: unixToIso(w.created),
    updatedAt: unixToIso(w.updated),
  };
}

/**
 * A hub ecosystem bag as the pane's row. `EcosystemServerBag` has the same five fields; they are
 * copied by name so a field that client grows later does not ride into the pane's rows unseen.
 */
function hubBag(bag: EcosystemServerBag): ServerBag {
  return {
    key: bag.key,
    value: bag.value,
    description: bag.description,
    createdAt: bag.createdAt,
    updatedAt: bag.updatedAt,
  };
}

async function fetchServerBags(store: BagStore): Promise<ServerBag[]> {
  if (store === "hub") {
    return (await ecosystemServerBagsApi.get(HUB_ECOSYSTEM_ID)).map(hubBag);
  }
  return (
    await listAllV1<BagWire>("/api/v1/server_bag", {}, {
      cursorOf: (row) => (row as BagWire).key,
    })
  ).map(toBag);
}

/** One store's bags. Each store is its own query: a failed read of one never shows the other's. */
export function useServerBags(store: BagStore): UseQueryResult<ServerBag[]> {
  return useQuery({
    queryKey: serverBagsKey(store),
    queryFn: (): Promise<ServerBag[]> => fetchServerBags(store),
  });
}

export function useCreateBag(
  store: BagStore,
): UseMutationResult<ServerBag, Error, CreateBagBody> {
  const qc = useQueryClient();
  return useMutation({
    mutationFn: async (data: CreateBagBody): Promise<ServerBag> => {
      if (store === "hub") {
        // The three fields are picked out by name so nothing else a caller put on the body (an
        // `ecosystem` of its own, say) can re-aim the write at another ecosystem.
        const { key, value, description } = data;
        return hubBag(await ecosystemServerBagsApi.create(HUB_ECOSYSTEM_ID, { key, value, description }));
      }
      return fromSystemBag(
        await authedJson<SystemBagWire>("/api/system/server-bag", {
          method: "POST",
          body: JSON.stringify(data),
        }),
      );
    },
    onSuccess: () => invalidateBags(qc, store),
  });
}

export function useUpdateBag(
  store: BagStore,
): UseMutationResult<ServerBag, Error, { key: string; changes: UpdateBagBody }> {
  const qc = useQueryClient();
  return useMutation({
    mutationFn: async ({ key, changes }: { key: string; changes: UpdateBagBody }): Promise<ServerBag> => {
      if (store === "hub") {
        // The two fields an update carries are picked out by name, as the create does: the client
        // spreads the body after its own `ecosystem`, so anything else a caller put on `changes`
        // (an `ecosystem` of its own, say) would re-aim the write at another ecosystem.
        const { value, description } = changes;
        return hubBag(await ecosystemServerBagsApi.update(HUB_ECOSYSTEM_ID, key, { value, description }));
      }
      const body: AdminRequestBody<"/system/server-bag/{key}", "put"> = changes;
      return fromSystemBag(
        await authedJson<SystemBagWire>(`/api/system/server-bag/${encodeURIComponent(key)}`, {
          method: "PUT",
          body: JSON.stringify(body),
        }),
      );
    },
    onSuccess: () => invalidateBags(qc, store),
  });
}

export function useDeleteBag(store: BagStore): UseMutationResult<void, Error, string> {
  const qc = useQueryClient();
  return useMutation({
    mutationFn: (key: string): Promise<void> =>
      store === "hub"
        ? ecosystemServerBagsApi.delete(HUB_ECOSYSTEM_ID, key)
        : authedRequest(`/api/system/server-bag/${encodeURIComponent(key)}`, { method: "DELETE" }),
    onSuccess: () => invalidateBags(qc, store),
  });
}

// ── Access Audit ───────────────────────────────────────────────────────────
//
// Admin-only READ of the access audit trail via the admin route `GET /api/system/access-audit`
// (newest first, page-numbered: `page`/`pageSize` in, `{items, page, pageSize, total}` out). Rows
// are written by the `/access` mutations (workspace role & assignment changes); this is the
// cross-workspace admin view. The row shape the pane consumes is hand-written here and
// `toAuditEvent` maps the wire row onto it.

/** One `team.access_audit` row, with the acting customer's email resolved server-side. */
export interface AccessAuditEvent {
  id: string;
  ownerKind: string;
  ownerId: string;
  actorKind: string;
  actorId: string;
  /** The acting customer's email; null for a persona actor (or an unresolved id). */
  actorEmail: string | null;
  action: string;
  subjectKind: string;
  subjectId: string;
  targetFeature: string;
  targetItemId: string;
  roleId: string;
  before: string;
  after: string;
  at: string;
}

type AuditPageWire = AdminSuccessBody<"/system/access-audit", "get">;
type AuditWire = AuditPageWire["items"][number];

/** The audit's before/after payloads are action-shaped JSON; the pane shows them as text. */
function auditText(v: unknown): string {
  if (v === null || v === undefined) return "";
  return typeof v === "string" ? v : JSON.stringify(v);
}

function toAuditEvent(w: AuditWire): AccessAuditEvent {
  return {
    id: w.id,
    ownerKind: w.ownerKind,
    ownerId: w.ownerId,
    actorKind: w.actorKind,
    actorId: w.actorId,
    actorEmail: w.actorEmail ?? null,
    action: w.action,
    subjectKind: w.subjectKind ?? "",
    subjectId: w.subjectId ?? "",
    targetFeature: w.targetFeature ?? "",
    targetItemId: w.targetItemId ?? "",
    roleId: w.roleId ?? "",
    before: auditText(w.before),
    after: auditText(w.after),
    at: w.at,
  };
}

/**
 * A log row's identity, for `useWindowedList`. Module-level, never an inline arrow: `getRowId` is a
 * dependency of the window's deduped `rows` memo, so a new function each render would rebuild (and
 * make every list downstream re-filter and re-sort) the whole window on every keystroke.
 */
const logRowId = (e: { id: string }): string => e.id;

/**
 * The route's `total` is a count over at most this many rows (accessAudit.ts's COUNT_CAP), so a
 * `total` at this value says only "this many or more".
 */
const AUDIT_COUNT_CAP = 10_000;

/**
 * One page of the audit, for the window. The legacy audit route pages by number, so the cursor IS
 * the page number: `after` undefined is page 1, and each page hands back the next page's number as
 * its `next`. Nothing is remembered between fetches, so a cursor survives a remount, a hydrated
 * cache or a reload. A cursor that is not a page number was never handed out, and is refused
 * rather than guessed at, since guessing page 1 would quietly restart the walk.
 *
 * Where the window ends: the route's `total` saturates at {@link AUDIT_COUNT_CAP}, but its paging
 * does not (it pages by OFFSET with no ceiling). Below the cap `total` is exact and ends the
 * window; at the cap it is only a lower bound, so the window goes on while pages come back full,
 * rather than claiming the trail ends at 10,000 rows when it does not.
 */
export async function fetchAccessAuditPage(
  after: string | undefined,
  pageSize: number,
): Promise<WindowPage<AccessAuditEvent>> {
  const page = after === undefined ? 1 : Number(after);
  if (!Number.isInteger(page) || page < 1) {
    throw new Error(`access audit: ${after} is not a page cursor`);
  }
  const res = await authedJson<AuditPageWire>(
    withV1Query("/api/system/access-audit", { page, pageSize }),
  );
  const saturated = res.total >= AUDIT_COUNT_CAP;
  const hasMore =
    res.items.length > 0 &&
    (saturated ? res.items.length >= res.pageSize : res.page * res.pageSize < res.total);
  return {
    items: res.items.map(toAuditEvent),
    hasMore,
    ...(hasMore ? { next: String(res.page + 1) } : {}),
  };
}

/**
 * The audit trail as a GROWING WINDOW rather than a page at a time.
 *
 * The trail is append-only and unbounded, so it is the one admin list that cannot be fetched
 * whole; `useWindowedList` is what lets it still be filtered and sorted like every other one. The
 * step stays 100 rows (the route clamps `pageSize` to 1..200). The route pages by offset, so a row
 * written while the window grows shifts a later page by one; the window's first-sighting dedupe
 * absorbs the repeat.
 */
export function useAccessAudit() {
  return useWindowedList<AccessAuditEvent>({
    key: ["admin", "access-audit"],
    getRowId: logRowId,
    pageSize: 100,
    fetchPage: fetchAccessAuditPage,
  });
}

// ── Operator Access ────────────────────────────────────────────────────────
//
// Admin-only READ of the operator log via the admin route `GET /api/system/operator-access`: one
// row per operator-mode transaction (migration 0298), newest first, `{items, hasMore}`, paged by
// its own `after` cursor (the id of the last row held) with `limit` rows a page. The window holds
// at most OPERATOR_ACCESS_WINDOW_CAP rows of one filter set, so an operator after something older
// narrows by time rather than walking further.

/**
 * The most rows of one filter set the Operator Access window holds before it asks the operator to
 * narrow. The /v1 gateway used to stop here (it paged within the route's widest page, 200). The
 * legacy route's `after` cursor could walk further, but the pane still stops at this many rows, so
 * the operator sees the same window as before.
 */
export const OPERATOR_ACCESS_WINDOW_CAP = 200;

/** One `system.operator_access` row: who acted in operator mode, when, on what request. */
export interface OperatorAccessEvent {
  id: string;
  /** Postgres timestamptz text (`2026-11-21 10:00:00.123+00`), as access-audit's `at`. */
  at: string;
  operatorAccountId: string;
  tokenId: string | null;
  method: string;
  path: string;
  /** The matched route pattern, where the request matched one. */
  route: string | null;
  targetEcosystemId: string | null;
  requestId: string | null;
  ip: string | null;
  userAgent: string | null;
}

/** The server-side filters. Ids are uuids; `from` (inclusive) and `to` (exclusive) are ISO text. */
export interface OperatorAccessFilters {
  operatorAccountId?: string;
  targetEcosystemId?: string;
  from?: string;
  to?: string;
}

type OperatorAccessPageWire = AdminSuccessBody<"/system/operator-access", "get">;
type OperatorAccessWire = OperatorAccessPageWire["items"][number];

function toOperatorAccessEvent(w: OperatorAccessWire): OperatorAccessEvent {
  return {
    id: w.id,
    at: w.at,
    operatorAccountId: w.operatorAccountId,
    tokenId: w.tokenId ?? null,
    method: w.method,
    path: w.path,
    route: w.route ?? null,
    targetEcosystemId: w.targetEcosystemId ?? null,
    requestId: w.requestId ?? null,
    ip: w.ip ?? null,
    userAgent: w.userAgent ?? null,
  };
}

/** A filter value, trimmed; blank means "no filter", so it is left off the query entirely. */
function filterValue(v: string | undefined): string | undefined {
  const t = v?.trim();
  return t ? t : undefined;
}

/** The filters with blanks dropped, in one fixed key order (the query key and the URL agree). */
export function normalizeOperatorAccessFilters(f: OperatorAccessFilters): OperatorAccessFilters {
  const out: OperatorAccessFilters = {};
  const operatorAccountId = filterValue(f.operatorAccountId);
  const targetEcosystemId = filterValue(f.targetEcosystemId);
  const from = filterValue(f.from);
  const to = filterValue(f.to);
  if (operatorAccountId) out.operatorAccountId = operatorAccountId;
  if (targetEcosystemId) out.targetEcosystemId = targetEcosystemId;
  if (from) out.from = from;
  if (to) out.to = to;
  return out;
}

/**
 * The collection URL carrying the filters, under the names the legacy route gives them (it keeps
 * snake_case query keys); the window adds `limit` and `after`.
 */
export function operatorAccessUrl(filters: OperatorAccessFilters = {}): string {
  const f = normalizeOperatorAccessFilters(filters);
  return withV1Query("/api/system/operator-access", {
    operator_account_id: f.operatorAccountId,
    target_ecosystem_id: f.targetEcosystemId,
    from: f.from,
    to: f.to,
  });
}

/**
 * The operator log as a GROWING WINDOW, one per filter set.
 *
 * The filters are part of the query key, so changing them starts a fresh window. That is why the
 * caller passes the APPLIED filters, never a field's live text: `useWindowedList`'s key must not
 * hold what the operator is still typing, or every keystroke would throw the window away.
 */
export function useOperatorAccess(
  filters: OperatorAccessFilters = {},
): WindowedList<OperatorAccessEvent> {
  const applied = normalizeOperatorAccessFilters(filters);
  return useWindowedList<OperatorAccessEvent>({
    key: ["admin", "operator-access", applied],
    getRowId: logRowId,
    pageSize: 100,
    fetchPage: async (after, pageSize) => {
      const page = await authedJson<OperatorAccessPageWire>(
        withV1Query(operatorAccessUrl(applied), { limit: pageSize, after }),
      );
      return { items: page.items.map(toOperatorAccessEvent), hasMore: page.hasMore };
    },
  });
}

// ── Messaging ────────────────────────────────────────────────────────────
//
// Admin messaging routes under `/api/v1/messaging` gated by isAdmin(): `GET /messages` (the
// log) and `POST /messages` (send), plus `status` and `templates`. The shared MessagingSurface
// still renders a page-numbered log with camelCase rows, so the hooks below adapt to that.

type MessageWire = SuccessBody<"/v1/messaging/messages", "get">["data"][number];

export interface MessageLogEntry {
  id: string;
  channel: string;
  recipient: string;
  subject: string | null;
  body: string | null;
  templateId: string | null;
  status: string;
  providerId: string | null;
  errorMessage: string | null;
  sentBy: string | null;
  origin: string;
  createdAt: string;
}
export interface MessageLogPage {
  items: MessageLogEntry[];
  page: number;
  pageSize: number;
  /**
   * `/v1` lists carry `has_more`, not a count, so this is the smallest figure that makes the
   * pager honest: exact once the last page is reached, one past this page while more follow.
   */
  total: number;
}
/** What the send form hands back — camelCase, mapped to the snake_case body in `useSendMessage`. */
export interface AdminSendMessageRequest {
  userId: string;
  channel: "email" | "sms";
  recipient?: string;
  subject?: string;
  body?: string;
  templateId?: string;
  templateVars?: Record<string, string>;
}

function toMessage(w: MessageWire): MessageLogEntry {
  return {
    id: w.id,
    channel: w.channel,
    recipient: w.recipient,
    subject: w.subject ?? null,
    // The /v1 list carries the text only on the operator log since tenant isolation phase 6.
    body: w.body ?? null,
    templateId: v1Id(w.template_id),
    status: w.status,
    providerId: v1Id(w.provider_id),
    errorMessage: w.error_message ?? null,
    sentBy: w.sent_by ?? null,
    origin: w.origin,
    createdAt: unixToIso(w.created),
  };
}

export function useMessageLog(page = 1, pageSize = 20) {
  return useQuery({
    queryKey: ["admin", "messaging", "log", page, pageSize],
    queryFn: async (): Promise<MessageLogPage> => {
      // Cursor paging has no "page N": walk to it, one request per page.
      let after: string | undefined;
      let current = await listV1Page<MessageWire>(
        withV1Query("/api/v1/messaging/messages", { limit: pageSize }),
      );
      for (let n = 1; n < page && current.hasMore && current.data.length > 0; n++) {
        after = current.data[current.data.length - 1]?.id;
        current = await listV1Page<MessageWire>(
          withV1Query("/api/v1/messaging/messages", { limit: pageSize, starting_after: after }),
        );
      }
      const items = current.data.map(toMessage);
      return {
        items,
        page,
        pageSize,
        total: current.hasMore ? page * pageSize + 1 : (page - 1) * pageSize + items.length,
      };
    },
  });
}

export function useSendMessage() {
  const qc = useQueryClient();
  return useMutation({
    mutationFn: (data: AdminSendMessageRequest) => {
      const body: Record<string, unknown> = {
        user_id: data.userId,
        channel: data.channel,
        ...(data.recipient !== undefined ? { recipient: data.recipient } : {}),
        ...(data.subject !== undefined ? { subject: data.subject } : {}),
        ...(data.body !== undefined ? { body: data.body } : {}),
        ...(data.templateId !== undefined ? { template_id: data.templateId } : {}),
        ...(data.templateVars !== undefined ? { template_vars: data.templateVars } : {}),
      };
      return authedJson<SuccessBody<"/v1/messaging/messages", "post", 201>>(
        "/api/v1/messaging/messages",
        { method: "POST", body: JSON.stringify(body) },
      );
    },
    onSuccess: () => qc.invalidateQueries({ queryKey: ["admin", "messaging"] }),
  });
}

// ── Feedback ─────────────────────────────────────────────────────────────
//
// `/api/v1/content/feedback`, fetched whole. The page and status arguments the old hook took
// were applied to an already-complete array, which is a pager that hid rows the caller had
// already paid for. The list filters and sorts client-side.
//
// LIMITATION: content.feedback carries an owner, so the list is owner-scoped to the caller — an
// admin currently sees only their OWN feedback, not every user's. A tenant-wide admin feedback
// panel needs an admin-gated backend endpoint; swap the URL here once it exists.

type FeedbackWire = SuccessBody<"/v1/content/feedback", "get">["data"][number];

/** A `content.feedback` row in the camelCase shape the pane consumes. */
export interface FeedbackSubmission {
  id: string;
  ecosystemId: string;
  userEmail: string;
  category: string;
  subject: string;
  body: string;
  platform: string;
  appVersion: string;
  osVersion: string;
  deviceInfo: string;
  status: string;
  adminNotes: string;
  createdAt: string;
  updatedAt: string;
}

function toFeedback(w: FeedbackWire): FeedbackSubmission {
  return {
    id: w.id,
    ecosystemId: v1Id(w.ecosystem_id),
    userEmail: w.user_email,
    category: w.category,
    subject: w.subject,
    body: w.body,
    platform: w.platform,
    appVersion: w.app_version,
    osVersion: w.os_version,
    deviceInfo: w.device_info,
    status: w.status,
    adminNotes: w.admin_notes,
    createdAt: unixToIso(w.created),
    updatedAt: unixToIso(w.updated),
  };
}

/** Every submission, newest first. */
export function useFeedback() {
  return useQuery({
    queryKey: ["admin", "feedback"],
    queryFn: async (): Promise<FeedbackSubmission[]> => {
      const rows = (await listAllV1<FeedbackWire>("/api/v1/content/feedback")).map(toFeedback);
      // The mapped array becomes the query cache's own value; it is a fresh array, so sorting
      // in place does not touch anything the fetch handed back.
      return rows.sort((a, b) =>
        a.createdAt < b.createdAt ? 1 : a.createdAt > b.createdAt ? -1 : 0,
      );
    },
  });
}

export function useUpdateFeedback() {
  const qc = useQueryClient();
  return useMutation({
    mutationFn: ({
      id,
      status,
      adminNotes,
    }: {
      id: string;
      status?: string;
      adminNotes?: string;
    }) => {
      // Only send fields the caller explicitly set, so an absent field is never
      // coerced to null by the partial update. Typed against the spec's update body.
      const body: Partial<RequestBody<"/v1/content/feedback/{id}", "post">> = {};
      if (status !== undefined) body.status = status;
      if (adminNotes !== undefined) body.admin_notes = adminNotes;
      return authedJson(
        `/api/v1/content/feedback/${encodeURIComponent(id)}`,
        {
          method: "POST",
          body: JSON.stringify(body),
        },
      );
    },
    onSuccess: () => qc.invalidateQueries({ queryKey: ["admin", "feedback"] }),
  });
}

// ── Messaging status + templates ─────────────────────────────────────────
export type MessagingStatus = SuccessBody<"/v1/messaging/status", "get">;

/** A messaging template in the shape the shared MessagingSurface reads. */
export interface MessagingTemplate {
  id: string;
  name: string;
  subject: string;
  htmlBody: string;
  textBody: string;
  smsBody?: string;
  category: string;
}
export type MessagingTemplateList = MessagingTemplate[];

type TemplateWire = SuccessBody<"/v1/messaging/templates", "get">["data"][number];

export function useMessagingStatus() {
  return useQuery({
    queryKey: ["admin", "messaging", "status"],
    queryFn: () => authedJson<MessagingStatus>("/api/v1/messaging/status"),
  });
}

export function useMessagingTemplates() {
  return useQuery({
    queryKey: ["admin", "messaging", "templates"],
    queryFn: async (): Promise<MessagingTemplateList> =>
      (await listAllV1<TemplateWire>("/api/v1/messaging/templates")).map((t) => ({
        id: t.id,
        name: t.name,
        subject: t.subject,
        htmlBody: t.html_body,
        textBody: t.text_body,
        ...(t.sms_body !== undefined ? { smsBody: t.sms_body } : {}),
        category: t.category,
      })),
  });
}

// ── Messaging providers ──────────────────────────────────────────────────
//
// The platform's own Postmark and Twilio, behind the admin routes under `/api/messaging/providers`
// (list GET, set PUT, remove DELETE, `test` and `rotate-webhook-secret` POSTs on the item path).
// They are stored under the hub's key, but they are the platform's, not a product's: the hub's
// Settings → Integrations refuses them since phase 3, and this is their one door. Every write
// refreshes the list and the status, because the status is what says whether a channel can send.
//
// The routes answer camelCase; the pane reads the snake_case row it always has, so each answer is
// copied onto that row here (`toProviderConfig`), field by field.

/** The two providers the platform sends with, in the order the pane shows them. */
export const MESSAGING_PROVIDER_IDS = ["postmark", "twilio"] as const;
export type MessagingProviderId = (typeof MESSAGING_PROVIDER_IDS)[number];

/** One masked provider config, as the pane reads it (a secret is only `has_secret`). */
export interface MessagingProviderConfig {
  id: string;
  ecosystem_id: string;
  provider_id: string;
  name: string;
  rdid: string | null;
  /** Non-secret config fields by key. */
  config: { [key: string]: unknown };
  has_secret: boolean;
  updated_by?: string | null;
  /** Unix seconds. */
  created?: number;
  /** Unix seconds. */
  updated?: number;
  /** Postmark's deliverability webhook registration (Postmark configs only). */
  deliverability_webhook?: {
    url: string;
    secret_header: string;
    secret: string | null;
    instruction: string;
  } | null;
}

/** One provider config row as the list serves it, and whether it is the row the platform sends with. */
export type MessagingProviderWire = MessagingProviderConfig & { active: boolean };

/** What a test send answers: `sent`, or `failed` with the provider's reason. */
export interface MessagingProviderTestResult {
  status: "sent" | "failed";
  /** The provider's message id, on success. */
  provider_id?: string;
  /** The failure reason, on failure. */
  error?: string;
}

type ProviderConfigWire = AdminSuccessBody<"/messaging/providers/{providerId}", "put">;
type ProviderListWire = AdminSuccessBody<"/messaging/providers", "get">;

/** A legacy camelCase provider config as the pane's snake_case row. */
function toProviderConfig(w: ProviderConfigWire): MessagingProviderConfig {
  const hook = w.deliverabilityWebhook;
  return {
    id: w.id,
    ecosystem_id: w.ecosystemId,
    provider_id: w.providerId,
    name: w.name,
    rdid: w.rdid ?? null,
    config: w.config,
    has_secret: w.hasSecret,
    ...(w.updatedBy !== undefined ? { updated_by: w.updatedBy } : {}),
    ...(w.createdAt !== undefined ? { created: isoToUnix(w.createdAt) } : {}),
    ...(w.updatedAt !== undefined ? { updated: isoToUnix(w.updatedAt) } : {}),
    ...(hook !== undefined
      ? {
          deliverability_webhook: hook
            ? {
                url: hook.url,
                secret_header: hook.secretHeader,
                secret: hook.secret ?? null,
                instruction: hook.instruction,
              }
            : null,
        }
      : {}),
  };
}

/** One config field the pane asks for, mirroring the backend's provider catalog. */
export interface MessagingProviderField {
  key: string;
  label: string;
  secret: boolean;
  required: boolean;
  placeholder?: string;
}

/**
 * The fields each provider takes. A copy of the backend's provider catalog
 * (`src/integration/providers/catalog.ts`), because the catalog is not on the wire for these two;
 * the backend still checks the merged config, so a drifted copy fails loudly on save.
 */
export const MESSAGING_PROVIDER_FIELDS: Record<MessagingProviderId, MessagingProviderField[]> = {
  postmark: [
    { key: "serverToken", label: "Server Token", secret: true, required: true },
    { key: "fromEmail", label: "From Email", secret: false, required: true, placeholder: "noreply@example.com" },
    { key: "broadcastStream", label: "Broadcast message stream", secret: false, required: false, placeholder: "broadcast" },
  ],
  twilio: [
    { key: "accountSid", label: "Account SID", secret: false, required: true },
    { key: "authToken", label: "Auth Token", secret: true, required: true },
    { key: "fromNumber", label: "From Number", secret: false, required: true, placeholder: "+15551234567" },
  ],
};

/** One row of the pane's Providers section: a provider, set or not, and what it can do. */
export interface MessagingProviderRow {
  providerId: MessagingProviderId;
  label: string;
  channel: "email" | "sms";
  /** The active config, or null when the provider is not set. */
  config: MessagingProviderWire | null;
  fields: MessagingProviderField[];
  /** Only Postmark owns an inbound webhook, so only Postmark offers a rotate. */
  canRotateWebhookSecret: boolean;
  /** A Twilio test has no default recipient; Postmark falls back to the caller's own email. */
  testNeedsRecipient: boolean;
}

/**
 * The pane's row model: one row per provider, set or not, built from the list. A provider may
 * have more than one stored row; the write routes act on the active one, so that is the one shown.
 */
export function messagingProviderRows(configs: MessagingProviderWire[]): MessagingProviderRow[] {
  return MESSAGING_PROVIDER_IDS.map((providerId) => {
    const mine = configs.filter((c) => c.provider_id === providerId);
    return {
      providerId,
      label: providerId === "postmark" ? "Postmark" : "Twilio",
      channel: providerId === "postmark" ? "email" : "sms",
      config: mine.find((c) => c.active) ?? null,
      fields: MESSAGING_PROVIDER_FIELDS[providerId],
      canRotateWebhookSecret: providerId === "postmark",
      testNeedsRecipient: providerId === "twilio",
    };
  });
}

export const MESSAGING_PROVIDERS_KEY = ["admin", "messaging", "providers"];

function invalidateMessagingProviders(qc: ReturnType<typeof useQueryClient>): Promise<void> {
  return Promise.all([
    qc.invalidateQueries({ queryKey: MESSAGING_PROVIDERS_KEY }),
    qc.invalidateQueries({ queryKey: ["admin", "messaging", "status"] }),
  ]).then(() => undefined);
}

export function useMessagingProviders(): UseQueryResult<MessagingProviderWire[]> {
  return useQuery({
    queryKey: MESSAGING_PROVIDERS_KEY,
    // `{data: [...]}`, unpaged: there are two providers, and a few stored rows at most.
    queryFn: async (): Promise<MessagingProviderWire[]> => {
      const res = await authedJson<ProviderListWire>("/api/messaging/providers");
      return res.data.map((row) => ({ ...toProviderConfig(row), active: row.active }));
    },
  });
}

/** Set or replace a provider. A blank secret keeps the stored one. */
export interface SetMessagingProviderVars {
  providerId: MessagingProviderId;
  fields: Record<string, string>;
  enabled?: boolean;
}

export function useSetMessagingProvider(): UseMutationResult<
  MessagingProviderConfig,
  Error,
  SetMessagingProviderVars
> {
  const qc = useQueryClient();
  return useMutation({
    mutationFn: async ({
      providerId,
      fields,
      enabled,
    }: SetMessagingProviderVars): Promise<MessagingProviderConfig> => {
      const body: AdminRequestBody<"/messaging/providers/{providerId}", "put"> = {
        fields,
        ...(enabled !== undefined ? { enabled } : {}),
      };
      // The legacy route updates (or creates) with a PUT on the item path.
      return toProviderConfig(
        await authedJson<ProviderConfigWire>(
          `/api/messaging/providers/${encodeURIComponent(providerId)}`,
          { method: "PUT", body: JSON.stringify(body) },
        ),
      );
    },
    onSuccess: () => invalidateMessagingProviders(qc),
  });
}

export function useRemoveMessagingProvider(): UseMutationResult<void, Error, MessagingProviderId> {
  const qc = useQueryClient();
  return useMutation({
    mutationFn: (providerId: MessagingProviderId) =>
      authedRequest(`/api/messaging/providers/${encodeURIComponent(providerId)}`, {
        method: "DELETE",
      }),
    onSuccess: () => invalidateMessagingProviders(qc),
  });
}

/** Send one fixed test message. `to` is optional for Postmark and required for Twilio. */
export interface TestMessagingProviderVars {
  providerId: MessagingProviderId;
  to?: string;
}

/** The `{ status: "failed", ... }` body of a test send's 422, or null for any other error. */
function failedSendBody(
  err: unknown,
): AdminSuccessBody<"/messaging/providers/{providerId}/test", "post"> | null {
  if (!(err instanceof AuthHttpError) || err.status !== 422) return null;
  const b = err.body;
  if (typeof b !== "object" || b === null || (b as { status?: unknown }).status !== "failed") {
    return null;
  }
  const { error, providerId } = b as { error?: unknown; providerId?: unknown };
  return {
    status: "failed",
    ...(typeof error === "string" ? { error } : {}),
    ...(typeof providerId === "string" ? { providerId } : {}),
  };
}

export function useTestMessagingProvider(): UseMutationResult<
  MessagingProviderTestResult,
  Error,
  TestMessagingProviderVars
> {
  const qc = useQueryClient();
  return useMutation({
    mutationFn: async ({
      providerId,
      to,
    }: TestMessagingProviderVars): Promise<MessagingProviderTestResult> => {
      const body: AdminRequestBody<"/messaging/providers/{providerId}/test", "post"> = to
        ? { to }
        : {};
      let res: AdminSuccessBody<"/messaging/providers/{providerId}/test", "post">;
      try {
        res = await authedJson<
          AdminSuccessBody<"/messaging/providers/{providerId}/test", "post">
        >(`/api/messaging/providers/${encodeURIComponent(providerId)}/test`, {
          method: "POST",
          body: JSON.stringify(body),
        });
      } catch (err) {
        // A send the provider refused answers 422 with the same result body ({ status: "failed",
        // error }), and it is logged. That is the test's answer, not a broken call, so it comes
        // back as a result; any other error is a real failure and is rethrown.
        const failed = failedSendBody(err);
        if (!failed) throw err;
        res = failed;
      }
      return {
        status: res.status,
        ...(res.providerId !== undefined ? { provider_id: res.providerId } : {}),
        ...(res.error !== undefined ? { error: res.error } : {}),
      };
    },
    // A test send is logged, sent or failed, so the message log refreshes along with the providers.
    onSuccess: () =>
      Promise.all([
        invalidateMessagingProviders(qc),
        qc.invalidateQueries({ queryKey: ["admin", "messaging", "log"] }),
      ]).then(() => undefined),
  });
}

export function useRotateMessagingWebhookSecret(): UseMutationResult<
  MessagingProviderConfig,
  Error,
  MessagingProviderId
> {
  const qc = useQueryClient();
  return useMutation({
    mutationFn: async (providerId: MessagingProviderId): Promise<MessagingProviderConfig> =>
      toProviderConfig(
        await authedJson<
          AdminSuccessBody<"/messaging/providers/{providerId}/rotate-webhook-secret", "post">
        >(`/api/messaging/providers/${encodeURIComponent(providerId)}/rotate-webhook-secret`, {
          method: "POST",
        }),
      ),
    onSuccess: () => invalidateMessagingProviders(qc),
  });
}
