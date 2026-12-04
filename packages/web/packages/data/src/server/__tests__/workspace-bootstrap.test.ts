// @vitest-environment node
import { afterEach, beforeEach, describe, expect, it, vi } from 'vitest'
import { fetchWorkspaceBootstrapWire, isWorkspaceBootstrapWire } from '../workspace-bootstrap'
import * as serverEntry from '..'

const WIRE = {
  object: 'workspace_bootstrap',
  workspace: { slug: 'acme', name: 'Acme', type: 'organization', default_ecosystem_id: 'e1', hub_ecosystem_id: null },
  workspaces: [],
  prefs: {},
  default_ecosystem: { id: 'e1', can_manage: true },
  hub_ecosystem_id: null,
  features: [],
  unavailable_features: [],
  catalog: [],
}

const OPTS = { baseUrl: 'https://api.test', token: 'tok-123', slug: 'acme', timeoutMs: 1500 }

let fetchMock: ReturnType<typeof vi.fn>

beforeEach(() => {
  fetchMock = vi.fn(async () => new Response(JSON.stringify(WIRE), { status: 200 }))
  vi.stubGlobal('fetch', fetchMock)
})

afterEach(() => {
  vi.unstubAllGlobals()
  vi.useRealTimers()
})

describe('fetchWorkspaceBootstrapWire', () => {
  it('is exported from @adh-sdk/data/server', () => {
    expect(serverEntry.fetchWorkspaceBootstrapWire).toBe(fetchWorkspaceBootstrapWire)
  })

  it('GETs the bootstrap with the Bearer, no-store, a manual redirect and a timeout signal', async () => {
    await expect(fetchWorkspaceBootstrapWire(OPTS)).resolves.toEqual(WIRE)
    expect(fetchMock).toHaveBeenCalledTimes(1)
    const [url, init] = fetchMock.mock.calls[0] as [string, RequestInit]
    expect(url).toBe('https://api.test/v1/workspaces/acme/bootstrap')
    expect(init.method).toBe('GET')
    expect((init.headers as Record<string, string>).Authorization).toBe('Bearer tok-123')
    expect(init.cache).toBe('no-store')
    expect(init.redirect).toBe('manual')
    expect(init.signal).toBeInstanceOf(AbortSignal)
  })

  it('encodes the slug and tolerates a trailing slash on the base URL', async () => {
    await fetchWorkspaceBootstrapWire({ ...OPTS, baseUrl: 'https://api.test/', slug: 'a b/~c' })
    const [url] = fetchMock.mock.calls[0] as [string]
    expect(url).toBe(`https://api.test/v1/workspaces/${encodeURIComponent('a b/~c')}/bootstrap`)
  })

  it.each([401, 403, 404, 500, 503])('answers null on a %i', async (status) => {
    fetchMock.mockImplementationOnce(async () => new Response('{"error":{}}', { status }))
    await expect(fetchWorkspaceBootstrapWire(OPTS)).resolves.toBeNull()
  })

  it('answers null on a redirect rather than following it', async () => {
    fetchMock.mockImplementationOnce(async () => new Response(null, { status: 302, headers: { Location: 'https://elsewhere.test/' } }))
    await expect(fetchWorkspaceBootstrapWire(OPTS)).resolves.toBeNull()
    expect(fetchMock).toHaveBeenCalledTimes(1)
  })

  it('answers null on a timeout', async () => {
    fetchMock.mockImplementationOnce(
      (_url: string, init: RequestInit) =>
        new Promise<Response>((_resolve, reject) => {
          init.signal?.addEventListener('abort', () => reject(init.signal?.reason))
        }),
    )
    await expect(fetchWorkspaceBootstrapWire({ ...OPTS, timeoutMs: 5 })).resolves.toBeNull()
  })

  it('answers null on a network error', async () => {
    fetchMock.mockImplementationOnce(async () => {
      throw new TypeError('fetch failed')
    })
    await expect(fetchWorkspaceBootstrapWire(OPTS)).resolves.toBeNull()
  })

  it('answers null on a body that is not a JSON object', async () => {
    fetchMock.mockImplementationOnce(async () => new Response('not json', { status: 200 }))
    await expect(fetchWorkspaceBootstrapWire(OPTS)).resolves.toBeNull()
    fetchMock.mockImplementationOnce(async () => new Response('[]', { status: 200 }))
    await expect(fetchWorkspaceBootstrapWire(OPTS)).resolves.toBeNull()
  })

  it.each<[string, Record<string, unknown>]>([
    ['no workspace row', { workspace: undefined }],
    ['a workspace row without a slug', { workspace: { name: 'Acme', type: 'organization' } }],
    ['workspaces that is not an array', { workspaces: {} }],
    ['a workspaces entry that is not a row', { workspaces: [null] }],
    ['a catalog that is not an array', { catalog: null }],
    ['features that is neither an array nor null', { features: 'storage' }],
    ['unavailable_features holding a non-object', { unavailable_features: [1] }],
    ['a default ecosystem without a string id', { default_ecosystem: { id: 7 } }],
    ['prefs that is an array', { prefs: [] }],
  ])('answers null on a JSON object with %s', async (_name, change) => {
    fetchMock.mockImplementationOnce(async () => new Response(JSON.stringify({ ...WIRE, ...change }), { status: 200 }))
    await expect(fetchWorkspaceBootstrapWire(OPTS)).resolves.toBeNull()
  })

  it('accepts null feature lists, a null default ecosystem and an expanded ecosystem id', () => {
    expect(
      isWorkspaceBootstrapWire({
        ...WIRE,
        features: null,
        unavailable_features: null,
        default_ecosystem: null,
        hub_ecosystem_id: { id: 'h1', object: 'ecosystem' },
      }),
    ).toBe(true)
    expect(serverEntry.isWorkspaceBootstrapWire).toBe(isWorkspaceBootstrapWire)
  })

  it('sends nothing without a base URL, a token or a slug', async () => {
    await expect(fetchWorkspaceBootstrapWire({ ...OPTS, baseUrl: '' })).resolves.toBeNull()
    await expect(fetchWorkspaceBootstrapWire({ ...OPTS, token: '' })).resolves.toBeNull()
    await expect(fetchWorkspaceBootstrapWire({ ...OPTS, slug: '' })).resolves.toBeNull()
    expect(fetchMock).not.toHaveBeenCalled()
  })
})
