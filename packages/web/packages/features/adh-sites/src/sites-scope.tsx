"use client";

// Whose sites the feature shows, and the context that hands that scope to the panes.

import { createContext, useContext, useEffect, useState, type ReactNode } from "react";
import { useWorkspaceDefaultEcosystemId } from "@adh-sdk/data/ecosystems";
import type { SitesView } from "./sites-path";

/** The workspace's Sites scope, as {@link useSitesScope} resolves it. */
export interface SitesScope {
  /** `none`: the workspace has no infrastructure ecosystem, so it has nowhere to keep sites. */
  status: "loading" | "error" | "none" | "ready";
  /** The ecosystem the sites live in; set when `status` is `ready`. */
  ecosystemId?: string;
  /** The caller manages the workspace's ecosystem: the manager routes, and every control. A plain
   *  member reads the visitor list and sees no controls. */
  canManage: boolean;
  /** The visitor routes' handle for the workspace's sites: the workspace slug. */
  owner: string;
  /** Why the resolution failed, when `status` is `error`. */
  error?: Error | null;
  /** Resolve it again: the "Try again" behind an `error`. */
  retry: () => void;
}

/**
 * Resolve the workspace's Sites scope from its infrastructure ecosystem. The sites live in that
 * ecosystem; `canManage` comes from the same resolution, and `owner` is the workspace slug.
 *
 * `ecosystemId`, when given, is the ecosystem to show instead: a host that opens Sites inside one
 * ecosystem (a product's Sites row) names it, and the scope is ready at once, as its manager. The
 * host renders it only once it KNOWS the viewer manages that ecosystem, so `canManage` is true;
 * the workspace's own resolution is not consulted for it. "Knows" matters: the product's pane can
 * render while the ecosystem's row is still loading, and a host that named the ecosystem then
 * handed a plain member the manager's controls (ProductsFeature waits on `ctx.canManage`).
 */
export function useSitesScope(workspaceSlug: string, ecosystemId?: string): SitesScope {
  // Called either way: a hook is never conditional. Its answer is cached per workspace and unused
  // when an ecosystem is named.
  const eco = useWorkspaceDefaultEcosystemId(workspaceSlug);
  if (ecosystemId) return { status: "ready", ecosystemId, canManage: true, owner: workspaceSlug, retry: () => {} };
  const status: SitesScope["status"] = eco.isPending
    ? "loading"
    : eco.isLoadingError
      ? "error"
      : eco.ecosystemId
        ? "ready"
        : "none";
  return {
    status,
    ecosystemId: eco.ecosystemId,
    canManage: status === "ready" && eco.canManage,
    owner: workspaceSlug,
    error: eco.error,
    retry: eco.refetch,
  };
}

/** What every Sites pane reads from {@link SitesScopeContext}. Provided only once the scope is ready. */
export interface SitesScopeValue {
  ecosystemId: string;
  canManage: boolean;
  /** The workspace slug: the handle a plain member's list is read by. Never a site's address. */
  owner: string;
  /**
   * The first segment of this ecosystem's site addresses, `/<siteHandle>/sites/<slug>`: the
   * ECOSYSTEM's handle (adhbackend migration 0341), which is the workspace's own slug only for the
   * workspace's own ecosystem. Undefined while a named ecosystem's handle is still being read, so
   * a pane shows no address rather than the workspace's.
   */
  siteHandle: string | undefined;
  workspaceSlug: string;
  /** Go to another Sites view (the host turns it into a URL below `/<workspace>/sites`). */
  navigate: (view: SitesView) => void;
  /** The feature's one clock (epoch ms), redrawn every 30 seconds: pass it to the `site-time`
   *  helpers so every relative time on the page moves together and none is computed in render. */
  now: number;
}

/** The Sites scope for the panes. Null outside {@link AdhSitesFeature}; read it with {@link useSitesContext}. */
export const SitesScopeContext = createContext<SitesScopeValue | null>(null);

/** Read the Sites scope. Throws outside the feature, where a pane has no workspace to show. */
export function useSitesContext(): SitesScopeValue {
  const value = useContext(SitesScopeContext);
  if (!value) throw new Error("useSitesContext: a Sites pane rendered outside AdhSitesFeature");
  return value;
}

/** How often the feature's clock redraws. */
const CLOCK_MS = 30_000;

/** The Sites pages' ticking clock (epoch ms), redrawn every 30 seconds: the manager's panes read it
 *  from the scope, and the visitor view, which has no scope, runs its own. */
export function useSitesNow(): number {
  const [now, setNow] = useState(() => Date.now());
  useEffect(() => {
    const id = setInterval(() => setNow(Date.now()), CLOCK_MS);
    return () => clearInterval(id);
  }, []);
  return now;
}

/** Provide the scope to the panes, with the feature's one ticking clock. */
export function SitesScopeProvider({
  value,
  children,
}: {
  value: Omit<SitesScopeValue, "now">;
  children: ReactNode;
}) {
  const now = useSitesNow();
  return <SitesScopeContext.Provider value={{ ...value, now }}>{children}</SitesScopeContext.Provider>;
}
