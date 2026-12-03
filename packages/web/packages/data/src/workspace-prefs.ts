"use client";

// Which workspace /home's chooser last landed on — the answer that has to travel.
//
// The family spans ~45 sites across as many registrable domains, so there is no shared origin
// and no shared cookie domain: a browser-local copy cannot follow a signed-in user from one
// site to the next. The SERVER row (settings.workspace, the `workspace_prefs` include of GET/POST /v1/account) is the
// source of truth; localStorage is a per-browser CACHE of it that exists so the first paint
// doesn't wait on a round trip — SiteHomeShell seeds its first resolution from
// `readCachedWorkspace()` synchronously and lets `get()` settle behind it. (Unlike
// @adh-sdk/themes's appearance cache, this one carries no clear-on-sign-out: the shell
// validates any cached slug against the signed-in user's own workspace list before it can
// affect anything, so a stale entry from a previous user is inert.)

import { authedJson, withV1Query } from "./http";
import { dataConfig } from "./config";

/** What the server remembers about the caller's workspace choice. Empty for a first-time user. */
export interface WorkspacePrefs {
  /** The chosen workspace's slug. Absent when the user has never chosen. */
  slug?: string;
}

// Same `{prefix}:…` scheme as ftd-storage's keys, so a non-adh host that sets
// configureData({ storageKeyPrefix }) namespaces this too.
const key = (): string => `${dataConfig().storageKeyPrefix}:home:workspace`;

/** The cached slug, or null (server-side, never chosen, or storage unreadable). */
export function readCachedWorkspace(): string | null {
  if (typeof window === "undefined") return null;
  try {
    return localStorage.getItem(key());
  } catch {
    return null;
  }
}

/** Cache the chosen slug for this browser. Best effort — see readCachedWorkspace. */
export function writeCachedWorkspace(slug: string): void {
  try {
    localStorage.setItem(key(), slug);
  } catch {
    // ignore storage failures (private mode, quota)
  }
}

const ACCOUNT = "/api/v1/account";

export const workspacePrefsApi = {
  /** The caller's stored choice. `{}` when they have never chosen — never a 404. */
  async get(): Promise<WorkspacePrefs> {
    const body = await authedJson<{ workspace_prefs?: { prefs?: WorkspacePrefs } }>(
      withV1Query(ACCOUNT, { "include[]": "workspace_prefs" }),
    );
    return body.workspace_prefs?.prefs ?? {};
  },
  /** Replace the stored choice. A full representation, like the appearance update. */
  async put(prefs: WorkspacePrefs): Promise<void> {
    await authedJson(ACCOUNT, {
      method: "POST",
      body: JSON.stringify({ workspace_prefs: prefs }),
    });
  },
};

/**
 * The preference row's identity in the shared item cache
 * (`resourceItemQueryKey(tenantId, WORKSPACE_PREFS_CACHE_KEY, WORKSPACE_PREFS_ID)`). A collection of
 * exactly one member — the signed-in caller's own row — so the id is a constant: the tenant segment
 * already separates one signed-in caller from the next. Exported so every reader and writer of the
 * row (`/home`'s `useWorkspaceRoute`, the header's `useWorkspacePreference`, the workspace
 * bootstrap's seed) shares ONE entry; two keys would let a pick in the header leave `/home`
 * resolving the old preference from its cache. It lives here, beside the API it caches and outside
 * any React module, so a non-React writer can name it.
 */
export const WORKSPACE_PREFS_CACHE_KEY = "workspace-prefs";
export const WORKSPACE_PREFS_ID = "me";

/** The row's loader. Module scope: the item hook holds `load` in a dependency array. */
export const loadWorkspacePrefs = (): Promise<WorkspacePrefs> => workspacePrefsApi.get();
