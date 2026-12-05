"use client";

// Per-ecosystem SERVER BAGS (arbitrary key → JSON config values this product's backend
// reads at runtime) for ONE ecosystem — the per-product analogue of the admin site's
// GLOBAL server-bags page. Wired to the backend's /v1/server_bag route (the ecosystem rides as
// `ecosystem`): CREATE (POST /v1/server_bag, value required) and UPDATE (POST /v1/server_bag/{key},
// partial) are split so a "New bag" whose key
// already exists is a 409, not a silent overwrite; the key is IMMUTABLE. Mirrors
// signin-apps.ts.
//
// Hand-written wire types, for the reason feature-flags.ts states.

import type { QueryClient } from "@tanstack/react-query";
import { authedJson, authedRequest, listAllV1, unixToIso, withV1Query } from "../http";
import { enc, sortByText } from "../client-helpers";

export interface EcosystemServerBag {
  key: string;
  value: unknown;
  description: string;
  createdAt: string;
  updatedAt: string;
}

/** POST create body — key + value (required) + optional description. */
export interface EcosystemServerBagCreate {
  key: string;
  value: unknown;
  description?: string;
}

/** Update body — value and/or description (at least one). */
export interface EcosystemServerBagUpdate {
  value?: unknown;
  description?: string;
}

const BASE = "/api/v1/server_bag";

/** `/v1/server_bag` row. `value` is a JSON bag and passes through unchanged. */
interface BagRow {
  key: string;
  value: unknown;
  description: string;
  created: number;
  updated: number;
}

const toBag = (r: BagRow): EcosystemServerBag => ({
  key: r.key,
  value: r.value,
  description: r.description,
  createdAt: unixToIso(r.created),
  updatedAt: unixToIso(r.updated),
});

const bagCursor = (row: unknown): string | undefined => (row as { key?: string }).key;

export const ecosystemServerBagsApi = {
  /** All bags for the ecosystem, alphabetized by key (the pane filters this list). */
  async get(ecoId: string): Promise<EcosystemServerBag[]> {
    const rows = await listAllV1<BagRow>(withV1Query(BASE, { ecosystem: ecoId }), {}, { cursorOf: bagCursor });
    return sortByText(rows.map(toBag), (b) => b.key);
  },

  /** Create one bag (409 if the key already exists). */
  async create(ecoId: string, body: EcosystemServerBagCreate): Promise<EcosystemServerBag> {
    const row = await authedJson<BagRow>(BASE, {
      method: "POST",
      body: JSON.stringify({ ecosystem: ecoId, ...body }),
    });
    return toBag(row);
  },

  /** Update one existing bag by key (404 if it doesn't exist; the key itself is immutable). */
  async update(
    ecoId: string,
    key: string,
    body: EcosystemServerBagUpdate,
  ): Promise<EcosystemServerBag> {
    const row = await authedJson<BagRow>(`${BASE}/${enc(key)}`, {
      method: "POST",
      body: JSON.stringify({ ecosystem: ecoId, ...body }),
    });
    return toBag(row);
  },

  async delete(ecoId: string, key: string): Promise<void> {
    await authedRequest(withV1Query(`${BASE}/${enc(key)}`, { ecosystem: ecoId }), { method: "DELETE" });
  },
};

// ── Cache keys ───────────────────────────────────────────────────────────────
//
// The same split as feature-flags.ts: the per-ecosystem Server bags pane and the admin console's
// hub store both cache an ecosystem's bags, neither may import the other, so both keys are spelled
// here and a write from either side refreshes both through {@link invalidateEcosystemServerBags}.

/** The key the per-ecosystem Server bags pane reads one ecosystem's bags under. */
export type EcosystemServerBagsKey = readonly ["ecosystem-server-bags", string | undefined];

/** The per-ecosystem Server bags pane's key; see {@link EcosystemServerBagsKey}. */
export function ecosystemServerBagsKey(ecosystemId: string | undefined): EcosystemServerBagsKey {
  return ["ecosystem-server-bags", ecosystemId];
}

/** The key the admin console reads one ecosystem's bags under (it does so for the hub's only). */
export type AdminEcosystemServerBagsKey = readonly ["admin", "server-bag", string];

/** The admin console's key for an ecosystem's bags; see {@link AdminEcosystemServerBagsKey}. */
export function adminEcosystemServerBagsKey(ecosystemId: string): AdminEcosystemServerBagsKey {
  return ["admin", "server-bag", ecosystemId];
}

/**
 * Refresh every cached read of one ecosystem's bags after a write to them: the per-ecosystem
 * pane's, and the admin console's (cached for the hub ecosystem only, so for any other id the
 * second invalidation matches nothing).
 */
export async function invalidateEcosystemServerBags(
  client: QueryClient,
  ecosystemId: string,
): Promise<void> {
  await Promise.all([
    client.invalidateQueries({ queryKey: ecosystemServerBagsKey(ecosystemId) }),
    client.invalidateQueries({ queryKey: adminEcosystemServerBagsKey(ecosystemId) }),
  ]);
}
