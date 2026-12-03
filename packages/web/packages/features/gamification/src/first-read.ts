// The Gamification pane's first reads — their cache keys and loaders — in one place, so the pane's
// sections and the idle warmer read the same definition and cannot drift apart. (dry)
//
// The combined pane reads three things at once when it mounts: the realm config, the realm catalog
// (badges and the level ladder), and the custom event types. `warmGamification` reads all three on
// the bootstrap's default ecosystem — the one the hub's topic gate scopes the pane to.
//
// Each loader reports its unexpected failures through its `report` parameter, the auth reporter by
// default — the pane's path. The warmer passes `null`: a failed speculative read is not an incident
// (no user saw it), and reporting it would bury the real pane-open failures.
//
// The gate also reads the ecosystem's product site, and this warmer does NOT warm it: that warmer
// is `warmProductSite` in @adh-sdk/ecosystem-config, which this package does not depend on. The
// hub's warmer table, which composes the packages, runs it first.

import { reportUnexpectedAuthError } from "@adh-sdk/auth";
import {
  isForbidden,
  prefetchResourceItem,
  prefetchResourceList,
  type WorkspaceWarmer,
} from "@adh-sdk/data";
import {
  gamificationApi,
  type RealmCatalog,
  type RealmConfig,
  type RealmEventType,
} from "@adh-sdk/data/gamification";
import { forbiddenAware } from "./err-text";

/** The item cache key a realm's config is read (and written) under. */
export const REALM_CONFIG_KEY = "realm-config";

/** The item cache key a realm's catalog is read under. */
export const REALM_CATALOG_KEY = "realm-catalog";

/**
 * Read one realm's gamification config, classifying the failure itself.
 *
 * A 403 is EXPECTED here — it is what a realm the caller cannot administer returns — so it becomes
 * a sentence about permissions and is deliberately NOT reported as an incident. That is why the
 * call site passes `reportErrors: false`: this function reports the failures worth reporting, and
 * one failure reported twice under two contexts would be worse than none.
 *
 * Module scope, so one identity serves every mount. The realm is the query key's id, not something
 * closed over.
 *
 * `report` is where an unexpected failure is reported: the auth reporter by default (the pane's
 * path), `null` from the idle warmer — a failed guess no user saw is not an incident.
 */
export async function loadRealmConfig(
  ecosystemId: string,
  report: typeof reportUnexpectedAuthError | null = reportUnexpectedAuthError,
): Promise<RealmConfig> {
  try {
    return await gamificationApi.getRealmConfig(ecosystemId);
  } catch (err) {
    if (isForbidden(err)) {
      throw new Error("You don't have access to this realm's gamification settings.");
    }
    report?.(err, { feature: "gamification-realm", step: "load" });
    // A non-Error rejection would otherwise reach the user as the hook's generic wording; keep the
    // sentence this pane has always shown for it.
    throw err instanceof Error ? err : new Error("Failed to load gamification settings.");
  }
}

/**
 * Read one realm's catalog, classifying the failure itself — a 403 becomes a sentence about
 * permissions and is not reported, for the same reasons as {@link loadRealmConfig}, and `report` is
 * the same parameter.
 */
export async function loadRealmCatalog(
  ecosystemId: string,
  report: typeof reportUnexpectedAuthError | null = reportUnexpectedAuthError,
): Promise<RealmCatalog> {
  try {
    return await gamificationApi.getCatalog(ecosystemId);
  } catch (err) {
    if (isForbidden(err)) throw new Error("You don't have access to this realm's catalog.");
    report?.(err, { feature: "gamification-catalog", step: "load" });
    // A non-Error rejection would otherwise reach the user as the hook's generic wording; keep the
    // sentence this provider has always shown for it.
    throw err instanceof Error ? err : new Error("Failed to load the catalog.");
  }
}

/** The list cache key of one realm's custom event types. */
export function eventTypesCacheKey(ecosystemId: string | undefined): string {
  return `realm:${ecosystemId ?? ""}:event-types`;
}

/** The event-types section's error wording, bound once: its load and its writes share one
 *  forbidden sentence. */
export const eventTypesErrText = forbiddenAware(
  "You don't have access to change this realm's event types.",
);

/**
 * Read one realm's custom event types. A 403 is EXPECTED on a realm the caller cannot author, so
 * it is not an incident: anything else is reported here and rethrown with the section's own
 * wording, which is why the call site passes `reportErrors: false`. `report` is the same parameter as
 * {@link loadRealmConfig}'s.
 */
export async function loadEventTypes(
  ecosystemId: string | undefined,
  report: typeof reportUnexpectedAuthError | null = reportUnexpectedAuthError,
): Promise<RealmEventType[]> {
  if (!ecosystemId) return [];
  try {
    return await gamificationApi.listEventTypes(ecosystemId);
  } catch (err) {
    if (!isForbidden(err)) {
      report?.(err, { feature: "gamification-event-types", step: "load" });
    }
    throw new Error(eventTypesErrText(err, "Failed to load event types."));
  }
}

/** Warm the realm config, the catalog and the event types on the default ecosystem, through the
 *  pane's loaders with reporting off. Never throws. */
export const warmGamification: WorkspaceWarmer = async (ctx) => {
  const ecosystemId = ctx.defaultEcosystemId;
  if (!ecosystemId) return;
  await Promise.all([
    prefetchResourceItem(ctx.client, ctx.tenantId, REALM_CONFIG_KEY, ecosystemId, (id) =>
      loadRealmConfig(id, null),
    ),
    prefetchResourceItem(ctx.client, ctx.tenantId, REALM_CATALOG_KEY, ecosystemId, (id) =>
      loadRealmCatalog(id, null),
    ),
    prefetchResourceList(ctx.client, ctx.tenantId, eventTypesCacheKey(ecosystemId), () =>
      loadEventTypes(ecosystemId, null),
    ),
  ]);
};
