// @vitest-environment jsdom
/** The shared themes read and the site token (7.2(a), the SDK's other signed-out reads). */
import { afterEach, describe, expect, it, vi } from 'vitest'
import { listThemes } from '../themes-client'

const page = { object: 'list', data: [{ key: 'k', label: 'K', based_on: null, data: {}, created: 1, updated: 1 }], has_more: false, url: '/v1/themes' }

function stubFetch() {
  const fetchMock = vi.fn(async (_url: string, _init?: RequestInit) =>
    new Response(JSON.stringify(page), { status: 200, headers: { 'content-type': 'application/json' } }),
  )
  vi.stubGlobal('fetch', fetchMock)
  return fetchMock
}

afterEach(() => {
  localStorage.clear()
  vi.unstubAllGlobals()
  vi.unstubAllEnvs()
})

describe('7.2(a).6: the themes read', () => {
  it("7.2(a).6: the SDK's signed-out read of the shared defaults (themes) sends the site token", async () => {
    vi.stubEnv('NEXT_PUBLIC_ADH_SITE_TOKEN', 'adhst_theme_site')
    const fetchMock = stubFetch()
    expect((await listThemes()).map((t) => t.key)).toEqual(['k'])
    const h = new Headers(fetchMock.mock.calls[0]![1]?.headers)
    expect(h.get('x-adh-site-token')).toBe('adhst_theme_site')
    expect(h.get('authorization')).toBeNull()
  })

  it('7.2(a).6: signed in, the themes read carries the bearer and no site token', async () => {
    vi.stubEnv('NEXT_PUBLIC_ADH_SITE_TOKEN', 'adhst_theme_site')
    localStorage.setItem('auth_tokens', JSON.stringify({ accessToken: 'USER_TOK', refreshToken: '' }))
    const fetchMock = stubFetch()
    await listThemes()
    const h = new Headers(fetchMock.mock.calls[0]![1]?.headers)
    expect(h.get('authorization')).toBe('Bearer USER_TOK')
    expect(h.get('x-adh-site-token')).toBeNull()
  })
})
