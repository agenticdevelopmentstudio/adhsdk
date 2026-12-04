"use client";

// Seeding the workspace bootstrap into the keys the hooks already read, and starting it early.
//
// `fetchWorkspaceBootstrap` answers everything a workspace page reads first in one request; this
// module puts each field where its hook looks, so no hook changes and every one finds its answer in
// cache. Every key comes from the builder its hook reads through — never a copied literal — and
// every value is the shape that hook's `queryFn` returns.

import type { QueryClient, QueryKey } from "@tanstack/react-query";
import { readAccessToken, readTokenSubject } from "@adh-sdk/auth/client";
import { getToolkitQueryClient } from "./query";
import { tenantIdFromToken } from "./tenant";
import { resourceItemQueryKey } from "./use-resource-item";
import { WORKSPACE_ROWS_QUERY_KEY, type WorkspaceRow } from "./workspaces";
import { WORKSPACE_PREFS_CACHE_KEY, WORKSPACE_PREFS_ID } from "./workspace-prefs";
import { ecosystemFeatureKeys } from "./ecosystems/ecosystem-features";
import { workspaceDefaultEcosystemKey } from "./ecosystems/use-workspace-default-ecosystem";
import { workspaceHubEcosystemKey } from "./ecosystems/use-workspace-hub-ecosystem";
import { fetchWorkspaceBootstrap, type WorkspaceBootstrap } from "./workspace-bootstrap";

/** The reserved selector for "the workspace /home would open": the caller's saved preference when
 *  it names one of their workspaces, else their first. `~` is never in a slug. The answer's
 *  `workspace.slug` says which workspace it resolved to. */
export const HOME_WORKSPACE = "~home";

/** How long a bootstrap answer counts as fresh: long enough that `/auth/callback`'s call and
 *  `/home`'s mount share one request. */
const BOOTSTRAP_STALE_MS = 30_000;

/** The key one bootstrap answer lives under on the toolkit client: tenant-scoped, one entry per
 *  slug or selector. */
export function workspaceBootstrapKey(
  tenantId: string | null,
  slugOrHome: string,
): readonly ["workspace-bootstrap", string | null, string] {
  return ["workspace-bootstrap", tenantId, slugOrHome] as const;
}

/** Write `value` under `key` unless the key already holds data at least as new as `startedAt`:
 *  a write made while the bootstrap was in flight (a prefs PUT, an invalidation's refetch) wins. */
function seedKey(client: QueryClient, key: QueryKey, value: unknown, startedAt: number): void {
  const state = client.getQueryState(key);
  if (state && state.data !== undefined && state.dataUpdatedAt >= startedAt) return;
  client.setQueryData(key, value, { updatedAt: startedAt });
}

/** True while the session is still the one a bootstrap was started for: the current access token's
 *  tenant is `tenantId` and, when `subject` is given, its subject is `subject`. Not every key the
 *  seed writes names the tenant (`WORKSPACE_ROWS_QUERY_KEY`, the catalog), and none names the user,
 *  while the toolkit client is process-wide — so an answer that lands after a sign-out and another
 *  account's sign-in must write nothing, or the new account is served the old one's workspaces. */
function sessionMatches(tenantId: string | null, subject: string | null | undefined): boolean {
  if (tenantIdFromToken(readAccessToken()) !== tenantId) return false;
  return subject === undefined || readTokenSubject() === subject;
}

/** `useWorkspaces` caches `workspacesApi.listAll()`'s bare rows; the bootstrap's carry two
 *  ecosystem ids more, which that entry has never held. */
function toWorkspaceRow(r: WorkspaceRow): WorkspaceRow {
  return { slug: r.slug, name: r.name, type: r.type };
}

/**
 * Write the bootstrap `b` into the keys the hooks read, on `client`, with NO session check: the
 * caller has already established that `b` is `tenantId`'s. {@link seedWorkspaceBootstrap} is this
 * plus the check against the access token in storage; the server seed (`WorkspaceServerSeed`)
 * calls this directly, because on the server there is no storage to check and the session is the
 * cookie's.
 *
 * `startedAt` is when the bootstrap request began: a key is written only when it holds no data or
 * data older than that, and is stamped `updatedAt: startedAt`.
 *
 * Features, their availability and the catalog are written only when the workspace has a default
 * ecosystem, under that ecosystem's id (the one the server read them for). A `null` `features` or
 * `unavailableFeatures` means the server did not read it, so it writes nothing and the hook asks.
 *
 * The answer itself is filed under {@link workspaceBootstrapKey} for the slug it resolved to, so a
 * later {@link startWorkspaceBootstrap} for that slug joins it inside the 30 s stale window rather
 * than asking again.
 *
 * `requestedSlug`, when given and different from the slug the answer resolved to (the URL named
 * the workspace in another form than its canonical slug), files the answer and the two per-slug
 * ecosystem keys under it as well: the page's hooks read with the slug the URL named, and they must
 * find the seed there. {@link HOME_WORKSPACE} is a selector, not a slug, so under it only the
 * answer is filed.
 */
export function writeWorkspaceBootstrap(
  client: QueryClient,
  tenantId: string | null,
  b: WorkspaceBootstrap,
  startedAt: number,
  requestedSlug?: string,
): void {
  const slug = b.workspace.slug;
  seedKey(client, workspaceBootstrapKey(tenantId, slug), b, startedAt);
  seedKey(client, WORKSPACE_ROWS_QUERY_KEY, b.workspaces.map(toWorkspaceRow), startedAt);
  seedKey(client, resourceItemQueryKey(tenantId, WORKSPACE_PREFS_CACHE_KEY, WORKSPACE_PREFS_ID), b.prefs, startedAt);
  seedKey(client, workspaceDefaultEcosystemKey(tenantId, slug), b.defaultEcosystem, startedAt);
  seedKey(client, workspaceHubEcosystemKey(tenantId, slug), b.hubEcosystemId, startedAt);
  if (requestedSlug !== undefined && requestedSlug !== "" && requestedSlug !== slug) {
    seedKey(client, workspaceBootstrapKey(tenantId, requestedSlug), b, startedAt);
    if (requestedSlug !== HOME_WORKSPACE) {
      seedKey(client, workspaceDefaultEcosystemKey(tenantId, requestedSlug), b.defaultEcosystem, startedAt);
      seedKey(client, workspaceHubEcosystemKey(tenantId, requestedSlug), b.hubEcosystemId, startedAt);
    }
  }
  const eco = b.defaultEcosystem;
  if (!eco) return;
  if (b.features !== null) seedKey(client, ecosystemFeatureKeys.provisioned(eco.id), b.features, startedAt);
  if (b.unavailableFeatures !== null) {
    seedKey(client, ecosystemFeatureKeys.availability(eco.id), b.unavailableFeatures, startedAt);
  }
  seedKey(client, ecosystemFeatureKeys.catalog, b.catalog, startedAt);
}

/**
 * Write the bootstrap `b` into the keys the hooks read, on `client` (the toolkit client — every one
 * of these keys lives there), through {@link writeWorkspaceBootstrap}.
 *
 * `tenantId` (and `subject`, the token's `sub`, when given) name the session the bootstrap was
 * started for. When the current access token no longer matches them — the user signed out, or
 * another account signed in while the request was in flight — NOTHING is written, to any key.
 */
export function seedWorkspaceBootstrap(
  client: QueryClient,
  tenantId: string | null,
  b: WorkspaceBootstrap,
  startedAt: number,
  subject?: string | null,
): void {
  if (!sessionMatches(tenantId, subject)) return;
  writeWorkspaceBootstrap(client, tenantId, b, startedAt);
}

/**
 * Fetch the bootstrap for `slugOrHome` (a slug, or {@link HOME_WORKSPACE}) on the toolkit client and
 * seed it. Two calls inside the 30 s stale window share one request: `/auth/callback`'s kick and
 * `/home`'s mount join the same fetch. Asked for `~home`, the answer is also stored under the slug
 * it resolved to, so a later `/<slug>` call finds it.
 *
 * Never throws and never retries: a failure resolves `null`, and the hooks fall back to their own
 * requests. With no access token it resolves `null` without a request. An answer that arrives after
 * the session changed (another tenant or user signed in) seeds nothing, is not cached under its own
 * key either, and resolves `null`.
 */
export async function startWorkspaceBootstrap(slugOrHome: string): Promise<WorkspaceBootstrap | null> {
  const token = readAccessToken();
  if (!token) return null;
  const tenantId = tenantIdFromToken(token);
  const subject = readTokenSubject();
  const client = getToolkitQueryClient();
  try {
    return await client.fetchQuery({
      queryKey: workspaceBootstrapKey(tenantId, slugOrHome),
      queryFn: async () => {
        // Inside the queryFn, so a joined call neither restarts the clock nor seeds twice.
        const startedAt = Date.now();
        const b = await fetchWorkspaceBootstrap(slugOrHome);
        // Thrown, not returned: fetchQuery would otherwise cache the old session's answer under
        // the bootstrap key, which names the tenant but not the user.
        if (!sessionMatches(tenantId, subject)) throw new Error("The session changed during the workspace bootstrap.");
        // Also files a `~home` answer under the slug it resolved to (`writeWorkspaceBootstrap`).
        seedWorkspaceBootstrap(client, tenantId, b, startedAt, subject);
        return b;
      },
      staleTime: BOOTSTRAP_STALE_MS,
      retry: false,
    });
  } catch {
    return null;
  }
}
