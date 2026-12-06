"use client";

import { useQuery, useMutation, useQueryClient } from "@tanstack/react-query";
import type { components } from "@adh-sdk/adh-api-types";
import { isoToUnix } from "@adh-sdk/auth/client";
import { authedJson, authedRequest } from "./http";
import type { AdminRequestBody, AdminSuccessBody } from "./types";
import { snakeKeys } from "./auth-config";
import type { Snaked } from "./insight";
import { fetchV1WindowPage, useWindowedList, type WindowedList } from "./windowed";

// ── LLM provider-template catalog ───────────────────────────────────────────
//
// The reads are public and stay on `/v1/provider_templates` (the list, and its
// `include[]` forms). The writes, the probe and the catalog sync are admin-only
// and go to the legacy admin routes `/persona/provider-templates*` of the admin
// document, which take and answer camelCase bodies; the mappers below turn them
// into, and out of, the snake_case `/v1` shapes this module has always used, so
// the panes see no change. Not a generic-CRUD table: `models` is a nested child
// list synced declaratively (the full desired name set, not a diff) and
// `connectionSpec` is a typed JSON column, so this is a hand-written client like
// oauth/feature-flags/server-bag.
//
// Types are spec-derived (@adh-sdk/adh-api-types for the `/v1` shapes, the admin
// document for the legacy ones) so a backend schema change (new field, renamed
// key, a new providerKind) fails this file's tsc instead of drifting silently at
// runtime.

export type ProviderTemplate = components["schemas"]["ProviderTemplate"];
export type ProviderTemplateModel = components["schemas"]["ProviderTemplateModel"];
export type ProviderConnectionSpec = components["schemas"]["ProviderConnectionSpec"];
export type ProviderTemplateVerifyResult = AdminSuccessBody<
  "/persona/provider-templates/{id}/verify",
  "post"
>;

type AdminSyncKeysAnswer = AdminSuccessBody<"/persona/provider-templates/{id}/sync-keys", "get">;
type AdminSyncRun = AdminSuccessBody<
  "/persona/provider-templates/sync-status",
  "get"
>["sources"][number];

/** Operator-only upstream sync mapping (null when a template never syncs). */
export type TemplateSyncKeys = Snaked<AdminSyncKeysAnswer["syncKeys"]>;
/**
 * A source's last run. Its own fields are snake_cased; `detail` is not. The admin document types
 * `detail` as a free-form map (`additionalProperties: true`) whose keys are the sync's data
 * (`modelsUpserted`, ...), not schema fields, so it is passed through exactly as the route sent it.
 */
export type CatalogSyncRun = Snaked<Omit<AdminSyncRun, "detail">> & {
  detail?: AdminSyncRun["detail"];
};
export interface CatalogSyncOutcome {
  source: AdminSuccessBody<
    "/persona/provider-templates/sync",
    "post"
  >["outcomes"][number]["source"];
  ok: boolean;
  error?: string;
  templates_touched: number;
  models_upserted: number;
  models_deleted: number;
}
/** The last run per source, from `GET /persona/provider-templates/sync-status`. */
export type SyncStatusResult = { sources: CatalogSyncRun[] };
export type RunSyncResult = { outcomes: CatalogSyncOutcome[] };
/** A template's sync mapping, as the edit dialog reads it: at `sync_keys.sync_keys`. */
export type TemplateSyncKeysResult = { sync_keys: { sync_keys: TemplateSyncKeys } };

/** The update body: every field optional; `models` present = full desired set;
 *  `connection_spec` object replaces, `null` clears, omitted leaves untouched. */
export interface UpdateProviderTemplateInput {
  provider_kind?: AdminUpdateBody["providerKind"];
  name?: string;
  base_url?: string;
  documentation_url?: string | null;
  status_url?: string | null;
  connection_spec?: ProviderConnectionSpec;
  sync_keys?: TemplateSyncKeys;
  available_via?: AdminUpdateBody["availableVia"];
  modalities?: AdminUpdateBody["modalities"];
  models?: AdminUpdateBody["models"];
}
/** The create body: provider_kind/name/base_url required, the rest optional. */
export type CreateProviderTemplateInput = UpdateProviderTemplateInput &
  Required<Pick<UpdateProviderTemplateInput, "provider_kind" | "name" | "base_url">>;

// ── The legacy wire shapes, and the mappers to and from the `/v1` ones ───────

type AdminTemplate = AdminSuccessBody<"/persona/provider-templates/{id}", "put">;
type AdminTemplateModel = AdminTemplate["models"][number];
type AdminConnectionSpec = AdminTemplate["connectionSpec"];
type AdminCreateBody = AdminRequestBody<"/persona/provider-templates", "post">;
type AdminUpdateBody = AdminRequestBody<"/persona/provider-templates/{id}", "put">;
type AdminSyncKeys = AdminUpdateBody["syncKeys"];
type AdminSyncOutcome =
  AdminSuccessBody<"/persona/provider-templates/sync", "post">["outcomes"][number];

const toConnectionSpec = (w: AdminConnectionSpec): ProviderConnectionSpec =>
  w === null
    ? null
    : {
        spec_version: w.specVersion,
        url_vars: w.urlVars,
        header_vars: w.headerVars,
        auth: w.auth && {
          type: w.auth.type,
          header: w.auth.header,
          scheme: w.auth.scheme,
          region: w.auth.region,
          token_url: w.auth.tokenUrl,
        },
        default_query: w.defaultQuery,
        extra_headers: w.extraHeaders,
      };

const fromConnectionSpec = (s: ProviderConnectionSpec): AdminConnectionSpec =>
  s === null
    ? null
    : {
        specVersion: s.spec_version,
        urlVars: s.url_vars,
        headerVars: s.header_vars,
        auth: s.auth && {
          type: s.auth.type,
          header: s.auth.header,
          scheme: s.auth.scheme,
          region: s.auth.region,
          tokenUrl: s.auth.token_url,
        },
        defaultQuery: s.default_query,
        extraHeaders: s.extra_headers,
      };

const fromSyncKeys = (k: TemplateSyncKeys): AdminSyncKeys =>
  k === null
    ? null
    : { modelsDev: k.models_dev, openrouter: k.openrouter, arenaVendor: k.arena_vendor };

const toModel = (w: AdminTemplateModel): ProviderTemplateModel => ({
  id: w.id,
  name: w.name,
  description: w.description,
  metadata: w.metadata,
  source: w.source,
  last_synced_at: w.lastSyncedAt,
  created: isoToUnix(w.createdAt),
});

/** A legacy template as the `/v1` shape this module returns (ISO times become unix seconds). */
const toTemplate = (w: AdminTemplate): ProviderTemplate => ({
  id: w.id,
  provider_kind: w.providerKind,
  name: w.name,
  base_url: w.baseUrl,
  documentation_url: w.documentationUrl,
  status_url: w.statusUrl,
  connection_spec: toConnectionSpec(w.connectionSpec),
  available_via: w.availableVia,
  modalities: w.modalities,
  created: isoToUnix(w.createdAt),
  updated: isoToUnix(w.updatedAt),
  models: w.models.map(toModel),
});

/**
 * An update body in the legacy field names. Only the fields present are sent: `models` present is
 * the full desired set, `connection_spec` null clears it, and an omitted field is left untouched.
 */
const toUpdateBody = (input: UpdateProviderTemplateInput): AdminUpdateBody => ({
  ...(input.provider_kind !== undefined ? { providerKind: input.provider_kind } : {}),
  ...(input.name !== undefined ? { name: input.name } : {}),
  ...(input.base_url !== undefined ? { baseUrl: input.base_url } : {}),
  ...(input.documentation_url !== undefined ? { documentationUrl: input.documentation_url } : {}),
  ...(input.status_url !== undefined ? { statusUrl: input.status_url } : {}),
  ...(input.connection_spec !== undefined
    ? { connectionSpec: fromConnectionSpec(input.connection_spec) }
    : {}),
  ...(input.sync_keys !== undefined ? { syncKeys: fromSyncKeys(input.sync_keys) } : {}),
  ...(input.available_via !== undefined ? { availableVia: input.available_via } : {}),
  ...(input.modalities !== undefined ? { modalities: input.modalities } : {}),
  ...(input.models !== undefined ? { models: input.models } : {}),
});

/** The create body: the update mapping, plus the three fields create requires. */
const toCreateBody = (input: CreateProviderTemplateInput): AdminCreateBody => ({
  ...toUpdateBody(input),
  providerKind: input.provider_kind,
  name: input.name,
  baseUrl: input.base_url,
});

const toSyncOutcome = (w: AdminSyncOutcome): CatalogSyncOutcome => ({
  source: w.source,
  ok: w.ok,
  ...(w.error !== undefined ? { error: w.error } : {}),
  templates_touched: w.templatesTouched,
  models_upserted: w.modelsUpserted,
  models_deleted: w.modelsDeleted,
});

/**
 * The provider-template catalog as a GROWING WINDOW, in the server's own order.
 *
 * This used to take `q` and `page` and hand them to the server, which set the operator's filter
 * and the pager against each other: a search matched forty templates, the table showed the first
 * twenty, and the rest sat behind a control that reset every time another character was typed.
 * Searching happens in the browser now, over rows already fetched, and the window only ever grows
 * — the route caps a page at 100, so a catalog past that gets a Load-more that APPENDS rather
 * than a pager that exchanges one slice for another.
 */
export function useProviderTemplateWindow(): WindowedList<ProviderTemplate> {
  return useWindowedList<ProviderTemplate>({
    key: ["admin", "llm-providers", "templates"],
    getRowId: (t) => t.id,
    // The route's own maximum page. Asking for more is refused, so this is the largest
    // honest fetch — and most deployments hold the whole catalog in the first one.
    pageSize: 100,
    fetchPage: (after, pageSize) =>
      fetchV1WindowPage<ProviderTemplate>("/api/v1/provider_templates", after, pageSize),
  });
}

export function useCreateProviderTemplate() {
  const qc = useQueryClient();
  return useMutation({
    mutationFn: async (input: CreateProviderTemplateInput): Promise<ProviderTemplate> =>
      toTemplate(
        await authedJson<AdminSuccessBody<"/persona/provider-templates", "post", 201>>(
          "/api/persona/provider-templates",
          { method: "POST", body: JSON.stringify(toCreateBody(input)) },
        ),
      ),
    onSuccess: () =>
      qc.invalidateQueries({ queryKey: ["admin", "llm-providers", "templates"] }),
  });
}

export function useUpdateProviderTemplate() {
  const qc = useQueryClient();
  return useMutation({
    mutationFn: async ({
      id,
      ...input
    }: UpdateProviderTemplateInput & { id: string }): Promise<ProviderTemplate> =>
      toTemplate(
        await authedJson<AdminTemplate>(`/api/persona/provider-templates/${id}`, {
          method: "PUT",
          body: JSON.stringify(toUpdateBody(input)),
        }),
      ),
    // The sync mapping lives in its OWN query (it isn't on the template DTO), so
    // it needs its own invalidation: a PUT can change it, and the app's 30s
    // staleTime would otherwise re-serve the pre-save mapping to a dialog
    // reopened within the window — which the next save would write back.
    onSuccess: (_data, { id }) => {
      qc.invalidateQueries({ queryKey: ["admin", "llm-providers", "templates"] });
      qc.invalidateQueries({ queryKey: syncKeysQueryKey(id) });
    },
  });
}

export function useDeleteProviderTemplate() {
  const qc = useQueryClient();
  return useMutation({
    mutationFn: (id: string) =>
      authedRequest(`/api/persona/provider-templates/${id}`, { method: "DELETE" }),
    onSuccess: () =>
      qc.invalidateQueries({ queryKey: ["admin", "llm-providers", "templates"] }),
  });
}

/**
 * Probe a template's live endpoint with a caller-supplied key. The key is used
 * for this one request only — the backend never persists it, and this hook
 * caches nothing (no queryKey, no invalidation): a verify result is a
 * point-in-time probe outcome, not state to keep around.
 */
export function useVerifyProviderTemplate() {
  return useMutation({
    mutationFn: ({
      id,
      apiKey,
      baseUrl,
    }: {
      id: string;
      apiKey: string;
      baseUrl?: string;
    }): Promise<ProviderTemplateVerifyResult> => {
      const body: AdminRequestBody<"/persona/provider-templates/{id}/verify", "post"> = {
        apiKey,
        ...(baseUrl?.trim() ? { baseUrl: baseUrl.trim() } : {}),
      };
      // The legacy result is `{ ok, models?, error? }`, already the `/v1` shape.
      return authedJson<AdminSuccessBody<"/persona/provider-templates/{id}/verify", "post">>(
        `/api/persona/provider-templates/${id}/verify`,
        { method: "POST", body: JSON.stringify(body) },
      );
    },
  });
}

// ── Catalog sync (admin) ─────────────────────────────────────────────────────
//
// The template catalog is refreshed from upstream sources (models.dev /
// OpenRouter / arena) on a TTL; these hooks expose the operator controls that
// sit alongside the CRUD table — read the last run per source, force a round
// now, and read a single template's operator-only sync-key mapping when editing.

/** Last catalog-sync run per source (admin). */
export function useSyncStatus() {
  return useQuery({
    queryKey: ["llm-sync-status"],
    queryFn: async (): Promise<SyncStatusResult> => {
      const res = await authedJson<
        AdminSuccessBody<"/persona/provider-templates/sync-status", "get">
      >("/api/persona/provider-templates/sync-status");
      // `detail` is a free-form map keyed by data, so only the run's own fields change case.
      return {
        sources: res.sources.map(({ detail, ...run }) => ({
          ...snakeKeys(run),
          ...(detail !== undefined ? { detail } : {}),
        })),
      };
    },
  });
}

/**
 * Force a full catalog-sync round NOW (bypassing the TTL) and return per-source
 * outcomes. Invalidates both the sync-status query and the template list, since
 * a round can upsert/delete synced model rows on the templates it touches.
 */
export function useRunSync() {
  const qc = useQueryClient();
  return useMutation({
    mutationFn: async (): Promise<RunSyncResult> => {
      const res = await authedJson<AdminSuccessBody<"/persona/provider-templates/sync", "post">>(
        "/api/persona/provider-templates/sync",
        { method: "POST" },
      );
      return { outcomes: res.outcomes.map(toSyncOutcome) };
    },
    onSuccess: () => {
      qc.invalidateQueries({ queryKey: ["llm-sync-status"] });
      qc.invalidateQueries({ queryKey: ["admin", "llm-providers", "templates"] });
    },
  });
}

/** Query key for one template's sync mapping — shared with the update mutation,
 *  which must invalidate it (see `useUpdateProviderTemplate`). */
export function syncKeysQueryKey(id: string | null) {
  return ["llm-sync-keys", id] as const;
}

/**
 * A single template's operator-only upstream sync mapping — the public template
 * DTO omits it, so the edit dialog fetches it separately. Enabled only when
 * editing (a real `id`); in create mode there is nothing to fetch.
 */
export function useTemplateSyncKeys(id: string | null) {
  return useQuery({
    queryKey: syncKeysQueryKey(id),
    queryFn: async (): Promise<TemplateSyncKeysResult> => {
      const res = await authedJson<AdminSyncKeysAnswer>(
        `/api/persona/provider-templates/${encodeURIComponent(id ?? "")}/sync-keys`,
      );
      return { sync_keys: { sync_keys: res.syncKeys && snakeKeys(res.syncKeys) } };
    },
    enabled: id !== null,
  });
}
