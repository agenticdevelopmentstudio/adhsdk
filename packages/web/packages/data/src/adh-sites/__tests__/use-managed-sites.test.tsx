// The manager's react-query hooks (phase 8 review fixes f2, f3, f8): the list and site reads poll
// every 30 s and re-read on every focus despite the toolkit client's 5-minute staleTime, the
// settings read does neither, and a write settles without waiting for the invalidation refetch,
// dropping the old slug's entries first on a delete or slug rename. Each write invalidates only
// the reads it changed (phase 6), and the hover warmer warms the site's data beside its record. The network is faked, as
// manage-client.test.ts beside it does; the client, the hooks and the toolkit's own query client
// are the real ones.
import type { ReactNode } from 'react'
import { act, cleanup, renderHook, waitFor } from '@testing-library/react'
import { afterEach, beforeEach, describe, expect, it, vi } from 'vitest'
import { QueryClientProvider, focusManager, notifyManager } from '@tanstack/react-query'

const token = vi.hoisted(() => ({ read: vi.fn(() => 'tok') }))
vi.mock('@adh-sdk/auth/client', async (importOriginal) => ({
  ...(await importOriginal<typeof import('@adh-sdk/auth/client')>()),
  readAccessToken: token.read,
}))

import {
  adhSitesKeys,
  useAdhSiteMutations,
  useManagedSite,
  useManagedSites,
  useOwnerSites,
  usePrefetchManagedSite,
  useSiteEcosystemAddress,
  useSitesSettings,
} from '../index'
import { managedSiteFeedCache } from '../use-managed-sites'
import { getToolkitQueryClient } from '../../query'

// Notify observers synchronously, so a state is read where it is reached rather than a frame later.
notifyManager.setScheduler((cb) => cb())

type Answer = { ok: boolean; status: number; json: () => Promise<unknown>; text: () => Promise<string> }

const json = (body: unknown, status = 200): Answer => ({
  ok: status >= 200 && status < 300,
  status,
  json: async () => body,
  text: async () => JSON.stringify(body),
})

const site = (slug: string) => ({ id: `site_${slug}`, slug, title: slug, state: 'active' })

/** A request that never answers: a refetch held in flight. */
const held = () => new Promise<Answer>(() => {})

let answer: (url: URL, init: RequestInit) => Answer | Promise<Answer> = () => json({})

const fetchMock = vi.fn(async (input: unknown, init?: RequestInit) =>
  answer(new URL(String(input), 'http://x'), init ?? {}),
)

/** The default routes: each read answers with one row, each write with its body. */
function routes(url: URL, init: RequestInit): Answer | Promise<Answer> {
  const method = init.method ?? 'GET'
  const path = url.pathname
  if (method === 'DELETE') return { ok: true, status: 204, json: async () => ({}), text: async () => '' }
  if (method === 'PATCH') {
    const patch = JSON.parse(String(init.body)) as { slug?: string }
    return json({ site: site(patch.slug ?? 'status') })
  }
  if (path === '/api/ecosystem/sites/eco_1/settings') return json({ settings: { archivedDeleteAfterDays: 7 } })
  if (path === ADDRESS) {
    return json({ address: { handle: 'acme-docs', fromWorkspace: false, path: '/acme-docs/sites' } })
  }
  if (path === '/api/ecosystem/sites/eco_1/status') return json({ site: site('status') })
  if (path === '/api/ecosystem/sites/eco_1' || path === '/api/sites/acme') {
    return json({ sites: [site('status')], nextCursor: null })
  }
  return json({}, 404)
}

/** How many GETs went to `path` (query string ignored). */
function gets(path: string): number {
  return fetchMock.mock.calls.filter(([input, init]) => {
    const url = new URL(String(input), 'http://x')
    return ((init as RequestInit | undefined)?.method ?? 'GET') === 'GET' && url.pathname === path
  }).length
}

const LIST = '/api/ecosystem/sites/eco_1'
const SITE = '/api/ecosystem/sites/eco_1/status'
const OWNER = '/api/sites/acme'
const SETTINGS = '/api/ecosystem/sites/eco_1/settings'
const ADDRESS = '/api/ecosystem/sites/eco_1/address'

/** The toolkit's own client: the hooks pass it to react-query explicitly. Mounted through a
 *  provider, as a host mounts it, since only a mounted client listens for focus. */
const qc = getToolkitQueryClient()
const wrapper = ({ children }: { children: ReactNode }) => (
  <QueryClientProvider client={qc}>{children}</QueryClientProvider>
)

/** The tenant `useTenantId` reads off the faked token: none, since `tok` is not a JWT. */
const TENANT = null

beforeEach(() => {
  fetchMock.mockClear()
  answer = routes
  vi.stubGlobal('fetch', fetchMock)
})

afterEach(() => {
  cleanup()
  vi.useRealTimers()
  vi.restoreAllMocks()
  vi.unstubAllGlobals()
  focusManager.setFocused(undefined)
})

describe('the reads poll every 30 s (adh-sites-manage-client-015)', () => {
  /** Moves the fake clock on by `ms`, then lets the reads that started land: each zero-length
   *  advance yields a real macrotask, which settles the fetch's promise chain. */
  const advance = async (ms: number) => {
    await act(async () => {
      await vi.advanceTimersByTimeAsync(ms)
      for (let i = 0; i < 10; i++) await vi.advanceTimersByTimeAsync(0)
    })
  }

  it('useManagedSite re-reads the open site after 30 s, not before', async () => {
    vi.useFakeTimers()
    const { result } = renderHook(() => useManagedSite('eco_1', 'status'), { wrapper })
    await advance(0)
    expect(result.current.data?.slug).toBe('status')
    expect(gets(SITE)).toBe(1)

    await advance(29_999)
    expect(gets(SITE)).toBe(1)
    await advance(1)
    expect(gets(SITE)).toBe(2)
    await advance(30_000)
    expect(gets(SITE)).toBe(3)
  })

  it('useManagedSites and useOwnerSites re-read every 30 s; useSitesSettings does not', async () => {
    vi.useFakeTimers()
    const { result } = renderHook(
      () => ({
        list: useManagedSites('eco_1'),
        owner: useOwnerSites('acme'),
        settings: useSitesSettings('eco_1'),
      }),
      { wrapper },
    )
    await advance(0)
    expect(result.current.list.isSuccess).toBe(true)
    expect(result.current.owner.isSuccess).toBe(true)
    expect(result.current.settings.isSuccess).toBe(true)
    expect([gets(LIST), gets(OWNER), gets(SETTINGS)]).toEqual([1, 1, 1])

    await advance(30_000)
    expect([gets(LIST), gets(OWNER), gets(SETTINGS)]).toEqual([2, 2, 1])
    await advance(30_000)
    expect([gets(LIST), gets(OWNER), gets(SETTINGS)]).toEqual([3, 3, 1])
  })
})

describe('the reads re-read on every focus (adh-sites-manage-client-015)', () => {
  it('a focus inside the 5-minute staleTime re-reads the lists and the site, and not the settings', async () => {
    const { result } = renderHook(
      () => ({
        list: useManagedSites('eco_1'),
        site: useManagedSite('eco_1', 'status'),
        owner: useOwnerSites('acme'),
        settings: useSitesSettings('eco_1'),
      }),
      { wrapper },
    )
    await waitFor(() => {
      expect(result.current.list.isSuccess).toBe(true)
      expect(result.current.site.isSuccess).toBe(true)
      expect(result.current.owner.isSuccess).toBe(true)
      expect(result.current.settings.isSuccess).toBe(true)
    })
    expect([gets(LIST), gets(SITE), gets(OWNER), gets(SETTINGS)]).toEqual([1, 1, 1, 1])
    // Every entry is seconds old, so fresh by the toolkit client's 5-minute staleTime: a plain
    // `refetchOnWindowFocus: true` would skip them all, which is what the settings read shows.
    expect(qc.getQueryState(adhSitesKeys.site(TENANT, 'eco_1', 'status'))?.isInvalidated).toBe(false)

    act(() => {
      focusManager.setFocused(false)
      focusManager.setFocused(true)
    })
    await waitFor(() => {
      expect([gets(LIST), gets(SITE), gets(OWNER)]).toEqual([2, 2, 2])
    })
    expect(gets(SETTINGS)).toBe(1)
  })
})

// Review f8: the hover warmer is a guess through the shared prefetchQueryQuietly.
describe('usePrefetchManagedSite', () => {
  const BROKEN = '/api/ecosystem/sites/eco_1/broken'

  it('warms the site entry useManagedSite reads, and its data', async () => {
    const DATA = '/api/ecosystem/sites/eco_1/status/data'
    answer = (url, init) => (url.pathname === DATA ? json({ data: { a: 1 }, documents: [] }) : routes(url, init))
    qc.removeQueries({ queryKey: adhSitesKeys.site(TENANT, 'eco_1', 'status') })
    const { result } = renderHook(() => usePrefetchManagedSite('eco_1'), { wrapper })
    act(() => result.current('status'))
    await waitFor(() => expect(qc.getQueryData(adhSitesKeys.site(TENANT, 'eco_1', 'status'))).toBeTruthy())
    await waitFor(() =>
      expect(qc.getQueryData(adhSitesKeys.data(TENANT, 'eco_1', 'status'))).toEqual({ data: { a: 1 }, documents: [] }),
    )
    expect(gets(SITE)).toBe(1)
    expect(gets(DATA)).toBe(1)
  })

  it('a failed guess is read once, not retried, and leaves no errored entry behind', async () => {
    answer = (url, init) => (url.pathname === BROKEN ? json({ error: 'boom' }, 500) : routes(url, init))
    const key = adhSitesKeys.site(TENANT, 'eco_1', 'broken')
    const { result } = renderHook(() => usePrefetchManagedSite('eco_1'), { wrapper })
    act(() => result.current('broken'))
    await waitFor(() => expect(gets(BROKEN)).toBe(1))
    await waitFor(() => expect(qc.getQueryCache().find({ queryKey: key, exact: true })).toBeUndefined())
    // The client's default would retry once, after a second.
    await new Promise((resolve) => setTimeout(resolve, 1_200))
    expect(gets(BROKEN)).toBe(1)
  })

  it('asks nothing until it has an ecosystem', () => {
    const { result } = renderHook(() => usePrefetchManagedSite(undefined), { wrapper })
    act(() => result.current('status'))
    expect(fetchMock).not.toHaveBeenCalled()
  })
})

// A site's address is `/<handle>/sites/<slug>`, and the handle is the ECOSYSTEM's.
describe("the ecosystem's address handle", () => {
  it('useSiteEcosystemAddress reads the handle, and asks nothing until it has an ecosystem', async () => {
    const off = renderHook(() => useSiteEcosystemAddress(undefined), { wrapper })
    expect(off.result.current.fetchStatus).toBe('idle')
    expect(gets(ADDRESS)).toBe(0)

    const { result } = renderHook(() => useSiteEcosystemAddress('eco_1'), { wrapper })
    await waitFor(() => expect(result.current.isSuccess).toBe(true))
    expect(result.current.data).toEqual({ handle: 'acme-docs', fromWorkspace: false, path: '/acme-docs/sites' })
    expect(gets(ADDRESS)).toBe(1)
  })

  it('saveAddress PUTs the handle and answers the address as saved', async () => {
    const saved = { handle: 'acme-guides', fromWorkspace: false, path: '/acme-guides/sites' }
    answer = (url, init) =>
      init.method === 'PUT' && url.pathname === ADDRESS ? json({ address: saved }) : routes(url, init)
    const { result } = renderHook(() => useAdhSiteMutations('eco_1'), { wrapper })
    let got: unknown
    await act(async () => {
      got = await result.current.saveAddress.mutateAsync({ handle: 'acme-guides' })
    })
    expect(got).toEqual(saved)
    const put = fetchMock.mock.calls.find(([, init]) => (init as RequestInit | undefined)?.method === 'PUT')
    expect(new URL(String(put?.[0]), 'http://x').pathname).toBe(ADDRESS)
    expect(JSON.parse(String((put?.[1] as RequestInit).body))).toEqual({ handle: 'acme-guides' })
  })
})

describe('the writes (adh-sites-manage-client-014)', () => {
  const siteKey = adhSitesKeys.site(TENANT, 'eco_1', 'status')
  const otherKey = adhSitesKeys.site(TENANT, 'eco_1', 'other')

  /** Mounts the live list beside the writes and seeds the open site's site, data and logs entries,
   *  plus another site's, then holds every later list read in flight. */
  async function mountWithCache() {
    const hook = renderHook(
      () => ({ list: useManagedSites('eco_1'), m: useAdhSiteMutations('eco_1') }),
      { wrapper },
    )
    await waitFor(() => expect(hook.result.current.list.isSuccess).toBe(true))
    qc.setQueryData(siteKey, site('status'))
    qc.setQueryData([...siteKey, 'data'], { data: {}, documents: [] })
    qc.setQueryData([...siteKey, 'logs'], [])
    qc.setQueryData(otherKey, site('other'))
    answer = (url, init) =>
      (init.method ?? 'GET') === 'GET' && url.pathname === LIST ? held() : routes(url, init)
    return hook
  }

  const cached = (key: readonly unknown[]) => qc.getQueryCache().find({ queryKey: key, exact: true })

  /** Starts a write without awaiting it, and reports whether it has settled. */
  function start(run: () => Promise<unknown>): { settled: () => boolean } {
    let done = false
    act(() => {
      void run().then(() => {
        done = true
      })
    })
    return { settled: () => done }
  }

  it('a delete settles while the invalidation refetch is still in flight, the old slug dropped first', async () => {
    const { result } = await mountWithCache()
    const removeSpy = vi.spyOn(qc, 'removeQueries')
    const invalidateSpy = vi.spyOn(qc, 'invalidateQueries')

    const write = start(() => result.current.m.remove.mutateAsync({ slug: 'status' }))
    await waitFor(() => expect(write.settled()).toBe(true))

    // The list's re-read is held open, so the delete did not wait on it.
    expect(result.current.list.isFetching).toBe(true)
    expect(cached(siteKey)).toBeUndefined()
    expect(cached([...siteKey, 'data'])).toBeUndefined()
    expect(cached([...siteKey, 'logs'])).toBeUndefined()
    // Only the lists changed: another site's record is not read again.
    expect(cached(otherKey)?.state.isInvalidated).toBe(false)

    expect(removeSpy).toHaveBeenCalledWith({ queryKey: siteKey })
    expect(invalidateSpy).toHaveBeenCalledWith(
      expect.objectContaining({ queryKey: adhSitesKeys.managedAll(TENANT, 'eco_1') }),
    )
    expect(invalidateSpy).toHaveBeenCalledWith(expect.objectContaining({ queryKey: adhSitesKeys.ownerAll(TENANT) }))
    expect(invalidateSpy).not.toHaveBeenCalledWith(expect.objectContaining({ queryKey: ['adh-sites'] }))
    expect(removeSpy.mock.invocationCallOrder[0]!).toBeLessThan(invalidateSpy.mock.invocationCallOrder[0]!)
  })

  it('a slug rename drops the old slug first and settles without waiting', async () => {
    const { result } = await mountWithCache()
    const removeSpy = vi.spyOn(qc, 'removeQueries')
    const invalidateSpy = vi.spyOn(qc, 'invalidateQueries')

    const write = start(() => result.current.m.update.mutateAsync({ slug: 'status', patch: { slug: 'board' } }))
    await waitFor(() => expect(write.settled()).toBe(true))

    expect(result.current.list.isFetching).toBe(true)
    expect(cached(siteKey)).toBeUndefined()
    expect(cached([...siteKey, 'data'])).toBeUndefined()
    expect(cached([...siteKey, 'logs'])).toBeUndefined()
    expect(removeSpy).toHaveBeenCalledWith({ queryKey: siteKey })
    expect(removeSpy.mock.invocationCallOrder[0]!).toBeLessThan(invalidateSpy.mock.invocationCallOrder[0]!)
  })

  it('an update that keeps the slug only invalidates, and settles without waiting', async () => {
    const { result } = await mountWithCache()
    const removeSpy = vi.spyOn(qc, 'removeQueries')
    const invalidateSpy = vi.spyOn(qc, 'invalidateQueries')

    const write = start(() => result.current.m.update.mutateAsync({ slug: 'status', patch: { title: 'T' } }))
    await waitFor(() => expect(write.settled()).toBe(true))

    expect(result.current.list.isFetching).toBe(true)
    expect(removeSpy).not.toHaveBeenCalled()
    expect(invalidateSpy).toHaveBeenCalledWith({ queryKey: siteKey, exact: true })
    expect(cached(siteKey)?.state.isInvalidated).toBe(true)
    // The record only: its data and logs, under its key, are not read again.
    expect(cached([...siteKey, 'data'])?.state.isInvalidated).toBe(false)
    expect(cached([...siteKey, 'logs'])?.state.isInvalidated).toBe(false)
    expect(cached(otherKey)?.state.isInvalidated).toBe(false)
  })

  it('an update that sends its own slug unchanged keeps the entries', async () => {
    const { result } = await mountWithCache()
    const removeSpy = vi.spyOn(qc, 'removeQueries')

    const write = start(() => result.current.m.update.mutateAsync({ slug: 'status', patch: { slug: 'status' } }))
    await waitFor(() => expect(write.settled()).toBe(true))

    expect(removeSpy).not.toHaveBeenCalled()
    expect(cached(siteKey)).toBeDefined()
  })

  it('the other writes settle without waiting on the refetch', async () => {
    const { result } = await mountWithCache()
    answer = (url, init) => {
      const method = init.method ?? 'GET'
      if (method === 'GET' && url.pathname === LIST) return held()
      if (method === 'POST') return json({ site: site('status') })
      if (method === 'PUT') return json({ settings: { archivedDeleteAfterDays: 30 } })
      return routes(url, init)
    }
    const writes = [
      start(() => result.current.m.setState.mutateAsync({ slug: 'status', state: 'inactive' })),
      start(() => result.current.m.extend.mutateAsync({ slug: 'status' })),
      start(() => result.current.m.saveSettings.mutateAsync({ archivedDeleteAfterDays: 30 })),
      start(() => result.current.m.clearData.mutateAsync({ slug: 'status', key: 'k' })),
    ]
    await waitFor(() => expect(writes.map((w) => w.settled())).toEqual([true, true, true, true]))
    expect(result.current.list.isFetching).toBe(true)
  })

  it('clearing a key invalidates only that site\'s data', async () => {
    const { result } = await mountWithCache()
    answer = (url, init) => ((init.method ?? 'GET') === 'GET' && url.pathname === LIST ? held() : routes(url, init))
    const write = start(() => result.current.m.clearData.mutateAsync({ slug: 'status', key: 'k' }))
    await waitFor(() => expect(write.settled()).toBe(true))
    expect(cached(adhSitesKeys.data(TENANT, 'eco_1', 'status'))?.state.isInvalidated).toBe(true)
    expect(cached(siteKey)?.state.isInvalidated).toBe(false)
    expect(cached(adhSitesKeys.logs(TENANT, 'eco_1', 'status'))?.state.isInvalidated).toBe(false)
    expect(cached(adhSitesKeys.managed(TENANT, 'eco_1'))?.state.isInvalidated).toBe(false)
  })

  it("a new address invalidates every site record of the ecosystem, none of their data", async () => {
    const { result } = await mountWithCache()
    const saved = { handle: 'acme-guides', fromWorkspace: false, path: '/acme-guides/sites' }
    answer = (url, init) => {
      if ((init.method ?? 'GET') === 'GET' && url.pathname === LIST) return held()
      if (init.method === 'PUT' && url.pathname === ADDRESS) return json({ address: saved })
      return routes(url, init)
    }
    const write = start(() => result.current.m.saveAddress.mutateAsync({ handle: 'acme-guides' }))
    await waitFor(() => expect(write.settled()).toBe(true))
    expect(cached(siteKey)?.state.isInvalidated).toBe(true)
    expect(cached(otherKey)?.state.isInvalidated).toBe(true)
    expect(cached(adhSitesKeys.data(TENANT, 'eco_1', 'status'))?.state.isInvalidated).toBe(false)
    expect(result.current.list.isFetching).toBe(true)
  })
})

describe("the live feed's cache: a change made while a data read is in flight", () => {
  const DATA = '/api/ecosystem/sites/eco_1/status/data'
  const dataKey = adhSitesKeys.data(TENANT, 'eco_1', 'status')
  const entry = () => qc.getQueryCache().find({ queryKey: dataKey, exact: true })

  /** Hold the data read open; `release` answers it with `body`. */
  function holdData(): (body: unknown) => void {
    let release!: (answer: Answer) => void
    const pending = new Promise<Answer>((resolve) => {
      release = resolve
    })
    answer = (url, init) => (url.pathname === DATA ? pending : routes(url, init))
    return (body) => release(json(body))
  }

  beforeEach(() => {
    qc.removeQueries({ queryKey: dataKey, exact: true })
  })

  it('a fresh read that began before the change does not write its older answer over it', async () => {
    const cache = managedSiteFeedCache(qc, TENANT, { ecosystemId: 'eco_1', slug: 'status' })
    qc.setQueryData(dataKey, { data: { a: 1 }, documents: [] })
    const release = holdData()
    const read = cache.data.fetch()
    cache.dataChanged()
    release({ data: { a: 2 }, documents: [] })
    await expect(read).resolves.toEqual({ data: { a: 2 }, documents: [] })
    // The answer is the feed's; the entry keeps the change's mark, so an open Data topic re-reads.
    expect(entry()?.state.isInvalidated).toBe(true)
  })

  it('a fresh read with no change meanwhile writes its answer back', async () => {
    const cache = managedSiteFeedCache(qc, TENANT, { ecosystemId: 'eco_1', slug: 'status' })
    const release = holdData()
    const read = cache.data.fetch()
    release({ data: { a: 3 }, documents: [] })
    await read
    expect(qc.getQueryData(dataKey)).toEqual({ data: { a: 3 }, documents: [] })
    expect(entry()?.state.isInvalidated).toBe(false)
  })

  it("a cached read that began before the change leaves the entry marked stale", async () => {
    const cache = managedSiteFeedCache(qc, TENANT, { ecosystemId: 'eco_1', slug: 'status' })
    const release = holdData()
    const read = cache.data.read()
    await waitFor(() => expect(gets(DATA)).toBe(1))
    cache.dataChanged()
    release({ data: { a: 4 }, documents: [] })
    await read
    expect(entry()?.state.isInvalidated).toBe(true)
  })
})
