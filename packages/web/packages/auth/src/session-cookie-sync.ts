'use client'

// Keep the hub's session cookie in step with the access token in localStorage.
//
// The hub's server renders a signed-in workspace page from an HttpOnly copy of the access token
// (`__Host-adh_hub_at`, see `./server/session-cookie.ts`). Script cannot write an HttpOnly cookie,
// so a same-origin route on the host (`/api/hub-session` on the hub) sets it from a Bearer header
// and clears it on DELETE. This module calls that route from the one place every token change is
// already announced, `onSessionChange`, so the cookie follows each sign-in, refresh and sign-out
// and cannot drift from the token.
//
// OPT-IN. Nothing happens until a host calls `configureSessionCookieSync`, and only the hub does.
// A host that keeps its token in memory on purpose (an `AccessTokenSource`, the product admin
// console) is skipped even if it calls it: a cookie would defeat the point of the source.
//
// Design: fishlampplanning `docs/planning/2026-12-02-workspace-load-perf-phase-7-design.md`,
// section 3.

import { authConfig } from './config'
import { tokenExpiresAtMs } from './jwt-claims'
import { reportUnexpectedAuthError } from './report'
import { accessTokenSource, onSessionChange, readTokens } from './tokens'

export interface SessionCookieSyncOptions {
  /** The host's same-origin route that sets the cookie on POST (Bearer) and clears it on
   *  DELETE, e.g. `/api/hub-session`. */
  path: string
}

/** Where the `exp` (seconds) of the token last synced is kept: a sibling of the tokens key. While a
 *  sign-out's DELETE is unconfirmed it holds {@link CLEAR_PENDING} instead. */
function markerKey(): string {
  return `${authConfig().storageKey}:cookie-exp`
}

/** The marker while a DELETE has been sent but not answered with success. Never equal to an `exp`
 *  (a number), so a token present at the next sync always POSTs over it. */
const CLEAR_PENDING = 'clear-pending'

function readMarker(): string | null {
  try {
    return window.localStorage.getItem(markerKey())
  } catch {
    return null
  }
}

function writeMarker(value: string | null): void {
  try {
    if (value === null) window.localStorage.removeItem(markerKey())
    else window.localStorage.setItem(markerKey(), value)
  } catch {
    /* storage unavailable: the next change syncs again, which is harmless */
  }
}

let configuredPath: string | null = null
let unsubscribe: (() => void) | null = null
// Single flight: one request at a time, so the route sees them in order. A change that lands
// while one is in flight only marks `pending`, and the sync runs again (reading the CURRENT
// token) when the request settles. `generation` moves on every reconfigure, so a request begun
// under an earlier configuration never writes the marker.
let inFlight = false
let pending = false
let generation = 0

type Trigger = 'change' | 'start'

async function syncOnce(path: string, trigger: Trigger, gen: number): Promise<void> {
  // A host that holds its token in memory (ProductAdminAuthProvider) never gets the cookie.
  if (accessTokenSource()) return
  const token = readTokens()?.accessToken ?? null
  const expMs = token ? tokenExpiresAtMs(token) : null
  const marker = readMarker()

  if (token && expMs !== null) {
    const exp = String(expMs / 1000)
    // A refresh that kept the same `exp`, or a page load whose cookie is already this token's:
    // nothing to send.
    if (exp === marker) return
    const res = await fetch(path, {
      method: 'POST',
      headers: { Authorization: `Bearer ${token}` },
      credentials: 'same-origin',
      cache: 'no-store',
    })
    if (!res.ok) throw Object.assign(new Error(`Session cookie sync: POST answered ${res.status}`), { syncStatus: res.status })
    // Only the newest outcome writes the marker: a newer configuration, or a newer token that
    // arrived while this one was in flight (it re-runs below), owns it instead.
    if (gen === generation && !pending) writeMarker(exp)
    return
  }

  // No token, or one with no readable `exp` (the route could not set a cookie for it). On a
  // real session change always clear: that is a sign-out. At start, clear only when a previous
  // sync left a marker (an `exp`, or a DELETE still pending), so a signed-out visitor's page load
  // sends nothing.
  if (trigger === 'start' && marker === null) return
  // Marked pending BEFORE the request, and dropped only once the route answers success:
  // `keepalive` lets the DELETE outlive `logout`'s navigation to the SSO sign-out, but this page
  // may not be here to hear its answer, and a DELETE that failed (a network blip, a 5xx, the
  // navigation killing it) must be sent again. Left pending, the next page load's start sync
  // retries it. A stale cookie is not harmless: the hub's server would render the previous user's
  // workspace for whoever opens a workspace URL next.
  writeMarker(CLEAR_PENDING)
  const res = await fetch(path, { method: 'DELETE', keepalive: true, credentials: 'same-origin', cache: 'no-store' })
  if (!res.ok) throw Object.assign(new Error(`Session cookie sync: DELETE answered ${res.status}`), { syncStatus: res.status })
  // Only if nothing replaced the pending mark meanwhile (single flight makes this a guard, not a
  // race).
  if (readMarker() === CLEAR_PENDING) writeMarker(null)
}

function runSync(trigger: Trigger): void {
  const path = configuredPath
  if (path === null) return
  if (inFlight) {
    pending = true
    return
  }
  inFlight = true
  const gen = generation
  void syncOnce(path, trigger, gen)
    .catch((err: unknown) => {
      // Reported, never thrown and never retried in a loop: the next session change (or the
      // next page load, through the marker: an `exp` never recorded, or a DELETE left pending)
      // tries again.
      reportUnexpectedAuthError(err, { where: 'session-cookie-sync', trigger })
    })
    .finally(() => {
      inFlight = false
      // Re-run against whatever is current now: the newest token (or configuration) wins.
      if (pending) {
        pending = false
        runSync('change')
      }
    })
}

/**
 * Keep the host's HttpOnly session cookie in step with the access token: POST the token to
 * `path` whenever its `exp` changes, DELETE (with `keepalive`) when the session is cleared. A DELETE
 * not answered with success stays pending in the marker and is sent again at the next start. Also
 * syncs once at start, which covers a session that signed in before the cookie existed and a
 * cookie the user cleared.
 *
 * Opt-in, and a no-op off the browser. Calling it again with the same path does nothing; with a
 * new path it moves the subscription. Returns a function that stops it.
 */
export function configureSessionCookieSync(options: SessionCookieSyncOptions): () => void {
  if (typeof window === 'undefined') return () => {}
  if (configuredPath === options.path && unsubscribe) return stopSessionCookieSync
  unsubscribe?.()
  generation += 1
  configuredPath = options.path
  unsubscribe = onSessionChange(() => runSync('change'))
  // Deferred one microtask, so a host's module-scope `configureAuth` (which sets the storage key
  // the marker sits beside) has run before the first read.
  queueMicrotask(() => runSync('start'))
  return stopSessionCookieSync
}

function stopSessionCookieSync(): void {
  unsubscribe?.()
  unsubscribe = null
  configuredPath = null
  generation += 1
  pending = false
}
