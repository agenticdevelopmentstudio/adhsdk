"use client";

import { createContext, useCallback, useContext, useMemo, type ReactNode } from "react";

import { useResourceItemQuery } from "@adh-sdk/data";
import type { RealmCatalog } from "@adh-sdk/data/gamification";
// The key and loader live in first-read.ts, which the idle warmer reads too.
import { REALM_CATALOG_KEY, loadRealmCatalog } from "./first-read";

/**
 * The realm's effective catalog, fetched ONCE for however many sections read it.
 *
 * Badges and the level ladder arrive in the same GET …/catalog response and are edited by
 * two different topics, so neither can own the fetch: splitting them into
 * {@link CatalogSection} and {@link LevelsSection} without this would issue two identical
 * requests wherever both are shown (the hub's combined pane), and — worse — leave each
 * section's copy stale after the other's write. A ladder PUT changes the badge rows'
 * `source` tags, which is exactly why the pre-split editor re-read the catalog after saving
 * levels.
 *
 * One provider, one `refresh`, so a write in either section re-reads for both.
 *
 * The catalog is CACHED per realm, so returning to a realm shows its badges and ladder on the
 * first frame and re-reads behind them. The provider still exists for the reason above — the
 * cache would keep two sections' reads down to one request, but not the "a ladder write restages
 * the badge rows" coupling, which is a fact about this response, not about caching.
 */
interface RealmCatalogValue {
  catalog: RealmCatalog | null;
  /** The load error, already turned into something a user can read. */
  loadError: string | null;
  refresh: () => Promise<void>;
}

const RealmCatalogContext = createContext<RealmCatalogValue | null>(null);

export function useRealmCatalog(): RealmCatalogValue {
  const ctx = useContext(RealmCatalogContext);
  if (!ctx) {
    throw new Error("useRealmCatalog must be used inside a <RealmCatalogProvider>");
  }
  return ctx;
}

export function RealmCatalogProvider({
  ecosystemId,
  children,
}: {
  ecosystemId?: string;
  children: ReactNode;
}) {
  const { item: catalog, error: loadError, reload } = useResourceItemQuery<RealmCatalog>(
    REALM_CATALOG_KEY,
    ecosystemId ?? null,
    loadRealmCatalog,
    { reportErrors: false },
  );

  // Swallowing, because every caller re-reads AFTER its own write succeeded: a failed re-read must
  // not be reported as a failed save. It still reaches the screen — as `loadError`.
  const refresh = useCallback(() => reload().catch(() => {}), [reload]);

  const value = useMemo<RealmCatalogValue>(
    () => ({ catalog, loadError, refresh }),
    [catalog, loadError, refresh],
  );

  return <RealmCatalogContext.Provider value={value}>{children}</RealmCatalogContext.Provider>;
}
