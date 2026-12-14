// The manager's client: each call's method, path and body, the list following its cursor, and the
// feature guard read off an error. The network is faked, as feed.test.ts beside it does; the
// client and `authedJson` are the real ones.
import { afterEach, beforeEach, describe, expect, it, vi } from 'vitest'

const token = vi.hoisted(() => ({ read: vi.fn(() => 'tok') }))
vi.mock('@adh-sdk/auth/client', async (importOriginal) => ({
  ...(await importOriginal<typeof import('@adh-sdk/auth/client')>()),
  readAccessToken: token.read,
}))

import {
  clearManagedSiteData,
  deleteManagedSite,
  extendManagedSite,
  fetchManagedSite,
  fetchManagedSites,
  fetchOwnerSites,
  fetchSiteEcosystemAddress,
  fetchSitesSettings,
  isSitesFeatureOff,
  putManagedSiteData,
  saveSiteEcosystemAddress,
  saveSitesSettings,
  setManagedSiteState,
  updateManagedSite,
} from '../index'

const json = (body: unknown, status = 200) => ({
  ok: status >= 200 && status < 300,
  status,
  json: async () => body,
  text: async () => JSON.stringify(body),
})

const site = (slug: string) => ({ id: `site_${slug}`, slug, title: slug, state: 'active' })

let answer: (url: URL, init: RequestInit) => ReturnType<typeof json> = () => json({})

const fetchMock = vi.fn(async (input: unknown, init?: RequestInit) =>
  answer(new URL(String(input), 'http://x'), init ?? {}),
)

/** The one request made: its method, path with query, and parsed body. */
function only(): { method: string; path: string; body: unknown } {
  expect(fetchMock).toHaveBeenCalledTimes(1)
  return call(0)
}

function call(i: number): { method: string; path: string; body: unknown } {
  const [input, init] = fetchMock.mock.calls[i]! as [unknown, RequestInit | undefined]
  const url = new URL(String(input), 'http://x')
  const raw = init?.body
  return {
    method: init?.method ?? 'GET',
    path: `${url.pathname}${url.search}`,
    body: typeof raw === 'string' ? JSON.parse(raw) : undefined,
  }
}

beforeEach(() => {
  fetchMock.mockClear()
  answer = () => json({})
  vi.stubGlobal('fetch', fetchMock)
})

afterEach(() => {
  vi.unstubAllGlobals()
})

describe('fetchManagedSites', () => {
  it('follows nextCursor across two pages and returns every site', async () => {
    answer = (url) =>
      url.searchParams.get('cursor') === 'c2'
        ? json({ sites: [site('b')], nextCursor: null })
        : json({ sites: [site('a')], nextCursor: 'c2' })
    const sites = await fetchManagedSites('eco_1')
    expect(sites.map((s) => s.slug)).toEqual(['a', 'b'])
    expect(fetchMock).toHaveBeenCalledTimes(2)
    expect(call(0)).toEqual({ method: 'GET', path: '/api/ecosystem/sites/eco_1?limit=200', body: undefined })
    expect(call(1)).toEqual({
      method: 'GET',
      path: '/api/ecosystem/sites/eco_1?limit=200&cursor=c2',
      body: undefined,
    })
  })

  it('sends the state when one is asked for, and encodes the ecosystem', async () => {
    answer = () => json({ sites: [], nextCursor: null })
    await fetchManagedSites('eco/1', { state: 'archived' })
    expect(only().path).toBe('/api/ecosystem/sites/eco%2F1?state=archived&limit=200')
  })
})

describe('the single site calls', () => {
  beforeEach(() => {
    answer = () => json({ site: site('status') })
  })

  it('fetchManagedSite reads the site', async () => {
    const got = await fetchManagedSite('eco_1', 'status')
    expect(got.slug).toBe('status')
    expect(only()).toEqual({ method: 'GET', path: '/api/ecosystem/sites/eco_1/status', body: undefined })
  })

  it('updateManagedSite patches the site with the patch', async () => {
    await updateManagedSite('eco_1', 'status', { title: 'New', lifespan: { restartOnPush: true } })
    expect(only()).toEqual({
      method: 'PATCH',
      path: '/api/ecosystem/sites/eco_1/status',
      body: { title: 'New', lifespan: { restartOnPush: true } },
    })
  })

  it('setManagedSiteState posts the state', async () => {
    await setManagedSiteState('eco_1', 'status', 'archived')
    expect(only()).toEqual({
      method: 'POST',
      path: '/api/ecosystem/sites/eco_1/status/state',
      body: { state: 'archived' },
    })
  })

  it('extendManagedSite posts to extend with no body', async () => {
    await extendManagedSite('eco_1', 'status')
    expect(only()).toEqual({
      method: 'POST',
      path: '/api/ecosystem/sites/eco_1/status/extend',
      body: undefined,
    })
  })

  it('deleteManagedSite deletes the site', async () => {
    answer = () => json({ ok: true })
    await deleteManagedSite('eco_1', 'my site')
    expect(only()).toEqual({
      method: 'DELETE',
      path: '/api/ecosystem/sites/eco_1/my%20site',
      body: undefined,
    })
  })

  it('deleteManagedSite and clearManagedSiteData resolve on a 204', async () => {
    answer = () => ({ ok: true, status: 204, json: async () => ({}), text: async () => '' })
    await expect(deleteManagedSite('eco_1', 'status')).resolves.toBeUndefined()
    await expect(clearManagedSiteData('eco_1', 'status', 'k')).resolves.toBeUndefined()
  })

  it('clearManagedSiteData deletes the encoded data key', async () => {
    answer = () => json({ ok: true })
    await clearManagedSiteData('eco_1', 'status', 'a/b')
    expect(only()).toEqual({
      method: 'DELETE',
      path: '/api/ecosystem/sites/eco_1/status/data/a%2Fb',
      body: undefined,
    })
  })

  it('putManagedSiteData puts the whole value at the encoded data key', async () => {
    answer = () => json({ document: { key: 'a/b', format: 'json', revision: 2 } })
    await putManagedSiteData('eco_1', 'status', 'a/b', { done: 3, total: 9 })
    expect(only()).toEqual({
      method: 'PUT',
      path: '/api/ecosystem/sites/eco_1/status/data/a%2Fb',
      body: { value: { done: 3, total: 9 } },
    })
  })

  it('putManagedSiteData sends the markdown format with a Markdown value', async () => {
    answer = () => json({ document: { key: 'notes', format: 'markdown', revision: 1 } }, 201)
    await putManagedSiteData('eco_1', 'status', 'notes', '# Notes', 'markdown')
    expect(only()).toEqual({
      method: 'PUT',
      path: '/api/ecosystem/sites/eco_1/status/data/notes',
      body: { value: '# Notes', format: 'markdown' },
    })
  })
})

describe('the settings', () => {
  it('fetchSitesSettings reads them', async () => {
    answer = () => json({ settings: { archivedDeleteAfterDays: 7 } })
    expect(await fetchSitesSettings('eco_1')).toEqual({ archivedDeleteAfterDays: 7 })
    expect(only()).toEqual({ method: 'GET', path: '/api/ecosystem/sites/eco_1/settings', body: undefined })
  })

  it('saveSitesSettings puts them', async () => {
    answer = () => json({ settings: { archivedDeleteAfterDays: 30 } })
    expect(await saveSitesSettings('eco_1', { archivedDeleteAfterDays: 30 })).toEqual({
      archivedDeleteAfterDays: 30,
    })
    expect(only()).toEqual({
      method: 'PUT',
      path: '/api/ecosystem/sites/eco_1/settings',
      body: { archivedDeleteAfterDays: 30 },
    })
  })
})

describe('the address', () => {
  const address = { handle: 'acme-docs', fromWorkspace: false, path: '/acme-docs/sites' }

  it('fetchSiteEcosystemAddress reads it', async () => {
    answer = () => json({ address })
    expect(await fetchSiteEcosystemAddress('eco_1')).toEqual(address)
    expect(only()).toEqual({ method: 'GET', path: '/api/ecosystem/sites/eco_1/address', body: undefined })
  })

  it('saveSiteEcosystemAddress puts the handle', async () => {
    answer = () => json({ address })
    expect(await saveSiteEcosystemAddress('eco_1', 'acme-docs')).toEqual(address)
    expect(only()).toEqual({
      method: 'PUT',
      path: '/api/ecosystem/sites/eco_1/address',
      body: { handle: 'acme-docs' },
    })
  })
})

describe('fetchOwnerSites', () => {
  it('reads the visitor list by handle, following its cursor', async () => {
    answer = (url) =>
      url.searchParams.get('cursor') === 'n'
        ? json({ sites: [site('b')], nextCursor: null })
        : json({ sites: [site('a')], nextCursor: 'n' })
    const sites = await fetchOwnerSites('acme')
    expect(sites.map((s) => s.slug)).toEqual(['a', 'b'])
    expect(call(0).path).toBe('/api/sites/acme?limit=200')
    expect(call(1).path).toBe('/api/sites/acme?limit=200&cursor=n')
  })
})

describe('isSitesFeatureOff', () => {
  const refuse = async (status: number, code: string): Promise<unknown> => {
    answer = () => json({ error: { code, message: code } }, status)
    return fetchManagedSite('eco_1', 'status').then(
      () => undefined,
      (err: unknown) => err,
    )
  }

  it('is true for 404 feature_not_enabled', async () => {
    expect(isSitesFeatureOff(await refuse(404, 'feature_not_enabled'))).toBe(true)
  })

  it('is true for 403 feature_removed', async () => {
    expect(isSitesFeatureOff(await refuse(403, 'feature_removed'))).toBe(true)
  })

  it('is false for any other refusal', async () => {
    expect(isSitesFeatureOff(await refuse(404, 'site_not_found'))).toBe(false)
    expect(isSitesFeatureOff(await refuse(403, 'feature_not_enabled'))).toBe(false)
    expect(isSitesFeatureOff(new Error('boom'))).toBe(false)
    expect(isSitesFeatureOff(null)).toBe(false)
  })
})
