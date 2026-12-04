// The workspace bootstrap, read on the SERVER: what the hub's server workspace gate calls to seed
// a signed-in workspace page's first render (workspace-load-perf phase 7).
//
// SERVER ONLY, and free of client code: it imports nothing but types, so a server component can
// call it. That is why it returns the RAW wire body rather than the mapped `WorkspaceBootstrap`:
// the mapping (`toWorkspaceBootstrap`) calls helpers exported from a "use client" module, which a
// server component would receive as client references. The mapping runs in the browser-and-server
// client component `WorkspaceServerSeed` instead. `tools/check_boundaries.py` holds this: a module
// under a `server/` directory may not reach a "use client" module through a value import.
//
// It sends the caller's own token, read from the hub's HttpOnly session cookie, to the backend,
// which verifies it as it verifies every Bearer. The token never leaves the server: this returns
// only the body.
//
// Design: fishlampplanning `docs/planning/2026-12-02-workspace-load-perf-phase-7-design.md`,
// section 4.

import type { WorkspaceBootstrapWire } from "../workspace-bootstrap";

export interface FetchWorkspaceBootstrapWireOptions {
  /** The backend's origin, e.g. `process.env.API_BACKEND_URL`. A trailing slash is tolerated.
   *  Deliberately required: no production fallback, so a host missing its variable never sends
   *  a token to the wrong backend. */
  baseUrl: string;
  /** The caller's access token, sent as `Authorization: Bearer`. */
  token: string;
  /** The workspace slug, as the URL names it. Encoded here. */
  slug: string;
  /** Give up after this long and answer null: the page then renders without a seed. */
  timeoutMs: number;
}

/**
 * `GET {baseUrl}/v1/workspaces/{slug}/bootstrap` with the caller's Bearer token.
 *
 * Answers the parsed wire body on a 200 and null on anything else — any other status (a 401 for a
 * revoked token, a 404 for a workspace the caller is not a member of, a 5xx), a redirect, a
 * timeout, a network error or a body that is not JSON. It NEVER throws: every null means "render
 * the page the way it renders with no seed", and the server gate has nothing better to do with an
 * error than that.
 */
export async function fetchWorkspaceBootstrapWire(
  options: FetchWorkspaceBootstrapWireOptions,
): Promise<WorkspaceBootstrapWire | null> {
  const { baseUrl, token, slug, timeoutMs } = options;
  try {
    const origin = baseUrl.trim().replace(/\/+$/, "");
    if (!origin || !token || !slug) return null;
    const res = await fetch(`${origin}/v1/workspaces/${encodeURIComponent(slug)}/bootstrap`, {
      method: "GET",
      headers: { Authorization: `Bearer ${token}`, Accept: "application/json" },
      cache: "no-store",
      // A redirect is never followed: following one would carry the Bearer somewhere else.
      redirect: "manual",
      signal: AbortSignal.timeout(timeoutMs),
    });
    if (res.status !== 200) return null;
    const body: unknown = await res.json();
    if (!body || typeof body !== "object" || Array.isArray(body)) return null;
    return body as WorkspaceBootstrapWire;
  } catch {
    return null;
  }
}
