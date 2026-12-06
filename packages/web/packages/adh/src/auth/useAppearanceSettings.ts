'use client'

import { createContext, createElement, useCallback, useContext, type ReactElement, type ReactNode } from 'react'
import { useAuth } from '@adh-sdk/auth'
import { authedRequest } from '@adh-sdk/auth/client'
import { useAppearancePreferences, type AppearancePrefs } from '@adh-sdk/themes'
import { APPEARANCE_WRITE_URL, appearanceToWire } from './appearanceWire'
// Package path, not relative: see wired-provider.tsx's telemetry import comment — this
// package bundles with tsup `bundle: true, splitting: false`, and `src/auth/index.ts` is
// its own tsup entry, so a relative '../telemetry/report-error' would inline a private,
// permanently-null copy of the `reporter` state instead of the one TelemetryProvider wires.
import { reportUnlessUnauthorized } from '@adh-sdk/adh/telemetry/report-error'

export interface UseAppearanceSettings {
  prefs: AppearancePrefs
  /** Apply a change: live on this document immediately, and saved to the user's account unless
   *  this subtree is local-only (see {@link AppearanceLocalOnly}). */
  set: (patch: Partial<AppearancePrefs>) => void
  /** Whether `set` saves to the hub account (signed in, outside {@link AppearanceLocalOnly}), so a
   *  control can say truthfully where the choice is kept. */
  savesToAccount: boolean
}

/**
 * Whether appearance changes under it are saved to the hub account. True everywhere unless a
 * host says otherwise with {@link AppearanceLocalOnly}. Lives in this module, which is the
 * `@adh-sdk/adh/auth` entry, and every reader reaches it by that package path, so the provider
 * a host mounts and the hook in the lazy settings chunk share one context object.
 */
const AppearanceAccountSave = createContext(true)

/**
 * Appearance changes made under this are kept on this browser only, never POSTed to the hub
 * account, whoever is signed in. For a host whose signed-in user is not a hub customer: the admin
 * console mounts the same adh AuthProvider, so `isAuthenticated` is true for its operator, and
 * without this a theme change there would write to `/api/v1/account` as if the operator owned a
 * hub account. Everywhere else (every hub site) mounts nothing and saves to the account as before.
 */
export function AppearanceLocalOnly({ children }: { children: ReactNode }): ReactElement {
  return createElement(AppearanceAccountSave.Provider, { value: false }, children)
}

/**
 * The appearance preferences as a SETTING — the editing counterpart to {@link AppearanceSync}.
 *
 * The toolkit's `useAppearancePreferences` is deliberately transport-agnostic: it owns the prefs,
 * the document, and the per-browser cache, and knows nothing about adh's backend. This hook adds
 * the one adh-specific half — persisting to the signed-in USER (POST /api/v1/account, `appearance`), which is
 * what lets the choice made here follow them to the other ~44 sites instead of dying in this
 * origin's localStorage.
 *
 * Optimistic by design: the document updates on the click, and the save rides behind it. A failed
 * save is reported (except a 401 — an expired session, not a bug: GlitchTip #246) but not rolled back — yanking the theme back mid-interaction is worse than a
 * setting that is right here and re-syncs on the next load.
 *
 * Signed out, it degrades to the local-only behaviour (there is no account to save to), and so
 * does any subtree under {@link AppearanceLocalOnly} (a host whose user has no hub account).
 */
export function useAppearanceSettings(): UseAppearanceSettings {
  const { prefs, set: setLocal } = useAppearancePreferences()
  const { isAuthenticated } = useAuth()
  const savesToAccount = useContext(AppearanceAccountSave) && isAuthenticated

  const set = useCallback(
    (patch: Partial<AppearancePrefs>) => {
      const next = { ...prefs, ...patch }
      setLocal(patch) // live, immediately
      if (!savesToAccount) return
      // The whole shape, not the patch: the write replaces the appearance include,
      // so two tabs can't interleave partial writes into a half-applied row.
      authedRequest(APPEARANCE_WRITE_URL, {
        method: 'POST',
        headers: { 'Content-Type': 'application/json' },
        body: JSON.stringify({ appearance: appearanceToWire(next) }),
      }).catch((err) => reportUnlessUnauthorized(err, { feature: 'appearance', step: 'savePrefs' }))
    },
    [prefs, setLocal, savesToAccount],
  )

  return { prefs, set, savesToAccount }
}
