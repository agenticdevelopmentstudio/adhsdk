/**
 * The flag read and the site token (tenant isolation phase 7, criterion 7.2(a)). The backend's
 * flag routes are token-gated: a signed-out read carries the site's token in `X-ADH-Site-Token`,
 * a signed-in read carries the user's bearer and never the site token in its place, and a site
 * with no token configured logs an error once, reads its defaults and sends no empty header.
 * Drives the real provider with only `fetch` stubbed, as the gate tests beside it do.
 */
import { afterEach, beforeEach, describe, expect, it, vi } from 'vitest'
import '@testing-library/jest-dom/vitest'
import { cleanup, render, screen, waitFor } from '@testing-library/react'
import { readFileSync, readdirSync, statSync } from 'node:fs'
import { join, resolve } from 'node:path'
import { FeatureFlagsProvider, FlagState, readAdminFlags, siteTokenFromEnv, useFeatureFlag } from '@adh-sdk/adh/flags'

const HUB_TOKEN = 'adhst_hub_site_token_for_tests'
const ADMIN_TOKEN = 'adhst_admin_site_token_for_tests'
const AUTH_HOST = 'https://auth.example.test'
const TOKEN_HEADER = 'x-adh-site-token'

function Probe() {
  const state = useFeatureFlag('probe_flag')
  return <div data-testid="state">{state === FlagState.Yes ? 'yes' : state === FlagState.No ? 'no' : 'fetching'}</div>
}

const hubList = { object: 'list', data: [{ id: 1, key: 'probe_flag', enabled: true }], has_more: false, url: '/v1/feature_flags' }
const adminRows = [{ id: 1, key: 'probe_flag', description: 'd', enabled: true }]

function stubFetch(body: unknown, status = 200) {
  const fetchMock = vi.fn(async (_url: string, _init?: RequestInit) =>
    new Response(JSON.stringify(body), { status, headers: { 'content-type': 'application/json' } }),
  )
  vi.stubGlobal('fetch', fetchMock)
  return fetchMock
}

const headersOf = (fetchMock: ReturnType<typeof stubFetch>, call = 0) => new Headers(fetchMock.mock.calls[call]![1]?.headers)
const signIn = () => localStorage.setItem('auth_tokens', JSON.stringify({ accessToken: 'USER_TOK', refreshToken: '' }))

beforeEach(() => {
  document.cookie = 'dev_flags=;max-age=0;path=/'
})
afterEach(() => {
  localStorage.clear()
  vi.unstubAllGlobals()
  vi.unstubAllEnvs()
  vi.restoreAllMocks()
  cleanup()
})

describe('7.2(a) the site token on the flag reads', () => {
  it('7.2(a).1: FeatureFlagsProvider sends the site token as a header on a signed-out flag read', async () => {
    const fetchMock = stubFetch(hubList)
    render(
      <FeatureFlagsProvider siteToken={HUB_TOKEN}>
        <Probe />
      </FeatureFlagsProvider>,
    )
    await waitFor(() => expect(screen.getByTestId('state')).toHaveTextContent('yes'))
    expect(fetchMock).toHaveBeenCalledTimes(1)
    expect(String(fetchMock.mock.calls[0]![0])).toContain('/api/v1/feature_flags')
    expect(headersOf(fetchMock).get(TOKEN_HEADER)).toBe(HUB_TOKEN)
    expect(headersOf(fetchMock).get('authorization')).toBeNull()
    expect(fetchMock.mock.calls[0]![1]?.cache).toBe('no-store')
  })

  it('7.2(a).2: flags/adminFlags.ts sends the site token on its signed-out read', async () => {
    const fetchMock = stubFetch(adminRows)
    await readAdminFlags(AUTH_HOST, { siteToken: ADMIN_TOKEN })
    expect(String(fetchMock.mock.calls[0]![0])).toBe(`${AUTH_HOST}/system/feature-flags?scope=admin`)
    expect(headersOf(fetchMock).get(TOKEN_HEADER)).toBe(ADMIN_TOKEN)
    expect(headersOf(fetchMock).get('authorization')).toBeNull()

    // And through the provider, as the admin login reads it.
    const providerFetch = stubFetch(adminRows)
    render(
      <FeatureFlagsProvider adminApiBase={AUTH_HOST} siteToken={ADMIN_TOKEN}>
        <Probe />
      </FeatureFlagsProvider>,
    )
    await waitFor(() => expect(screen.getByTestId('state')).toHaveTextContent('yes'))
    expect(headersOf(providerFetch).get(TOKEN_HEADER)).toBe(ADMIN_TOKEN)
  })

  it("7.2(a).3: a signed-in read does not send the site token in place of the user's token", async () => {
    signIn()
    const fetchMock = stubFetch(hubList)
    render(
      <FeatureFlagsProvider siteToken={HUB_TOKEN}>
        <Probe />
      </FeatureFlagsProvider>,
    )
    await waitFor(() => expect(screen.getByTestId('state')).toHaveTextContent('yes'))
    expect(fetchMock).toHaveBeenCalledTimes(1)
    expect(headersOf(fetchMock).get('authorization')).toBe('Bearer USER_TOK')
    expect(headersOf(fetchMock).get(TOKEN_HEADER)).toBeNull()

    // The admin table the same way: the operator's bearer, no site token.
    cleanup()
    const adminFetch = stubFetch(adminRows)
    render(
      <FeatureFlagsProvider adminApiBase={AUTH_HOST} siteToken={ADMIN_TOKEN}>
        <Probe />
      </FeatureFlagsProvider>,
    )
    await waitFor(() => expect(screen.getByTestId('state')).toHaveTextContent('yes'))
    expect(headersOf(adminFetch).get('authorization')).toBe('Bearer USER_TOK')
    expect(headersOf(adminFetch).get(TOKEN_HEADER)).toBeNull()
  })

  it('7.2(a).3: a bearer the backend still refuses after the refresh (401) falls back to the signed-out read', async () => {
    signIn()
    const fetchMock = vi.fn(async (url: string, init?: RequestInit) => {
      if (!String(url).includes('feature_flags')) return new Response('{}', { status: 401 })
      if (new Headers(init?.headers).get('authorization')) return new Response('{}', { status: 401 })
      return new Response(JSON.stringify(hubList), { status: 200, headers: { 'content-type': 'application/json' } })
    })
    vi.stubGlobal('fetch', fetchMock)
    render(
      <FeatureFlagsProvider siteToken={HUB_TOKEN}>
        <Probe />
      </FeatureFlagsProvider>,
    )
    await waitFor(() => expect(screen.getByTestId('state')).toHaveTextContent('yes'))
    const flagCalls = fetchMock.mock.calls.filter(([u]) => String(u).includes('feature_flags'))
    const last = new Headers(flagCalls[flagCalls.length - 1]![1]?.headers)
    // The fallback is a separate signed-out read: the site token, and no bearer beside it.
    expect(last.get(TOKEN_HEADER)).toBe(HUB_TOKEN)
    expect(last.get('authorization')).toBeNull()
    // No request ever carried both.
    for (const [, init] of flagCalls) {
      const h = new Headers(init?.headers)
      expect(h.get(TOKEN_HEADER) !== null && h.get('authorization') !== null).toBe(false)
    }
  })

  it('7.2(a).6: a customer bearer the flag read answers 403 falls back to the signed-out read with the site token', async () => {
    signIn()
    const fetchMock = vi.fn(async (url: string, init?: RequestInit) => {
      if (!String(url).includes('feature_flags')) return new Response('{}', { status: 401 })
      if (new Headers(init?.headers).get('authorization')) return new Response('{}', { status: 403 })
      return new Response(JSON.stringify(hubList), { status: 200, headers: { 'content-type': 'application/json' } })
    })
    vi.stubGlobal('fetch', fetchMock)
    render(
      <FeatureFlagsProvider siteToken={HUB_TOKEN}>
        <Probe />
      </FeatureFlagsProvider>,
    )
    await waitFor(() => expect(screen.getByTestId('state')).toHaveTextContent('yes'))
    const flagCalls = fetchMock.mock.calls.filter(([u]) => String(u).includes('feature_flags'))
    const last = new Headers(flagCalls[flagCalls.length - 1]![1]?.headers)
    expect(last.get(TOKEN_HEADER)).toBe(HUB_TOKEN)
    expect(last.get('authorization')).toBeNull()
  })

  it('7.2(a).4: a site with no token configured fails visibly (a logged error, flags fall back to defaults) and does not send an empty or undefined header', async () => {
    const error = vi.spyOn(console, 'error').mockImplementation(() => {})
    const fetchMock = stubFetch(hubList)
    render(
      <FeatureFlagsProvider>
        <Probe />
      </FeatureFlagsProvider>,
    )
    await waitFor(() => expect(screen.getByTestId('state')).toHaveTextContent('no'))
    cleanup()
    // A blank token is no token, too.
    render(
      <FeatureFlagsProvider siteToken="   ">
        <Probe />
      </FeatureFlagsProvider>,
    )
    await waitFor(() => expect(screen.getByTestId('state')).toHaveTextContent('no'))
    // Logged, and once: not on every render or every provider.
    expect(error).toHaveBeenCalledTimes(1)
    expect(String(error.mock.calls[0]![0])).toMatch(/No site token is configured/)
    // No request is made, so no request carries an empty or undefined token header.
    expect(fetchMock).not.toHaveBeenCalled()
  })

  it('7.2(a).5: the token is read from one configuration entry per site, not hardcoded in the SDK', async () => {
    // The provider sends exactly the token the site configures, whatever it is.
    for (const token of ['adhst_site_one', 'adhst_site_two']) {
      const fetchMock = stubFetch(hubList)
      render(
        <FeatureFlagsProvider siteToken={token}>
          <Probe />
        </FeatureFlagsProvider>,
      )
      await waitFor(() => expect(screen.getByTestId('state')).toHaveTextContent('yes'))
      expect(headersOf(fetchMock).get(TOKEN_HEADER)).toBe(token)
      cleanup()
    }
    // AppShell's default is the site's one environment entry.
    vi.stubEnv('NEXT_PUBLIC_ADH_SITE_TOKEN', 'adhst_from_the_site_env')
    expect(siteTokenFromEnv()).toBe('adhst_from_the_site_env')
    vi.stubEnv('NEXT_PUBLIC_ADH_SITE_TOKEN', '')
    expect(siteTokenFromEnv()).toBeUndefined()
    // And no site token is written into the SDK's flag or layout source.
    const roots = [resolve(import.meta.dirname, '..'), resolve(import.meta.dirname, '../../layout')]
    const files: string[] = []
    const walk = (dir: string): void => {
      for (const name of readdirSync(dir)) {
        const full = join(dir, name)
        if (statSync(full).isDirectory()) {
          if (name !== '__tests__') walk(full)
        } else if (/\.(ts|tsx)$/.test(name)) files.push(full)
      }
    }
    roots.forEach(walk)
    expect(files.length).toBeGreaterThan(3)
    for (const f of files) expect(readFileSync(f, 'utf8')).not.toMatch(/adhst_[A-Za-z0-9_-]{8,}/)
  })
})

describe('the flag read otherwise', () => {
  it('a refused signed-out read settles to no flags', async () => {
    const fetchMock = stubFetch({ error: 'site_token_invalid' }, 401)
    render(
      <FeatureFlagsProvider siteToken={HUB_TOKEN}>
        <Probe />
      </FeatureFlagsProvider>,
    )
    await waitFor(() => expect(screen.getByTestId('state')).toHaveTextContent('no'))
    expect(fetchMock).toHaveBeenCalledTimes(1)
  })
})
