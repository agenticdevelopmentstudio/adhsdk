"use client";

// The workspace bootstrap a SERVER component read, handed to the client tree (workspace-load-perf
// phase 7). The hub's server workspace gate reads the bootstrap with the caller's session cookie
// (`fetchWorkspaceBootstrapWire`, `@adh-sdk/data/server`) and passes the raw wire body here; this
// component maps it and writes it into the keys the hooks already read, so the server render draws
// the workspace instead of a blank page, and the browser's first render draws the same thing.
//
// What crosses from server to client is the wire body, the slug, the tenant, the subject and a
// timestamp. NEVER the token.
//
// Design: fishlampplanning `docs/planning/2026-12-02-workspace-load-perf-phase-7-design.md`,
// section 5.

import { HydrationBoundary, QueryClient, dehydrate } from "@tanstack/react-query";
import { readTokenSubject } from "@adh-sdk/auth/client";
import { createContext, useContext, useMemo, useState, type ReactElement, type ReactNode } from "react";
import { useToolkitQueryClient } from "./query";
import { SessionHintContext, type SessionHint } from "./tenant";
import { toWorkspaceBootstrap, type WorkspaceBootstrap, type WorkspaceBootstrapWire } from "./workspace-bootstrap";
import { writeWorkspaceBootstrap } from "./workspace-bootstrap-seed";
import type { WorkspaceRow } from "./workspaces";

/** What a server component hands {@link WorkspaceServerSeed}. Serialisable, and token-free. */
export interface WorkspaceServerSeedData {
  /** The workspace slug the request named. The answer is filed under the slug it resolved to
   *  (`workspace.slug`) and, when this differs, under this one too, so the page's hooks (which read
   *  with the slug the URL named) find it. */
  slug: string;
  /** The raw `/v1/workspaces/{slug}/bootstrap` body. Mapped here, not on the server: the mapping
   *  calls helpers from a "use client" module. */
  wire: WorkspaceBootstrapWire;
  /** The session cookie's tenant (`readHubSessionCookie(...).tenantId`). */
  tenantId: string | null;
  /** The session cookie's subject: the browser applies the seed only for this same user. */
  subject: string | null;
  /** When the server began the bootstrap read (ms). Every key is stamped with it, so an entry the
   *  browser already holds that is newer (an IndexedDB restore, a write) is left alone. */
  fetchedAt: number;
}

/** The seeded workspace rows, for a gate that must draw the same rows on the server and in the
 *  browser's first render, before `useWorkspaces` has settled. */
const ServerSeedRowsContext = createContext<{ rows: WorkspaceRow[]; subject: string | null } | null>(null);

/**
 * The workspace rows a {@link WorkspaceServerSeed} above the caller seeded, in the bare shape
 * `useWorkspaces` caches (slug, name, type), or null when there is no applied seed above it. A
 * gate reads `useWorkspaces().data ?? useServerSeedWorkspaces()`, so its first browser render
 * matches the server's even where `HydrationBoundary` defers an existing entry to an effect.
 *
 * In the browser it answers the rows only while the stored token's subject is still the seed's,
 * read at every render: after a sign-out, or a sign-in as someone else, the seed's rows belong to
 * a session that is gone, and it answers null.
 */
export function useServerSeedWorkspaces(): WorkspaceRow[] | null {
  const seeded = useContext(ServerSeedRowsContext);
  if (!seeded) return null;
  if (typeof window === "undefined") return seeded.rows;
  return seeded.subject !== null && readTokenSubject() === seeded.subject ? seeded.rows : null;
}

export interface WorkspaceServerSeedProps {
  seed: WorkspaceServerSeedData;
  children: ReactNode;
}

/**
 * Seed the toolkit query client with a workspace bootstrap a server component read, and provide
 * the session's tenant to `useTenantId` for the server render (the browser keys by its token).
 *
 * - ON THE SERVER it always applies, writing straight into the render's client (the one
 *   `ToolkitQueryProvider` pinned; mount this under one). Nothing subscribes during a server
 *   render, so the write notifies nobody.
 * - IN THE BROWSER it applies only when the stored token's subject is the seed's: anything else
 *   means the cookie is stale (a sign-out whose DELETE failed), and hydrating it would put one
 *   account's rows into another's cache. Then it renders its children bare, and React re-renders
 *   that subtree on the client. When it applies, it writes into a scratch client and hands the
 *   dehydrated state to a `HydrationBoundary` on the toolkit client: new keys land during render,
 *   an existing key is replaced in an effect and only when the seed is newer.
 *
 * The decision and the write are made once, on the first render.
 */
export function WorkspaceServerSeed({ seed, children }: WorkspaceServerSeedProps): ReactElement {
  const client = useToolkitQueryClient();
  const onServer = typeof window === "undefined";
  // The decision, made once. A seed whose wire does not map (a body `fetchWorkspaceBootstrapWire`
  // did not vet, or a mapping bug) does not apply either: the children render bare, exactly as
  // with no seed, rather than the render throwing.
  const [bootstrap] = useState<WorkspaceBootstrap | null>(() => {
    if (!onServer && (seed.subject === null || readTokenSubject() !== seed.subject)) return null;
    try {
      return toWorkspaceBootstrap(seed.wire);
    } catch {
      return null;
    }
  });
  const applies = bootstrap !== null;

  // Server: write into the render's client, once.
  useState(() => {
    if (onServer && bootstrap) writeWorkspaceBootstrap(client, seed.tenantId, bootstrap, seed.fetchedAt, seed.slug);
    return null;
  });

  // Browser: the same writes into a scratch client, dehydrated once for the HydrationBoundary.
  const [state] = useState(() => {
    if (onServer || !bootstrap) return null;
    const scratch = new QueryClient();
    writeWorkspaceBootstrap(scratch, seed.tenantId, bootstrap, seed.fetchedAt, seed.slug);
    return dehydrate(scratch);
  });

  const hint = useMemo<SessionHint>(
    () => ({ tenantId: seed.tenantId, subject: seed.subject }),
    [seed.tenantId, seed.subject],
  );
  const rows = useMemo(
    () =>
      bootstrap
        ? { rows: bootstrap.workspaces.map((r): WorkspaceRow => ({ slug: r.slug, name: r.name, type: r.type })), subject: seed.subject }
        : null,
    [bootstrap, seed.subject],
  );

  if (!applies) return <>{children}</>;
  const tree = (
    <SessionHintContext.Provider value={hint}>
      <ServerSeedRowsContext.Provider value={rows}>{children}</ServerSeedRowsContext.Provider>
    </SessionHintContext.Provider>
  );
  return state ? (
    <HydrationBoundary state={state} queryClient={client}>
      {tree}
    </HydrationBoundary>
  ) : (
    tree
  );
}
