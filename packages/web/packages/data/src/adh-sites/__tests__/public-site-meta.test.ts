// The server read for a public site page's metadata (ADH Sites phase 10, design decision 5):
// `fetchPublicSiteMeta` calls `${API_BACKEND_URL}/public/sites/<owner>/<slug>` with no credential
// and a 30-second revalidate, answers the site's fields on a 200, null on a 404, and throws on
// anything else or when `API_BACKEND_URL` is unset. The network is faked.
import { afterEach, beforeEach, describe, expect, expectTypeOf, it, vi } from 'vitest'
import { fetchPublicSiteMeta, type AdhPublicSiteMeta } from '../public-site-meta'

describe('AdhPublicSiteMeta', () => {
  it('is exported as the type the read answers, so a caller can name it', () => {
    expectTypeOf(fetchPublicSiteMeta).returns.resolves.toEqualTypeOf<AdhPublicSiteMeta | null>()
  })
})

const json = (body: unknown, status = 200) => ({
  ok: status >= 200 && status < 300,
  status,
  json: async () => body,
  text: async () => JSON.stringify(body),
})

/** The visitor's `VisitorSite`, as adhbackend `openapi/paths/sites.ts` describes it. */
const visitorSite = {
  id: '00000000-0000-4000-8000-000000000001',
  owner: { kind: 'customer', handle: 'acme' },
  address: { ecosystem: 'acme-docs', site: 'status', path: '/acme-docs/sites/status' },
  slug: 'status',
  title: 'Status',
  description: 'How the build is going',
  templateKey: null,
  themeKey: null,
  colorMode: 'system',
  visibility: 'public',
  state: 'active',
  revision: 3,
  updatedAt: '2026-12-01T00:00:00.000Z',
  canManage: false,
  document: { blocks: [] },
}

let answer: () => ReturnType<typeof json> = () => json({ site: visitorSite })
const fetchMock = vi.fn(async (_input: unknown, _init?: RequestInit) => answer())

beforeEach(() => {
  fetchMock.mockClear()
  answer = () => json({ site: visitorSite })
  vi.stubGlobal('fetch', fetchMock)
  vi.stubEnv('API_BACKEND_URL', ' https://backend.test/ ')
})

afterEach(() => {
  vi.unstubAllGlobals()
  vi.unstubAllEnvs()
})

describe('fetchPublicSiteMeta', () => {
  it('maps a 200 to the site’s title, description, visibility, state and address', async () => {
    await expect(fetchPublicSiteMeta('acme', 'status')).resolves.toEqual({
      title: 'Status',
      description: 'How the build is going',
      visibility: 'public',
      state: 'active',
      // Asked for by the workspace's handle; the site's own address names its ecosystem.
      address: { ecosystem: 'acme-docs', site: 'status', path: '/acme-docs/sites/status' },
      // The workspace the site belongs to, whichever handle it was asked for by.
      owner: 'acme',
    })
  })

  it('answers a null owner when the backend names no handle', async () => {
    const { owner: _owner, ...unowned } = visitorSite
    answer = () => json({ site: unowned })
    expect((await fetchPublicSiteMeta('acme', 'status'))?.owner).toBeNull()
    answer = () => json({ site: { ...visitorSite, owner: { kind: 'customer', id: 'c1' } } })
    expect((await fetchPublicSiteMeta('acme', 'status'))?.owner).toBeNull()
  })

  it('answers a null address when the backend sends none', async () => {
    const { address: _address, ...old } = visitorSite
    answer = () => json({ site: old })
    const meta = await fetchPublicSiteMeta('acme', 'status')
    expect(meta?.address).toBeNull()
  })

  it('calls the anonymous twin on the trimmed backend, with no credential and a 30 s revalidate', async () => {
    await fetchPublicSiteMeta('a b', 'my site')
    expect(fetchMock).toHaveBeenCalledTimes(1)
    const [url, init] = fetchMock.mock.calls[0]! as [string, RequestInit & { next?: unknown }]
    expect(url).toBe('https://backend.test/public/sites/a%20b/my%20site')
    expect(init.next).toEqual({ revalidate: 30 })
    expect(new Headers(init.headers).get('authorization')).toBeNull()
    expect(init.credentials).toBeUndefined()
  })

  it('keeps a null description null', async () => {
    answer = () => json({ site: { ...visitorSite, description: null } })
    const meta = await fetchPublicSiteMeta('acme', 'status')
    expect(meta?.description).toBeNull()
  })

  it('answers null on a 404', async () => {
    answer = () => json({ error: { code: 'not_found', message: 'not found' } }, 404)
    await expect(fetchPublicSiteMeta('acme', 'gone')).resolves.toBeNull()
  })

  it('throws on a 500', async () => {
    answer = () => json({ error: { code: 'internal', message: 'boom' } }, 500)
    await expect(fetchPublicSiteMeta('acme', 'status')).rejects.toThrow('500')
  })

  it('throws without API_BACKEND_URL, and asks nothing', async () => {
    vi.stubEnv('API_BACKEND_URL', '')
    await expect(fetchPublicSiteMeta('acme', 'status')).rejects.toThrow('API_BACKEND_URL')
    expect(fetchMock).not.toHaveBeenCalled()
  })
})
