'use client'

import {
  AuthHttpError,
  listAllPublicV1,
  listAllV1,
  onSessionChange,
  readAccessToken,
  withSiteToken,
} from '@adh-sdk/auth/client'
export { siteTokenFromEnv } from '@adh-sdk/auth/client'
import { readAdminFlags, type FlagReadAs } from './adminFlags'
import { createContext, useCallback, useContext, useEffect, useMemo, useState, type ReactNode } from 'react'

/**
 * The feature-flag set, delivered to EVERY site.
 *
 * One home, because the flags gate SHARED chrome (the footer's bitbag assistant) as well as
 * per-site pages — a second copy per site is how the hub and learntruefacts each ended up with
 * their own BFF route and their own context around the same three lines.
 *
 * Sources (union; a key absent from all of them ⇒ the flag is OFF):
 *   1. `GET /api/v1/feature_flags` — the backend's flag table, reached same-origin through the
 *      baseline BFF proxy every site gets from `withAdhConfig` (websites/next-config-base.mjs).
 *      The read is token-gated (adhbackend `requireReadToken`), and is made one of two ways:
 *        - SIGNED IN (an access token is held): with the user's bearer, which reads every flag
 *          that user may read. The site token is not sent in its place. If the backend still
 *          refuses the bearer after the one refresh (401), the session is gone, and the read is
 *          made again signed out.
 *        - SIGNED OUT: with the site's token in `X-ADH-Site-Token` (the `siteToken` prop, the
 *          site's one configuration entry), which reads the site's public-facing flags. With no
 *          token configured, no read is made at all: an error is logged once and the set is the
 *          defaults (build-time and cookie flags only), and no empty header is ever sent.
 *      Best-effort: any error leaves the set empty, so local dev without a backend — and a
 *      backend outage in production — simply mean "no flags on". The read is made again when the
 *      session changes (sign-in, sign-out). Sites whose backend serves no such route pass
 *      `backendFlags={false}` (see the prop).
 *   2. `NEXT_PUBLIC_DEV_FEATURE_FLAGS` (comma-separated) — a build-time override. Known at BUILD
 *      time, so it seeds the FIRST render (see `buildFlags`) rather than waiting for the fetch.
 *   3. a `dev_flags` cookie (comma-separated), NON-PRODUCTION only — the live override: set it,
 *      refresh, no restart. It is what the hub's real-path e2e drives.
 *
 * The admin site passes `adminApiBase` instead, and source 1 becomes the admin site's own flag
 * table (the Operators ecosystem's), read from that base by {@link readAdminFlags}: its login is
 * signed out and reads it from the public auth host. Every other site's read is unchanged.
 *
 * `backendFlags={false}` outranks `adminApiBase`: with it, source 1 is skipped entirely, so no
 * read is made from `adminApiBase` either, and the set is the build-time and cookie overrides
 * alone, settled at once. `adminApiBase` only chooses WHICH backend table source 1 reads, and only
 * while `backendFlags` is true (its default).
 *
 * The answer belongs to the source it was read from. When the source changes (`adminApiBase`
 * moves to another base, or `backendFlags` flips), the previous answer is dropped at once: the set
 * goes back to the build-time flags and unseen keys read `Fetching` until the new source answers.
 * A read still in flight from the old source is discarded when it lands.
 */

/**
 * What is known about one flag — deliberately THREE states, not a boolean.
 *
 * "Off" and "we haven't asked yet" are different facts, and a boolean has nowhere to put the
 * second: it reports `false` — "we know this is off" — when the truth is "we don't know". The
 * caller can't tell, so the wrong guess renders and then corrects itself, which is a flash at
 * best and a lie at worst. That cost a real bug once already: /signup showed the "signups are
 * closed" alert to someone holding a valid invite, because the invitations flag read `false`
 * while its own fetch was still in flight.
 *
 * The state was only reconstructible by pairing the boolean with a set-wide `isLoading` from a
 * second hook, which is what /signup ended up doing by hand — so the knowledge existed, it just
 * wasn't in the type where every caller would see it. Here it is unignorable: there is no
 * truthiness to lean on, and `Fetching` has to be answered on purpose.
 *
 * Answering it is still the caller's call, and the two kinds differ:
 *   - a GATE (show the bitbag, show the diagram) treats Fetching as No — stay hidden until told
 *     otherwise, so nothing flashes in and back out. That convention has ONE home: {@link flagEnabled}
 *     / {@link useFlagEnabled}. Don't re-spell it per call site.
 *   - a SWITCH between two renderable things has no safe default and must pick one knowingly.
 */
export const FlagState = {
  Yes: 'yes',
  No: 'no',
  Fetching: 'fetching',
} as const
export type FlagState = (typeof FlagState)[keyof typeof FlagState]

/**
 * The GATE answer for one state: only an explicit Yes shows a gated thing — `Fetching` and `No`
 * both read as hidden, so nothing flashes in and back out.
 *
 * The one authoritative spelling of that convention. It was briefly copied into each call site as a
 * local `flagOn` helper; three copies of a rule is how the rule drifts.
 */
export function flagEnabled(state: FlagState): boolean {
  return state === FlagState.Yes
}

interface FeatureFlagsValue {
  /** What is known about one flag. The ONLY way to ask: the raw key set is deliberately not
   *  exposed, because `set.has(key)` is false-while-fetching and would reproduce exactly the
   *  off-vs-not-yet ambiguity FlagState exists to remove. */
  flagState: (key: string) => FlagState
}

const FeatureFlagsContext = createContext<FeatureFlagsValue>({
  // The default context is what a tree with no provider sees, and no provider means no fetch is
  // coming — so this is a settled No, not a Fetching that would never resolve.
  flagState: () => FlagState.No,
})

function parseList(raw: string | undefined | null): string[] {
  return (raw ?? '')
    .split(',')
    .map((s) => s.trim())
    .filter(Boolean)
}

/** The non-production `dev_flags` live override. Read from `document.cookie` (it is not httpOnly —
 *  it exists to be flipped by hand and by tests), so no per-site server route is needed for it. */
function devCookieFlags(): string[] {
  if (process.env.NODE_ENV === 'production') return []
  if (typeof document === 'undefined') return []
  const m = document.cookie.match(/(?:^|; )dev_flags=([^;]*)/)
  return m?.[1] ? parseList(decodeURIComponent(m[1])) : []
}

/**
 * The build-time override, and the ONLY source that can seed the first render.
 *
 * `NEXT_PUBLIC_*` is inlined at build, so this evaluates to the same set on the server and on the
 * client — seeding initial state with it therefore cannot cause a hydration mismatch, and a flag
 * turned on this way is `Yes` from FIRST PAINT: no flash, and no remount for a switch.
 *
 * The cookie deliberately does NOT seed: the server can't see it (`document` is undefined there), so
 * seeding from it would make the server's HTML disagree with the first client render. Reading it
 * server-side instead would mean `cookies()`, which opts every page using AppShell out of static
 * rendering — far too much to pay for one render of one flag. So a cookie-driven flag resolves one
 * render late, by design.
 */
const buildFlags: ReadonlySet<string> = new Set(parseList(process.env.NEXT_PUBLIC_DEV_FEATURE_FLAGS))

/** The client-only sources, merged in once mounted. */
function clientFlags(): string[] {
  return [...buildFlags, ...devCookieFlags()]
}

type FlagRow = { key: string; enabled?: boolean }

/** Whether the missing-token error has been logged in this page: once is visible, every render
 *  would be noise. */
let missingTokenLogged = false

function logMissingSiteToken(): void {
  if (missingTokenLogged) return
  missingTokenLogged = true
  console.error(
    '[adh flags] No site token is configured (FeatureFlagsProvider `siteToken`, or the site\'s ' +
      'NEXT_PUBLIC_ADH_SITE_TOKEN through AppShell), so the signed-out flag read is refused; ' +
      'every flag reads its default (off).',
  )
}

/** The one flag read, made as {@link FlagReadAs} says, from the hub table or the admin table. */
function readFlagRows(adminApiBase: string | undefined, as: FlagReadAs): Promise<FlagRow[]> {
  if (adminApiBase !== undefined) return readAdminFlags(adminApiBase, as)
  // `no-store`: the flag set is the live switchboard — a cached answer is a stale gate. The
  // collection is paged (10 rows by default), so it is walked to the end.
  const init: RequestInit = { cache: 'no-store' }
  return 'user' in as
    ? listAllV1<FlagRow>('/api/v1/feature_flags', init)
    : listAllPublicV1<FlagRow>('/api/v1/feature_flags', withSiteToken(init, as.siteToken))
}

/**
 * Source 1 as the visitor stands: signed in, the user's bearer (and, when the backend refuses it
 * after the refresh with 401, or answers 403 for a bearer the read does not serve, the signed-out read); signed out, the site token. No token signed out ⇒ the
 * error is logged once and the answer is no rows, without a request.
 */
async function readBackendFlags(adminApiBase: string | undefined, siteToken: string | undefined): Promise<FlagRow[]> {
  const token = siteToken?.trim() ?? ''
  const signedOut = (): Promise<FlagRow[]> => {
    if (token === '') {
      logMissingSiteToken()
      return Promise.resolve([])
    }
    return readFlagRows(adminApiBase, { siteToken: token })
  }
  if (readAccessToken() === null) return signedOut()
  try {
    return await readFlagRows(adminApiBase, { user: true })
  } catch (err) {
    // 401: the bearer is refused after the refresh. 403: a bearer the flag read does not serve
    // (a product's own customer on a product site). Either way the visitor reads as signed out.
    if (err instanceof AuthHttpError && (err.status === 401 || err.status === 403)) return signedOut()
    throw err
  }
}

export function FeatureFlagsProvider({
  children,
  backendFlags = true,
  adminApiBase,
  siteToken,
}: {
  children: ReactNode
  /**
   * The site's token for the signed-out flag read, sent in `X-ADH-Site-Token`. One per site
   * (hub, admin, each product site), issued by the backend and supplied by the site's own
   * configuration — never a value in the toolkit. Unset ⇒ a signed-out visitor's read is not
   * made: an error is logged once and the flags read their defaults. A signed-in read never
   * sends it (the user's bearer reads instead).
   */
  siteToken?: string
  /**
   * Read the ADMIN SITE's flags (the Operators ecosystem's table) from this backend origin, in
   * place of the hub's `/api/v1/feature_flags`. Only the admin console passes it; its signed-out
   * login reads them from the public auth host with the admin site's `siteToken`. Errors
   * read as "no flags on", as the hub read's do. Ignored when `backendFlags` is false. Changing it
   * re-reads from the new base, and until that read lands the set is unsettled (see above).
   */
  adminApiBase?: string
  /**
   * Fetch the backend's public flag table (default true).
   *
   * Pass `false` on a site whose backend serves no `/v1/feature_flags` route — the builds and
   * status boards proxy `/api/*` to their OWN Hono backends, which have no flag table, so the
   * request is a guaranteed 404 on every page load. It was silently swallowed, which made the miss
   * invisible: those boards can only ever be driven by the build-time/cookie overrides above, and
   * saying so here is honest where a 404 an error handler eats is not.
   */
  backendFlags?: boolean
}) {
  // Which source answers source 1: none, the hub's table, or the admin table at one base. The
  // settled answer is stamped with it, so an answer from another source is never served.
  const source = !backendFlags ? 'none' : adminApiBase !== undefined ? `admin:${adminApiBase}` : 'hub'
  // The settled answer, and the source it is for. Null until the first one lands.
  const [answer, setAnswer] = useState<{ source: string; flags: ReadonlySet<string> } | null>(null)
  const current = answer?.source === source ? answer : null
  // Until an answer for THIS source lands, the set is the build-time flags (identical on server +
  // client — see `buildFlags`), so an env-driven flag is already Yes at first paint.
  const flags = current?.flags ?? buildFlags
  // Whether the answer is SETTLED. Until it is, a key we haven't seen is `Fetching`, not `No` —
  // that distinction is the whole point of FlagState.
  const settled = current !== null

  useEffect(() => {
    let live = true
    if (!backendFlags) {
      // Nothing to wait for: the client-only sources are readable right now, so the set is settled
      // as soon as we've merged the cookie in.
      setAnswer({ source, flags: new Set(clientFlags()) })
      return
    }
    // A sign-in or sign-out changes who the read is made as, so it is made again; the answer on
    // screen stays until the new one lands (same source, so no Fetching flash).
    let generation = 0
    const readNow = (): void => {
      const mine = ++generation
      readBackendFlags(adminApiBase, siteToken)
        .then((rows) => rows.filter((f) => f.enabled === true).map((f) => f.key))
        .catch(() => [] as string[]) // backend down ⇒ no flags ⇒ everything gated stays off
        .then((backendKeys) => {
          if (!live || mine !== generation) return
          setAnswer({ source, flags: new Set([...backendKeys, ...clientFlags()]) })
        })
    }
    readNow()
    const unsubscribe = onSessionChange(readNow)
    return () => {
      live = false
      unsubscribe()
    }
  }, [source, backendFlags, adminApiBase, siteToken])

  // Memoised: this context sits above the WHOLE shell (header, main, footer) on every site, so a
  // fresh value object each render would re-render every flag consumer on the page.
  const flagState = useCallback(
    (key: string): FlagState =>
      flags.has(key) ? FlagState.Yes : settled ? FlagState.No : FlagState.Fetching,
    [flags, settled],
  )
  const value = useMemo(() => ({ flagState }), [flagState])

  return <FeatureFlagsContext.Provider value={value}>{children}</FeatureFlagsContext.Provider>
}

/** The whole set's reader — for a caller that must ask about SEVERAL keys, or about keys it only
 *  knows at runtime (the auth pages walk a provider list). One key ⇒ {@link useFeatureFlag}. */
export function useFeatureFlags(): FeatureFlagsValue {
  return useContext(FeatureFlagsContext)
}

/** One flag, the common case — see {@link FlagState}: `Yes`, `No`, or `Fetching` while the set is
 *  still in flight. A gate wants {@link useFlagEnabled} instead; reach for this raw state only when
 *  `Fetching` needs an answer of its own. */
export function useFeatureFlag(key: string): FlagState {
  return useContext(FeatureFlagsContext).flagState(key)
}

/** One flag as a GATE — true only on an explicit Yes. The common case by far: show/hide something.
 *  See {@link flagEnabled}. */
export function useFlagEnabled(key: string): boolean {
  return flagEnabled(useFeatureFlag(key))
}
