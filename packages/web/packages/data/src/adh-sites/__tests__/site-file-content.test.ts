// A site file's bytes since adh-sites-storage phase 7 (cases 7.2.4, 7.2.5, data side): which sites
// every reader reads from the anonymous public route (`sitePublicFileBasePath`), and the bearer
// read of any other site's file from the reader's own content route (`fetchSiteFileContent`), whose
// blob never keeps a type the backend sends as an attachment. `fetch` is stubbed.
import { afterEach, beforeEach, describe, expect, it, vi } from 'vitest'
import { AuthHttpError, configureApiBase } from '@adh-sdk/auth/client'
import { configureAuth } from '@adh-sdk/auth'

import { fetchSiteFileContent, isInlineSiteFileType, sitePublicFileBasePath, siteFilesArePublic } from '../index'
import type { AdhSiteFileReadSite, AdhSiteTarget } from '../index'

const VISITOR: AdhSiteTarget = { kind: 'visitor', owner: 'mike', slug: 'run' }
const MANAGER: AdhSiteTarget = { kind: 'manager', ecosystemId: 'eco_1', slug: 'run' }
const ADDRESS = { ecosystem: 'acme', site: 'run-site', path: '/acme/sites/run-site' }

function site(over: Partial<AdhSiteFileReadSite> = {}): AdhSiteFileReadSite {
  return { visibility: 'public', state: 'active', address: ADDRESS, ...over }
}

describe('sitePublicFileBasePath', () => {
  it("names the public route from the site's address for every target", () => {
    expect(sitePublicFileBasePath(VISITOR, site())).toBe('/api/public/sites/acme/run-site')
    expect(sitePublicFileBasePath(MANAGER, site())).toBe('/api/public/sites/acme/run-site')
  })

  it("falls back to the visitor target's owner and slug, and to none for a manager, with no address", () => {
    expect(sitePublicFileBasePath({ kind: 'visitor', owner: 'a b', slug: 's/t' }, site({ address: null }))).toBe(
      '/api/public/sites/a%20b/s%2Ft',
    )
    expect(sitePublicFileBasePath(MANAGER, site({ address: null }))).toBeNull()
  })

  it.each([
    ['hub', 'active'],
    ['ecosystem', 'active'],
    ['public', 'inactive'],
    ['public', 'archived'],
  ] as const)('is null for a %s site that is %s', (visibility, state) => {
    expect(siteFilesArePublic({ visibility, state })).toBe(false)
    expect(sitePublicFileBasePath(VISITOR, site({ visibility, state }))).toBeNull()
  })
})

describe('fetchSiteFileContent', () => {
  const fetchMock = vi.fn<(url: string, init?: RequestInit) => Promise<Response>>()

  function answer(body: string, headers: Record<string, string>, status = 200): Response {
    return new Response(body, { status, headers })
  }

  beforeEach(() => {
    localStorage.clear()
    configureAuth({ storageKey: 'content_test_tokens' })
    localStorage.setItem('content_test_tokens', JSON.stringify({ accessToken: 'tok', refreshToken: '' }))
    configureApiBase('https://api.example')
    fetchMock.mockReset()
    vi.stubGlobal('fetch', fetchMock)
  })

  afterEach(() => {
    configureApiBase(null)
    vi.unstubAllGlobals()
  })

  it.each<[string, AdhSiteTarget, string]>([
    ['the owner route for a manager', MANAGER, 'https://api.example/ecosystem/sites/eco_1/run/files/file%2F1/content'],
    ['the twin route for a signed-in visitor', VISITOR, 'https://api.example/sites/mike/run/files/file%2F1/content'],
  ])('reads %s with the bearer', async (_, target, url) => {
    fetchMock.mockResolvedValue(answer('png!', { 'content-type': 'image/png' }))

    const blob = await fetchSiteFileContent(target, 'file/1', true)

    expect(fetchMock).toHaveBeenCalledTimes(1)
    const [sent, init] = fetchMock.mock.calls[0]!
    expect(sent).toBe(url)
    expect(new Headers(init?.headers).get('authorization')).toBe('Bearer tok')
    expect(blob.type).toBe('image/png')
    expect(await blob.text()).toBe('png!')
  })

  it('reads the public route without a bearer for an anonymous visitor', async () => {
    fetchMock.mockResolvedValue(answer('hi', { 'content-type': 'text/plain' }))

    await fetchSiteFileContent(VISITOR, 'file_1', false)

    const [sent, init] = fetchMock.mock.calls[0]!
    expect(sent).toBe('https://api.example/public/sites/mike/run/files/file_1/content')
    expect(new Headers(init?.headers).get('authorization')).toBeNull()
  })

  it('makes a file sent as an attachment application/octet-stream, so its blob never renders', async () => {
    fetchMock.mockResolvedValue(
      answer('<svg onload="x()"/>', {
        'content-type': 'image/svg+xml',
        'content-disposition': 'attachment; filename="x.svg"',
      }),
    )
    const blob = await fetchSiteFileContent(MANAGER, 'file_svg', true)
    expect(blob.type).toBe('application/octet-stream')
  })

  // A cross-origin response does not expose Content-Disposition (it is not CORS-safelisted), so
  // the type alone decides: these answers carry no Content-Disposition at all.
  it.each([
    ['text/html', '<script>x()</script>'],
    ['image/svg+xml', '<svg onload="x()"/>'],
    ['application/xhtml+xml', '<html/>'],
    ['text/plain, text/html', '<script>x()</script>'],
    ['application/pdf', '%PDF'],
  ])('makes a %s file application/octet-stream without reading Content-Disposition', async (contentType, body) => {
    fetchMock.mockResolvedValue(answer(body, { 'content-type': contentType }))
    const blob = await fetchSiteFileContent(MANAGER, 'file_x', true)
    expect(blob.type).toBe('application/octet-stream')
  })

  it('keeps an inline-safe type, parameters and all', async () => {
    fetchMock.mockResolvedValue(answer('hi', { 'content-type': 'text/plain; charset=utf-8' }))
    const blob = await fetchSiteFileContent(MANAGER, 'file_txt', true)
    expect(blob.type).toBe('text/plain; charset=utf-8')
  })

  it('throws AuthHttpError with the status on a refusal', async () => {
    fetchMock.mockResolvedValue(
      answer(JSON.stringify({ error: { code: 'not_found', message: 'no' } }), { 'content-type': 'application/json' }, 404),
    )
    await expect(fetchSiteFileContent(MANAGER, 'gone', true)).rejects.toBeInstanceOf(AuthHttpError)
  })
})

describe('isInlineSiteFileType', () => {
  it.each(['image/png', 'IMAGE/JPEG', 'text/plain; charset=utf-8', 'application/json', 'video/mp4'])(
    'is true for %s',
    (type) => expect(isInlineSiteFileType(type)).toBe(true),
  )

  it.each(['text/html', 'image/svg+xml', 'application/pdf', 'text/plain, text/html', '', null, undefined])(
    'is false for %s',
    (type) => expect(isInlineSiteFileType(type)).toBe(false),
  )
})
