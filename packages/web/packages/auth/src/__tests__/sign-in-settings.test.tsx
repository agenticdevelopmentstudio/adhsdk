// @vitest-environment jsdom
/**
 * The sign-in settings read (tenant isolation phase 7, 7.3(f)): the public
 * `GET /auth/sign-in-settings?location=|ecosystem=` the sign-in pages read to decide which
 * buttons show. Only `fetch` is stubbed.
 */
import { afterEach, describe, expect, it, vi } from 'vitest'
import { cleanup, renderHook, waitFor } from '@testing-library/react'
import {
  invitationsOpen,
  providerAllowed,
  readSignInSettings,
  signInSettingsUrl,
  signupsOpen,
  SignInSettingsShapeError,
  SignInSettingsStatus,
  useSignInSettings,
  type SignInSettings,
} from '../client'

const HUB: SignInSettings = {
  location: 'hub',
  passwordEnabled: true,
  passkeyEnabled: false,
  tokenEnabled: true,
  providers: ['github'],
  signupMode: 'invite_only',
  loginEnabled: true,
}

function stubFetch(body: unknown, status = 200) {
  const fetchMock = vi.fn(async (_url: string, _init?: RequestInit) =>
    new Response(JSON.stringify(body), { status, headers: { 'content-type': 'application/json' } }),
  )
  vi.stubGlobal('fetch', fetchMock)
  return fetchMock
}

afterEach(() => {
  localStorage.clear()
  vi.unstubAllGlobals()
  cleanup()
})

describe('readSignInSettings', () => {
  it('reads a platform location, or an ecosystem, at the base given', () => {
    expect(signInSettingsUrl('/api', { location: 'hub' })).toBe('/api/auth/sign-in-settings?location=hub')
    expect(signInSettingsUrl('https://auth.example.test/', { location: 'admin' })).toBe(
      'https://auth.example.test/auth/sign-in-settings?location=admin',
    )
    expect(signInSettingsUrl('/api', { ecosystem: 'acme co' })).toBe('/api/auth/sign-in-settings?ecosystem=acme+co')
  })

  it('answers the settings, read with no token of any kind and not cached', async () => {
    localStorage.setItem('auth_tokens', JSON.stringify({ accessToken: 'TOK', refreshToken: '' }))
    const fetchMock = stubFetch(HUB)
    expect(await readSignInSettings('https://auth.example.test', { location: 'hub' })).toEqual(HUB)
    const init = fetchMock.mock.calls[0]![1]
    const headers = new Headers(init?.headers)
    expect(headers.get('authorization')).toBeNull()
    expect(headers.get('x-adh-site-token')).toBeNull()
    expect(init?.cache).toBe('no-store')
  })

  it('rejects a refused read and a body of the wrong shape', async () => {
    stubFetch({ error: 'not_found' }, 404)
    await expect(readSignInSettings('/api', { ecosystem: 'x' })).rejects.toThrow()
    stubFetch({ ...HUB, signupMode: 'sometimes' })
    await expect(readSignInSettings('/api', { location: 'hub' })).rejects.toThrow(SignInSettingsShapeError)
    stubFetch({ ...HUB, passkeyEnabled: 'yes' })
    await expect(readSignInSettings('/api', { location: 'hub' })).rejects.toThrow(/passkeyEnabled/)
    stubFetch({ ...HUB, providers: null })
    await expect(readSignInSettings('/api', { location: 'hub' })).rejects.toThrow(/providers/)
  })

  it('names signups, invitations and providers the way signup_mode stores them', () => {
    expect([signupsOpen(HUB), invitationsOpen(HUB)]).toEqual([false, true])
    expect([signupsOpen({ ...HUB, signupMode: 'open' }), invitationsOpen({ ...HUB, signupMode: 'open' })]).toEqual([true, true])
    expect([signupsOpen({ ...HUB, signupMode: 'closed' }), invitationsOpen({ ...HUB, signupMode: 'closed' })]).toEqual([false, false])
    expect([providerAllowed(HUB, 'github'), providerAllowed(HUB, 'google')]).toEqual([true, false])
  })
})

describe('useSignInSettings', () => {
  it('is fetching, then known', async () => {
    stubFetch(HUB)
    const { result } = renderHook(() => useSignInSettings('/api', { location: 'hub' }))
    expect(result.current.status).toBe(SignInSettingsStatus.Fetching)
    await waitFor(() => expect(result.current.status).toBe(SignInSettingsStatus.Known))
    expect(result.current).toEqual({ status: 'known', settings: HUB })
  })

  it('is failed when the read is refused, never known-with-nothing', async () => {
    stubFetch({ error: 'down' }, 503)
    const { result } = renderHook(() => useSignInSettings('/api', { location: 'admin' }))
    await waitFor(() => expect(result.current.status).toBe(SignInSettingsStatus.Failed))
  })

  it('reads again for a new target and serves no answer for the old one', async () => {
    const fetchMock = stubFetch(HUB)
    const { result, rerender } = renderHook(({ id }) => useSignInSettings('/api', { ecosystem: id }), {
      initialProps: { id: 'one' },
    })
    await waitFor(() => expect(result.current.status).toBe(SignInSettingsStatus.Known))
    rerender({ id: 'two' })
    expect(result.current.status).toBe(SignInSettingsStatus.Fetching)
    await waitFor(() => expect(result.current.status).toBe(SignInSettingsStatus.Known))
    expect(String(fetchMock.mock.calls[1]![0])).toContain('ecosystem=two')
  })
})
