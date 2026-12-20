'use client'

// The SIGN-IN SETTINGS a sign-in page reads: which methods its location allows, and whether
// signups and invitations are open. One stored setting per location (the hub site, the admin
// site, each customer ecosystem), the same one the backend enforces at every sign-in route, so a
// page shows exactly the buttons that will work. It replaces the sign-in feature flags (one per
// method, and the signups and invitations flags) the pages used to read.
//
//   GET <apiBase>/auth/sign-in-settings?location=hub|admin
//   GET <apiBase>/auth/sign-in-settings?ecosystem=<id or rdid>
//
// Public: a sign-in page shows its buttons to anyone, so the read carries no token of any kind.

import { useEffect, useState } from 'react'
import { publicJson, withV1Query } from './v1'

/** The two platform locations; a customer ecosystem is named by its id instead. */
export type SignInLocation = 'hub' | 'admin'

/** Whose settings to read: a platform location, or one customer ecosystem (id or rdid). */
export type SignInSettingsTarget = { location: SignInLocation } | { ecosystem: string }

/** What `GET /auth/sign-in-settings` answers. `providers` is the effective list: the OAuth
 *  providers configured on the platform that this location allows. */
export interface SignInSettings {
  location: string
  /** Email sign-in: password and magic link. */
  passwordEnabled: boolean
  passkeyEnabled: boolean
  tokenEnabled: boolean
  providers: string[]
  /** open = signups and invitations; invite_only = invitations only; closed = neither. */
  signupMode: 'open' | 'invite_only' | 'closed'
  /** Off ⇒ nobody but an administrator may sign in at this location. */
  loginEnabled: boolean
}

/** The read's address under `apiBase` (`/api` for a site's same-origin proxy, or a backend
 *  origin), a trailing slash on the base dropped. */
export function signInSettingsUrl(apiBase: string, target: SignInSettingsTarget): string {
  const base = `${apiBase.replace(/\/+$/, '')}/auth/sign-in-settings`
  return 'location' in target
    ? withV1Query(base, { location: target.location })
    : withV1Query(base, { ecosystem: target.ecosystem })
}

/** A body from the sign-in settings read that is not the shape the backend answers. */
export class SignInSettingsShapeError extends Error {
  constructor(url: string, detail: string) {
    super(`Sign-in settings from ${url}: ${detail}`)
    this.name = 'SignInSettingsShapeError'
  }
}

const SIGNUP_MODES: readonly string[] = ['open', 'invite_only', 'closed']

function parseSignInSettings(body: unknown, url: string): SignInSettings {
  if (typeof body !== 'object' || body === null || Array.isArray(body)) {
    throw new SignInSettingsShapeError(url, 'expected an object')
  }
  const b = body as Record<string, unknown>
  const bool = (k: string): boolean => {
    if (typeof b[k] !== 'boolean') throw new SignInSettingsShapeError(url, `no boolean \`${k}\``)
    return b[k] as boolean
  }
  if (typeof b.location !== 'string') throw new SignInSettingsShapeError(url, 'no string `location`')
  if (!Array.isArray(b.providers) || !b.providers.every((p) => typeof p === 'string')) {
    throw new SignInSettingsShapeError(url, '`providers` is not a list of slugs')
  }
  if (typeof b.signupMode !== 'string' || !SIGNUP_MODES.includes(b.signupMode)) {
    throw new SignInSettingsShapeError(url, `unknown \`signupMode\` ${JSON.stringify(b.signupMode)}`)
  }
  return {
    location: b.location,
    passwordEnabled: bool('passwordEnabled'),
    passkeyEnabled: bool('passkeyEnabled'),
    tokenEnabled: bool('tokenEnabled'),
    providers: b.providers as string[],
    signupMode: b.signupMode as SignInSettings['signupMode'],
    loginEnabled: bool('loginEnabled'),
  }
}

/**
 * One location's sign-in settings. Throws on a failed read (`AuthHttpError`) or a body of the
 * wrong shape (`SignInSettingsShapeError`): the caller decides what a failure shows. `no-store`,
 * since a change takes effect on the next request at the backend and must here too.
 */
export async function readSignInSettings(apiBase: string, target: SignInSettingsTarget): Promise<SignInSettings> {
  const url = signInSettingsUrl(apiBase, target)
  return parseSignInSettings(await publicJson<unknown>(url, { cache: 'no-store' }), url)
}

/** Signups are open: anyone may create an account (`signup_mode = open`). */
export function signupsOpen(s: SignInSettings): boolean {
  return s.signupMode === 'open'
}

/** Invitations are accepted (`signup_mode` is not `closed`). */
export function invitationsOpen(s: SignInSettings): boolean {
  return s.signupMode !== 'closed'
}

/** This location allows the OAuth provider `slug`. */
export function providerAllowed(s: SignInSettings, slug: string): boolean {
  return s.providers.includes(slug)
}

/**
 * What is known about a location's sign-in settings — three states, as `FlagState` is for a flag:
 * still `fetching`, `known` with the settings, or `failed`. "Not known yet" is not "off": a page
 * that rendered `fetching` as "no methods" would flash a closed sign-in at everyone.
 */
export const SignInSettingsStatus = {
  Fetching: 'fetching',
  Known: 'known',
  Failed: 'failed',
} as const
export type SignInSettingsStatus = (typeof SignInSettingsStatus)[keyof typeof SignInSettingsStatus]

export type SignInSettingsState =
  | { status: typeof SignInSettingsStatus.Fetching }
  | { status: typeof SignInSettingsStatus.Known; settings: SignInSettings }
  | { status: typeof SignInSettingsStatus.Failed; error: Error }

/**
 * {@link readSignInSettings} as a hook. Read on mount and again when the target changes; an
 * answer for an earlier target is never served (the state goes back to `fetching`).
 */
export function useSignInSettings(apiBase: string, target: SignInSettingsTarget): SignInSettingsState {
  const url = signInSettingsUrl(apiBase, target)
  const [answer, setAnswer] = useState<{ url: string; state: SignInSettingsState } | null>(null)

  useEffect(() => {
    let live = true
    publicJson<unknown>(url, { cache: 'no-store' })
      .then((body): SignInSettingsState => ({ status: SignInSettingsStatus.Known, settings: parseSignInSettings(body, url) }))
      .catch((err: unknown): SignInSettingsState => ({
        status: SignInSettingsStatus.Failed,
        error: err instanceof Error ? err : new Error(String(err)),
      }))
      .then((state) => {
        if (live) setAnswer({ url, state })
      })
    return () => {
      live = false
    }
  }, [url])

  return answer?.url === url ? answer.state : { status: SignInSettingsStatus.Fetching }
}
