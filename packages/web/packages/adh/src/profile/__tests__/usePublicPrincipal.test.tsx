import { describe, it, expect, beforeEach, afterEach, vi } from 'vitest'
import { cleanup, renderHook, waitFor } from '@testing-library/react'
import { usePublicPrincipal } from '../usePublicPrincipal'

/**
 * `usePublicPrincipal`: the anonymous user-then-organization lookup `ProfileFallback` used to run
 * inline. `fetch` stands in for the two `/api/v1/...` calls.
 */

function jsonResponse(body: unknown, status = 200) {
  return { ok: status >= 200 && status < 300, status, json: async () => body } as Response
}

const CREATED = Date.parse('2026-01-02T03:04:05.000Z') / 1000

function userCardWire() {
  return {
    object: 'user',
    slug: 'mikefullerton',
    display_name: 'Mike Fullerton',
    avatar_url: null,
    created: CREATED,
    social_links: [],
    emails: [],
    phones: [],
    addresses: [],
    personas: [],
  }
}

function orgCardWire() {
  return {
    object: 'organization',
    slug: 'fishlamp',
    display_name: 'FishLamp',
    description: 'A small studio.',
    created: CREATED,
    personas: [],
  }
}

let fetchMock: ReturnType<typeof vi.fn>

beforeEach(() => {
  fetchMock = vi.fn((url: string) => {
    throw new Error(`unexpected fetch in this case: ${url}`)
  })
  vi.stubGlobal('fetch', fetchMock)
})

afterEach(() => {
  cleanup()
  vi.unstubAllGlobals()
})

describe('usePublicPrincipal', () => {
  it('starts loading, then answers the user a handle names', async () => {
    fetchMock.mockImplementation((url: string) => {
      if (url.includes('/api/v1/users?handle=mikefullerton')) return Promise.resolve(jsonResponse(userCardWire()))
      throw new Error(`unexpected fetch: ${url}`)
    })

    const { result } = renderHook(() => usePublicPrincipal('mikefullerton'))
    expect(result.current).toEqual({ status: 'loading', principal: null })

    await waitFor(() => expect(result.current.status).toBe('found'))
    expect(result.current.principal).toMatchObject({
      kind: 'user',
      slug: 'mikefullerton',
      displayName: 'Mike Fullerton',
    })
    expect(fetchMock).toHaveBeenCalledTimes(1)
  })

  it('falls back to the organization when no user has the handle', async () => {
    fetchMock.mockImplementation((url: string) => {
      if (url.includes('/api/v1/users?handle=fishlamp')) return Promise.resolve(jsonResponse({}, 404))
      if (url.includes('/api/v1/organizations?slug=fishlamp')) return Promise.resolve(jsonResponse(orgCardWire()))
      throw new Error(`unexpected fetch: ${url}`)
    })

    const { result } = renderHook(() => usePublicPrincipal('fishlamp'))

    await waitFor(() => expect(result.current.status).toBe('found'))
    expect(result.current.principal).toMatchObject({
      kind: 'organization',
      slug: 'fishlamp',
      displayName: 'FishLamp',
      description: 'A small studio.',
    })
  })

  it('answers missing when neither a user nor an organization has the slug', async () => {
    fetchMock.mockImplementation(() => Promise.resolve(jsonResponse({}, 404)))

    const { result } = renderHook(() => usePublicPrincipal('nobody'))

    await waitFor(() => expect(result.current).toEqual({ status: 'missing', principal: null }))
    expect(fetchMock).toHaveBeenCalledTimes(2)
  })

  it('answers error, not missing, when the user lookup fails for another reason', async () => {
    fetchMock.mockImplementation(() => Promise.resolve(jsonResponse({}, 500)))

    const { result } = renderHook(() => usePublicPrincipal('mikefullerton'))

    await waitFor(() => expect(result.current).toEqual({ status: 'error', principal: null }))
    expect(fetchMock).toHaveBeenCalledTimes(1)
  })

  it('answers loading on the very render a slug changes, never the previous slug’s principal', async () => {
    let releaseOrg: (r: Response) => void = () => {}
    fetchMock.mockImplementation((url: string) => {
      if (url.includes('/api/v1/users?handle=mikefullerton')) return Promise.resolve(jsonResponse(userCardWire()))
      if (url.includes('/api/v1/users?handle=fishlamp')) return Promise.resolve(jsonResponse({}, 404))
      if (url.includes('/api/v1/organizations?slug=fishlamp'))
        return new Promise<Response>((resolve) => {
          releaseOrg = resolve
        })
      throw new Error(`unexpected fetch: ${url}`)
    })

    // Every render's answer, so a stale one in between is caught, not just the settled value.
    const seen: Array<{ slug: string; status: string; principalSlug: string | null }> = []
    const { result, rerender } = renderHook(
      ({ slug }) => {
        const r = usePublicPrincipal(slug)
        seen.push({ slug, status: r.status, principalSlug: r.principal?.slug ?? null })
        return r
      },
      { initialProps: { slug: 'mikefullerton' } },
    )
    await waitFor(() => expect(result.current.status).toBe('found'))

    seen.length = 0
    rerender({ slug: 'fishlamp' })
    expect(result.current).toEqual({ status: 'loading', principal: null })
    expect(seen.filter((s) => s.slug === 'fishlamp' && s.principalSlug === 'mikefullerton')).toEqual([])

    // The organization lookup starts only after the user lookup's 404 settles, a few microtasks
    // after the rerender; until then `releaseOrg` is still the no-op it started as.
    await waitFor(() =>
      expect(fetchMock).toHaveBeenCalledWith(expect.stringContaining('/api/v1/organizations?slug=fishlamp')),
    )
    releaseOrg(jsonResponse(orgCardWire()))
    await waitFor(() => expect(result.current.status).toBe('found'))
    expect(result.current.principal).toMatchObject({ kind: 'organization', slug: 'fishlamp' })
  })
})
