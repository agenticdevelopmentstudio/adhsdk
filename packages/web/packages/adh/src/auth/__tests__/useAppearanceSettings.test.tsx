/**
 * The editing half of the appearance store: a change is live on THIS document immediately
 * and saved to the signed-in user's account, which is what carries it to the other ~44
 * sites instead of leaving it in this origin's localStorage.
 *
 * Asserted through the DOCUMENT (the `dark` class + data-color-mode a person actually
 * sees) and through the one request, with everything between them real. These assertions
 * used to ride on the colour-mode button's test; the button is a generic control in
 * @adh-sdk/ui now (`mode` in, `onChange` out) and knows nothing about accounts, so
 * they belong to the hook that does.
 *
 * A host whose signed-in user is not a hub customer (the admin console) mounts
 * AppearanceLocalOnly, and under it nothing is saved to the account: asserted below too.
 *
 * Sibling of AppearanceSync.test.tsx, which covers the other half of the same store
 * (whose theme wins on sign-in/sign-out).
 */
import { describe, it, expect, vi, beforeEach, afterEach } from 'vitest'
import { render, act } from '@testing-library/react'
import type { ColorModePref } from '@adh-sdk/themes'

// --- fakes ------------------------------------------------------------------------------------

let auth: { isAuthenticated: boolean }
vi.mock('@adh-sdk/auth', () => ({ useAuth: () => auth }))

const authedRequest = vi.fn()
vi.mock('@adh-sdk/auth/client', () => ({
  authedRequest: (...a: unknown[]) => authedRequest(...a),
}))

/**
 * Wire a spy as THE telemetry reporter (what TelemetryProvider wires to GlitchTip), through the
 * specifier useAppearanceSettings.ts actually writes — the package path, not a relative one (see
 * its import comment) — in the same reset module graph the hook loads.
 */
async function reporterSpy() {
  const spy = vi.fn()
  const { setErrorReporter } = await import('@adh-sdk/adh/telemetry/report-error')
  setErrorReporter(spy)
  return spy
}

/** The shape authedRequest throws on a non-ok response: an Error carrying the HTTP status. */
function httpError(status: number, message: string) {
  return Object.assign(new Error(message), { name: 'AuthHttpError', status })
}

/** Let a rejected save's .catch run. */
const settle = () => new Promise((r) => setTimeout(r, 0))

/** The OS setting, which is what `auto` resolves against. */
function systemPrefersDark(dark: boolean) {
  vi.stubGlobal(
    'matchMedia',
    vi.fn((q: string) => ({
      matches: q.includes('prefers-color-scheme: dark') ? dark : false,
      media: q,
      addEventListener: vi.fn(),
      removeEventListener: vi.fn(),
    })),
  )
}

const html = () => document.documentElement
const mode = () => html().dataset.colorMode
const isDark = () => html().classList.contains('dark')

/**
 * A minimal host for the hook, standing in for whatever control a site draws. Imported
 * AFTER the mocks are registered — the themes store attaches its matchMedia listener at
 * module load.
 */
async function renderHost({ localOnly = false }: { localOnly?: boolean } = {}) {
  const { AppearanceLocalOnly, useAppearanceSettings } = await import('../useAppearanceSettings')
  let set: (patch: { colorMode: ColorModePref }) => void = () => {}
  let savesToAccount: boolean | undefined
  function Host() {
    const settings = useAppearanceSettings()
    set = settings.set
    savesToAccount = settings.savesToAccount
    return null
  }
  render(localOnly ? <AppearanceLocalOnly><Host /></AppearanceLocalOnly> : <Host />)
  return {
    setMode: (colorMode: ColorModePref) => act(() => set({ colorMode })),
    savesToAccount: () => savesToAccount,
  }
}

describe('useAppearanceSettings', () => {
  beforeEach(() => {
    vi.resetModules()
    authedRequest.mockReset()
    authedRequest.mockResolvedValue(undefined)
    localStorage.clear()
    html().className = ''
    delete html().dataset.colorMode
    systemPrefersDark(false)
    auth = { isAuthenticated: false }
  })
  afterEach(() => vi.unstubAllGlobals())

  it('puts the choice into effect on this document immediately', async () => {
    const { setMode } = await renderHost()
    expect(mode()).toBeUndefined() // nothing applied until something is chosen

    setMode('dark')
    expect(mode()).toBe('dark')
    expect(isDark()).toBe(true)

    setMode('light')
    expect(mode()).toBe('light')
    expect(isDark()).toBe(false)
  })

  it('`auto` follows the OS, not the last explicit choice', async () => {
    systemPrefersDark(true)
    const { setMode } = await renderHost()
    setMode('light') // explicitly against the OS
    expect(isDark()).toBe(false)
    setMode('auto')
    expect(isDark()).toBe(true)
  })

  it('signed OUT: changes the document but saves nothing', async () => {
    const { setMode, savesToAccount } = await renderHost()
    setMode('dark')
    expect(isDark()).toBe(true)
    expect(authedRequest).not.toHaveBeenCalled() // no account to save to
    expect(savesToAccount()).toBe(false)
  })

  // The admin console: its operator is signed in through the same adh AuthProvider, but is not a
  // hub customer, so its settings pane wraps Appearance in AppearanceLocalOnly. The choice is
  // live on the document and kept on this browser; nothing is written to the hub account.
  it('signed IN under AppearanceLocalOnly: changes the document but saves nothing to the account', async () => {
    auth = { isAuthenticated: true }
    const { setMode, savesToAccount } = await renderHost({ localOnly: true })
    setMode('dark')
    expect(mode()).toBe('dark')
    expect(isDark()).toBe(true)
    expect(authedRequest).not.toHaveBeenCalled()
    expect(savesToAccount()).toBe(false)
  })

  it('signed IN: saves the choice to the account so it follows the user', async () => {
    auth = { isAuthenticated: true }
    const { setMode, savesToAccount } = await renderHost()
    expect(savesToAccount()).toBe(true)
    setMode('dark')
    expect(authedRequest).toHaveBeenCalledTimes(1)
    const [path, init] = authedRequest.mock.calls[0] as [string, RequestInit]
    expect(path).toBe('/api/v1/account')
    expect(init.method).toBe('POST')
    // The whole shape, not just the patch, snake_case under the `appearance` include.
    expect(JSON.parse(String(init.body))).toMatchObject({ appearance: { color_mode: 'dark' } })
  })

  it('signed IN, session expired (401 after the refresh): the failed save is NOT reported — GlitchTip #246', async () => {
    const reported = await reporterSpy()
    auth = { isAuthenticated: true }
    authedRequest.mockRejectedValue(httpError(401, 'invalid or expired token'))
    const { setMode } = await renderHost()
    setMode('dark')
    await settle()
    expect(authedRequest).toHaveBeenCalledTimes(1)
    expect(reported).not.toHaveBeenCalled()
  })

  it('signed IN, any other failure: the failed save IS reported', async () => {
    const reported = await reporterSpy()
    auth = { isAuthenticated: true }
    const err = httpError(503, 'unavailable')
    authedRequest.mockRejectedValue(err)
    const { setMode } = await renderHost()
    setMode('dark')
    await settle()
    expect(reported).toHaveBeenCalledWith(err, { feature: 'appearance', step: 'savePrefs' })
  })
})
