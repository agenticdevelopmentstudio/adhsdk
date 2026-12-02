// The owner list read signed out (ADH Sites phase 10, design decision 4): with no token,
// `fetchOwnerSites` reads the anonymous twin `/api/public/sites/<owner>` through `publicJson`,
// every page, and sends no bearer; signed in it reads `/api/sites/<owner>` through `authedJson`,
// as before. The query key carries the signed-in state, so a sign-in refetches. The network is
// faked, as manage-client.test.ts beside it does; `publicJson` is the real one, wrapped in a spy.
import { afterEach, beforeEach, describe, expect, it, vi } from 'vitest'

const auth = vi.hoisted(() => ({
  token: vi.fn<() => string | null>(() => null),
  publicJson: vi.fn(),
}))
vi.mock('@adh-sdk/auth/client', async (importOriginal) => {
  const real = await importOriginal<typeof import('@adh-sdk/auth/client')>()
  auth.publicJson.mockImplementation(real.publicJson)
  return { ...real, readAccessToken: auth.token, publicJson: auth.publicJson }
})

import { adhSitesKeys, fetchOwnerSites } from '../index'

const json = (body: unknown, status = 200) => ({
  ok: status >= 200 && status < 300,
  status,
  json: async () => body,
  text: async () => JSON.stringify(body),
})

const site = (slug: string) => ({ id: `site_${slug}`, slug, title: slug, state: 'active' })

/** Two pages: `a`, then `b` after the cursor `n`. */
const twoPages = (url: URL) =>
  url.searchParams.get('cursor') === 'n'
    ? json({ sites: [site('b')], nextCursor: null })
    : json({ sites: [site('a')], nextCursor: 'n' })

const fetchMock = vi.fn(async (input: unknown, _init?: RequestInit) =>
  twoPages(new URL(String(input), 'http://x')),
)

function call(i: number): { path: string; authorization: string | null } {
  const [input, init] = fetchMock.mock.calls[i]! as [unknown, RequestInit | undefined]
  const url = new URL(String(input), 'http://x')
  return {
    path: `${url.pathname}${url.search}`,
    authorization: new Headers(init?.headers).get('authorization'),
  }
}

beforeEach(() => {
  fetchMock.mockClear()
  auth.publicJson.mockClear()
  auth.token.mockReset()
  auth.token.mockReturnValue(null)
  vi.stubGlobal('fetch', fetchMock)
})

afterEach(() => {
  vi.unstubAllGlobals()
  localStorage.removeItem('auth_tokens')
})

describe('fetchOwnerSites signed out', () => {
  it('reads the public twin through publicJson, every page, with no bearer', async () => {
    const sites = await fetchOwnerSites('acme', false)
    expect(sites.map((s) => s.slug)).toEqual(['a', 'b'])
    expect(auth.publicJson).toHaveBeenCalledTimes(2)
    expect(auth.publicJson.mock.calls[0]![0]).toBe('/api/public/sites/acme?limit=200')
    expect(auth.publicJson.mock.calls[1]![0]).toBe('/api/public/sites/acme?limit=200&cursor=n')
    expect(call(0)).toEqual({ path: '/api/public/sites/acme?limit=200', authorization: null })
    expect(call(1)).toEqual({ path: '/api/public/sites/acme?limit=200&cursor=n', authorization: null })
  })

  it('defaults to signed out when this browser holds no token', async () => {
    await fetchOwnerSites('acme')
    expect(auth.publicJson).toHaveBeenCalled()
    expect(call(0).path).toBe('/api/public/sites/acme?limit=200')
  })

  it('encodes the handle', async () => {
    await fetchOwnerSites('a b', false)
    expect(call(0).path).toBe('/api/public/sites/a%20b?limit=200')
  })
})

describe('fetchOwnerSites signed in', () => {
  it('reads the signed-in list through authedJson, with the bearer, as before', async () => {
    // Two halves of one session: the mocked `readAccessToken` export is what the data package's
    // signed-in check sees, but the real `authedJson` reads its bearer through auth's own
    // module-internal reference, which no export mock reaches, so the token is also stored where
    // that reads it (as organizations.test.ts does).
    auth.token.mockReturnValue('tok')
    localStorage.setItem('auth_tokens', JSON.stringify({ accessToken: 'tok', refreshToken: '' }))
    const sites = await fetchOwnerSites('acme')
    expect(sites.map((s) => s.slug)).toEqual(['a', 'b'])
    expect(auth.publicJson).not.toHaveBeenCalled()
    expect(call(0)).toEqual({ path: '/api/sites/acme?limit=200', authorization: 'Bearer tok' })
    expect(call(1).path).toBe('/api/sites/acme?limit=200&cursor=n')
  })
})

describe('adhSitesKeys.owner', () => {
  it('differs by the signed-in state, so a sign-in refetches, and stays under `all`', () => {
    const out = adhSitesKeys.owner(null, 'acme', false)
    const inn = adhSitesKeys.owner(null, 'acme', true)
    expect(out).not.toEqual(inn)
    expect(out.slice(0, adhSitesKeys.all.length)).toEqual([...adhSitesKeys.all])
    expect(inn.slice(0, adhSitesKeys.all.length)).toEqual([...adhSitesKeys.all])
  })

  it('without the signed-in state is the prefix of both twins, so the two-argument form still invalidates', () => {
    const prefix = adhSitesKeys.owner(null, 'acme')
    expect(prefix).toEqual([...adhSitesKeys.all, null, 'owner', 'acme'])
    expect(adhSitesKeys.owner(null, 'acme', false).slice(0, prefix.length)).toEqual(prefix)
    expect(adhSitesKeys.owner(null, 'acme', true).slice(0, prefix.length)).toEqual(prefix)
  })
})
