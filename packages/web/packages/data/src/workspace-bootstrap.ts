// Everything a workspace page reads before it can draw, in one request: the client for the
// backend's `GET /v1/workspaces/{slug}/bootstrap`.
//
// Today a workspace load is a waterfall — the workspace list, the user's prefs, the default
// ecosystem, the hub-data ecosystem, then the DEFAULT ecosystem's features, their availability and
// the catalog. The bootstrap answers all of them at once; each field maps onto the query a hook
// already reads (see the key builders `ecosystemFeatureKeys`, `workspaceDefaultEcosystemKey` and
// `workspaceHubEcosystemKey`), so a caller can seed those caches and the hooks never ask.
// `features` and `unavailableFeatures` belong to `defaultEcosystem.id` — never to
// `hubEcosystemId` — so they seed `ecosystemFeatureKeys.provisioned(defaultEcosystem.id)` and
// `ecosystemFeatureKeys.availability(defaultEcosystem.id)`.
//
// Wire types are hand-written rather than imported from `@adh-sdk/adh-api-types`:
// `tools/check_boundaries.py` refuses that import from this package. They are held to the spec
// the sanctioned way round, by adh-api-types' `data-workspace-bootstrap-wire.test-d.ts`.

import { authedJson } from "./http";
import { enc } from "./client-helpers";
import { fromV1 } from "./v1-case";
import type { WorkspaceRow, WorkspaceType } from "./workspaces";
import type { WorkspacePrefs } from "./workspace-prefs";
import {
  toCatalogFeature,
  toProvisionedFeature,
  type CatalogFeature,
  type CatalogRow,
  type ProvisionedFeature,
  type ProvisionedRow,
  type UnavailableFeature,
} from "./ecosystems/ecosystem-features";

// ── Wire ──────────────────────────────────────────────────────────────────────

/** One workspace row as the bootstrap sends it: the `/v1/workspaces` row plus the two ecosystem
 *  ids that row now carries. */
export interface WorkspaceBootstrapRowWire {
  slug: string;
  name: string;
  type: WorkspaceType;
  default_ecosystem_id: string | null;
  hub_ecosystem_id: string | null;
}

/** The `/v1/workspaces/{slug}/bootstrap` body. Not a list and not wrapped, but STAMPED: the gateway
 *  tags it `object: "workspace_bootstrap"` as it does any single object, and the spec declares the
 *  200 body as `allOf [{ object: const "workspace_bootstrap" }, WorkspaceBootstrap]`. The mapping
 *  ignores the tag; it is declared here so the drift gate's key coverage sees it. */
export interface WorkspaceBootstrapWire {
  object?: "workspace_bootstrap";
  workspace: WorkspaceBootstrapRowWire;
  workspaces: WorkspaceBootstrapRowWire[];
  prefs: { slug?: string };
  default_ecosystem: { id: string; can_manage: boolean } | null;
  hub_ecosystem_id: string | null;
  features: ProvisionedRow[] | null;
  unavailable_features: UnavailableFeature[] | null;
  catalog: CatalogRow[];
}

// ── Mapped ────────────────────────────────────────────────────────────────────

/** A workspace row with the ecosystems its pages read: the default (infrastructure) one, and the
 *  one its hub data lives in. Either is `null` when the workspace has none. */
export type WorkspaceBootstrapRow = WorkspaceRow & {
  defaultEcosystemId: string | null;
  hubEcosystemId: string | null;
};

/**
 * The bootstrap, mapped. `features` and `unavailableFeatures` are the workspace's DEFAULT
 * ecosystem's (`defaultEcosystem.id`), not the hub-data ecosystem's (`hubEcosystemId`), which may
 * be a different ecosystem: a caller seeds them under
 * `ecosystemFeatureKeys.provisioned(defaultEcosystem.id)` and
 * `ecosystemFeatureKeys.availability(defaultEcosystem.id)`. Both are `null` when the server did not
 * read them (a team, no default ecosystem, or a caller who may not read its features): a caller
 * seeds nothing from a `null` and the hook asks for itself, exactly as it does today.
 */
export interface WorkspaceBootstrap {
  /** The slug's row (the first match, as a bare `/<slug>` resolves it). */
  workspace: WorkspaceBootstrapRow;
  /** The caller's whole list, in the order `GET /workspaces` returns it. */
  workspaces: WorkspaceBootstrapRow[];
  /** `{}` when the user has never chosen. */
  prefs: WorkspacePrefs;
  defaultEcosystem: { id: string; canManage: boolean } | null;
  hubEcosystemId: string | null;
  /** `defaultEcosystem.id`'s features — seed `ecosystemFeatureKeys.provisioned(defaultEcosystem.id)`. */
  features: ProvisionedFeature[] | null;
  /** `defaultEcosystem.id`'s availability — seed `ecosystemFeatureKeys.availability(defaultEcosystem.id)`. */
  unavailableFeatures: UnavailableFeature[] | null;
  catalog: CatalogFeature[];
}

function toBootstrapRow(r: WorkspaceBootstrapRowWire): WorkspaceBootstrapRow {
  const row = fromV1<WorkspaceBootstrapRow>(r);
  return {
    ...row,
    defaultEcosystemId: row.defaultEcosystemId ?? null,
    hubEcosystemId: row.hubEcosystemId ?? null,
  };
}

/** The wire body as the caller reads it. Pure, so a test can pin the mapping without a fetch. */
export function toWorkspaceBootstrap(w: WorkspaceBootstrapWire): WorkspaceBootstrap {
  return {
    workspace: toBootstrapRow(w.workspace),
    workspaces: w.workspaces.map(toBootstrapRow),
    prefs: w.prefs?.slug !== undefined ? { slug: w.prefs.slug } : {},
    defaultEcosystem: w.default_ecosystem
      ? { id: w.default_ecosystem.id, canManage: w.default_ecosystem.can_manage !== false }
      : null,
    hubEcosystemId: w.hub_ecosystem_id ?? null,
    features: w.features ? w.features.map(toProvisionedFeature) : null,
    unavailableFeatures: w.unavailable_features
      ? w.unavailable_features.map((u) => ({ key: u.key, reason: u.reason }))
      : null,
    catalog: w.catalog.map(toCatalogFeature),
  };
}

// ── Client ────────────────────────────────────────────────────────────────────

/** Everything the workspace `slug`'s page reads first, in one authed GET. A 404 (no such
 *  workspace for this caller) and a 401 throw, as every `authedJson` read does. */
export async function fetchWorkspaceBootstrap(slug: string): Promise<WorkspaceBootstrap> {
  const body = await authedJson<WorkspaceBootstrapWire>(`/api/v1/workspaces/${enc(slug)}/bootstrap`);
  return toWorkspaceBootstrap(body);
}
