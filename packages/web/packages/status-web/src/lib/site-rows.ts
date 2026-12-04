import { endpointHasUrl } from "@adh-sdk/deploy-platform/engine";
import { hostEnv } from "@adh-sdk/deploy-platform/canon";
import { type SiteGroupView, type SiteView } from "../api/monitored-sites";
import { hostOf } from "./url";

/** Environment implied by a URL — `staging.x.com` → staging, plain apex → production.
 *  Empty string when the URL has no parseable host (e.g. the `https://` placeholder),
 *  so the UI can show a dash rather than a misleading "production". */
export function envOf(url: string): string {
  let host = "";
  try {
    host = new URL(url).hostname;
  } catch {
    host = "";
  }
  return host ? hostEnv(host) : "";
}

/** The list/label form of a site's URL. The host alone collides when two
 *  endpoints share a host (different path), so include the path to tell them
 *  apart. */
export function siteUrlLabel(url: string): string {
  if (!endpointHasUrl(url)) return "(no url · deploys only)";
  const host = hostOf(url);
  try {
    const path = new URL(url).pathname;
    return path && path !== "/" ? host + path : host;
  } catch {
    return host;
  }
}

/** The name of the group a site belongs to ("—" when unresolvable). */
export function groupOfSite(sites: SiteView[], groups: SiteGroupView[], siteId: string): string {
  const site = sites.find((s) => s.id === siteId);
  return groups.find((g) => g.id === site?.groupId)?.name ?? "—";
}

/** The text a Sites row shows: the URL label, and its group and environment beneath. */
export interface SiteRowText {
  label: string;
  sublabel: string;
}

/** What the Sites rail shows for one endpoint. */
export function siteRowText(
  endpoint: { url: string; siteId: string; environment?: string | null },
  sites: SiteView[],
  groups: SiteGroupView[],
): SiteRowText {
  return {
    label: siteUrlLabel(endpoint.url),
    sublabel: `${groupOfSite(sites, groups, endpoint.siteId)} · ${endpoint.environment ?? envOf(endpoint.url)}`,
  };
}

/**
 * Whether the Sites text filter keeps a row. It matches only what the row SHOWS — its label
 * or its sublabel, each on its own, as the rail underlines them — so a site is never listed
 * without the typed letters visible in it. A needle spanning the two would list a site with
 * nothing underlined, and the raw URL is never consulted: its scheme ("http", "s") matched
 * every site with nothing on screen to say why. An empty or blank filter keeps every row.
 */
export function matchesShownText(row: SiteRowText, filter: string): boolean {
  const needle = filter.trim().toLowerCase();
  if (!needle) return true;
  return row.label.toLowerCase().includes(needle) || row.sublabel.toLowerCase().includes(needle);
}
