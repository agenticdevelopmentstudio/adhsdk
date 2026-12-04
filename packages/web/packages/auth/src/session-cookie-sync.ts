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
import { HUB_SESSION_OUTCOME_HEADER } from './server/session-cookie'
import { accessTokenSource, onSessionChange, readTokens } from './tokens'

export interface SessionCookieSyncOptions {
  /**
   * The host's same-origin route, e.g. `/api/hub-session`. Its contract:
   *
   * - `POST` with `Authorization: Bearer <access token>` and no body sets the cookie to that token
   *   and answers 2xx with `X-Hub-Session: set` ({@link HUB_SESSION_OUTCOME_HEADER}); when the
   *   token has too little life left for a cookie it clears instead and answers 2xx with
   *   `X-Hub-Session: cleared`. A 2xx without either value is treated as a failure.
   * - `DELETE` clears the cookie and answers 2xx.
   */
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
// under an earlier configuration never writes the marker; within one, a POST writes it only when
// the stored token still carries the `exp` it sent.
let inFlight = false
let pending = false
let generation = 0
// The start sync's guarantee (a signed-in session POSTs whatever the marker says) belongs to the
// FIRST sync of a configuration, whichever trigger runs it. A session change that lands before the
// deferred start microtask runs that first sync with the start rule, and the start microtask then
// has nothing left to do. Without this the start would queue behind the change's POST (single
// flight) and re-run as a change, which, before the marker is written, POSTs the same token twice.
let startDone = false
// A start that had to wait behind an in-flight request: its re-run keeps the start rule.
let pendingStart = false
let pendingChange = false
// What actually asked for the waiting re-run, for the error report: the kinds of trigger, not the
// rules they carry (a sign-in that runs the first sync is a 'change' under the start rules).
const pendingTriggers = new Set<Trigger>()

type Trigger = 'change' | 'start'

/** The error report's `trigger`: the kind that asked for the sync, or `start+change` for a re-run
 *  both kinds waited on. */
type TriggerLabel = Trigger | 'start+change'

function triggerLabel(triggers: ReadonlySet<Trigger>): TriggerLabel {
  if (triggers.has('start') && triggers.has('change')) return 'start+change'
  return triggers.has('start') ? 'start' : 'change'
}

/** Which rules a sync runs under. `start`: POST a token even when the marker names it. `change`:
 *  with no token, DELETE even when there is no marker (a real sign-out). The first sync of a
 *  configuration triggered by a session change carries both. */
interface SyncRules {
  start: boolean
  change: boolean
}

/** The stored access token's `exp` (seconds) as the marker writes it, or null without one. */
function currentExp(): string | null {
  const token = readTokens()?.accessToken ?? null
  const expMs = token ? tokenExpiresAtMs(token) : null
  return expMs === null ? null : String(expMs / 1000)
}

async function syncOnce(path: string, rules: SyncRules, gen: number): Promise<void> {
  // A host that holds its token in memory (ProductAdminAuthProvider) never gets the cookie.
  if (accessTokenSource()) return
  const token = readTokens()?.accessToken ?? null
  const expMs = token ? tokenExpiresAtMs(token) : null
  const marker = readMarker()

  if (token && expMs !== null) {
    const exp = String(expMs / 1000)
    // A refresh that kept the same `exp`: nothing to send. At START the token is sent even when
    // the marker names it: script cannot see an HttpOnly cookie, so the marker says only that the
    // route once set it, not that the browser still holds it (the user cleared cookies but kept
    // storage, or the browser dropped it). Only a POST can put it back; one per page load.
    if (!rules.start && exp === marker) return
    const res = await fetch(path, {
      method: 'POST',
      headers: { Authorization: `Bearer ${token}` },
      credentials: 'same-origin',
      cache: 'no-store',
    })
    if (!res.ok) throw Object.assign(new Error(`Session cookie sync: POST answered ${res.status}`), { syncStatus: res.status })
    const outcome = res.headers.get(HUB_SESSION_OUTCOME_HEADER)
    if (outcome === 'cleared') {
      // The route set no cookie for this token (too close to its expiry) and cleared any it had:
      // a pending clear is done, and this `exp` is NOT recorded, so it is never taken as synced.
      if (readMarker() === CLEAR_PENDING) writeMarker(null)
      return
    }
    if (outcome !== 'set') {
      throw Object.assign(
        new Error(`Session cookie sync: POST answered ${res.status} without ${HUB_SESSION_OUTCOME_HEADER}: set`),
        { syncStatus: res.status },
      )
    }
    // Only the newest outcome writes the marker: a newer configuration, or a token with another
    // `exp` that arrived while this one was in flight (it re-runs below), owns it instead. A change
    // that kept this `exp` (a refresh) still lets it be written, so the re-run finds it recorded
    // and sends nothing, rather than POSTing the same token again.
    if (gen === generation && currentExp() === exp) writeMarker(exp)
    return
  }

  // No token, or one with no readable `exp` (the route could not set a cookie for it). On a
  // real session change always clear: that is a sign-out. At start, clear only when a previous
  // sync left a marker (an `exp`, or a DELETE still pending), so a signed-out visitor's page load
  // sends nothing.
  if (!rules.change && marker === null) return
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
  const rules: SyncRules = { start: false, change: trigger === 'change' }
  if (!startDone) {
    startDone = true
    rules.start = true
  } else if (trigger === 'start') {
    return // an earlier change already ran this configuration's first sync under the start rule
  }
  if (inFlight) {
    pending = true
    pendingStart ||= rules.start
    pendingChange ||= rules.change
    pendingTriggers.add(trigger)
    return
  }
  run(path, rules, trigger)
}

function run(path: string, rules: SyncRules, trigger: TriggerLabel): void {
  inFlight = true
  const gen = generation
  void syncOnce(path, rules, gen)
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
        const next: SyncRules = { start: pendingStart, change: pendingChange }
        const nextTrigger = triggerLabel(pendingTriggers)
        clearPending()
        if (configuredPath !== null) run(configuredPath, next, nextTrigger)
      }
    })
}

/**
 * Keep the host's HttpOnly session cookie in step with the access token: POST the token to
 * `path` whenever its `exp` changes, DELETE (with `keepalive`) when the session is cleared. A DELETE
 * not answered with success stays pending in the marker and is sent again at the next start. A
 * POST counts as synced only when the route confirms it with `X-Hub-Session: set` (see
 * {@link SessionCookieSyncOptions.path}).
 *
 * Also syncs once at start, and at start a signed-in session ALWAYS POSTs, whatever the marker
 * says: that covers a session that signed in before the cookie existed and a cookie the user
 * cleared while keeping site storage, which script cannot see (the cookie is HttpOnly).
 *
 * Opt-in, and a no-op off the browser. Calling it again with the same path does nothing; with a
 * new path it moves the subscription. Returns a function that stops it.
 */
export function configureSessionCookieSync(options: SessionCookieSyncOptions): () => void {
  if (typeof window === 'undefined') return () => {}
  if (configuredPath === options.path && unsubscribe) return stopSessionCookieSync
  unsubscribe?.()
  generation += 1
  startDone = false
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
  clearPending()
}

function clearPending(): void {
  pending = false
  pendingStart = false
  pendingChange = false
  pendingTriggers.clear()
}
