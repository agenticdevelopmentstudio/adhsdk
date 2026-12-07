// A site's files in the manager's cache after the phase 9 review: the files entry sits under the
// site's key, so a delete or a slug rename drops the old slug's files with its site (f1); and the
// files read polls inside the 15-minute life of its presigned URLs and on every focus (f5). The
// network is faked, as use-managed-sites.test.tsx beside it does; the client, the hooks and the
// toolkit's own query client are the real ones.
import type { ReactNode } from 'react'
import { act, cleanup, renderHook, waitFor } from '@testing-library/react'
import { afterEach, beforeEach, describe, expect, it, vi } from 'vitest'
import { QueryClientProvider, focusManager, notifyManager } from '@tanstack/react-query'

const token = vi.hoisted(() => ({ read: vi.fn(() => 'tok') }))
vi.mock('@adh-sdk/auth/client', async (importOriginal) => ({
  ...(await importOriginal<typeof import('@adh-sdk/auth/client')>()),
  readAccessToken: token.read,
}))

import { adhSitesKeys, useAdhSiteMutations, useManagedSiteFiles, useManagedSites } from '../index'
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

const fileRow = (name: string) => ({
  id: `file_${name}`,
  path: `/files/${name}`,
  contentType: 'image/png',
  sizeBytes: 5,
  status: 'ready',
  updatedAt: null,
  url: `https://store.example/${name}?sig=1`,
})

/** A request that never answers: a refetch held in flight. */
const held = () => new Promise<Answer>(() => {})

let answer: (url: URL, init: RequestInit) => Answer | Promise<Answer> = () => json({})

const fetchMock = vi.fn(async (input: unknown, init?: RequestInit) =>
  answer(new URL(String(input), 'http://x'), init ?? {}),
)

const LIST = '/api/ecosystem/sites/eco_1'
const FILES = '/api/ecosystem/sites/eco_1/status/files'

/** The default routes: each read answers with one row, each write with its body. */
function routes(url: URL, init: RequestInit): Answer | Promise<Answer> {
  const method = init.method ?? 'GET'
  const path = url.pathname
  if (method === 'DELETE') return { ok: true, status: 204, json: async () => ({}), text: async () => '' }
  if (method === 'PATCH') {
    const patch = JSON.parse(String(init.body)) as { slug?: string }
    return json({ site: site(patch.slug ?? 'status') })
  }
  if (path === FILES) return json({ files: [fileRow('logo.png')] })
  if (path === LIST) return json({ sites: [site('status')], nextCursor: null })
  return json({}, 404)
}

/** The toolkit's own client: the hooks pass it to react-query explicitly. */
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

describe('the files key sits under the site key (f1)', () => {
  it("adhSitesKeys.files is the site's key plus 'files'", () => {
    const siteKey = adhSitesKeys.site(TENANT, 'eco_1', 'status')
    const filesKey = adhSitesKeys.files(TENANT, 'eco_1', 'status')
    expect(filesKey.slice(0, siteKey.length)).toEqual([...siteKey])
    expect(filesKey).toEqual([...siteKey, 'files'])
  })

  it("another slug's files key is not under this site's key", () => {
    const siteKey = adhSitesKeys.site(TENANT, 'eco_1', 'status')
    const otherFiles = adhSitesKeys.files(TENANT, 'eco_1', 'other')
    expect(otherFiles.slice(0, siteKey.length)).not.toEqual([...siteKey])
  })
})

describe("a delete or slug rename drops the old slug's files (f1)", () => {
  const filesKey = adhSitesKeys.files(TENANT, 'eco_1', 'status')
  const otherFilesKey = adhSitesKeys.files(TENANT, 'eco_1', 'other')

  const cached = (key: readonly unknown[]) => qc.getQueryCache().find({ queryKey: key, exact: true })

  /** Mounts the live list beside the writes, seeds this site's and another site's files entries,
   *  then holds every later list read in flight. */
  async function mountWithFiles() {
    const hook = renderHook(
      () => ({ list: useManagedSites('eco_1'), m: useAdhSiteMutations('eco_1') }),
      { wrapper },
    )
    await waitFor(() => expect(hook.result.current.list.isSuccess).toBe(true))
    qc.setQueryData(filesKey, [fileRow('logo.png')])
    qc.setQueryData(otherFilesKey, [fileRow('hero.png')])
    answer = (url, init) =>
      (init.method ?? 'GET') === 'GET' && url.pathname === LIST ? held() : routes(url, init)
    return hook
  }

  /** Runs a write to its settling. */
  async function run(write: () => Promise<unknown>) {
    let done = false
    act(() => {
      void write().then(() => {
        done = true
      })
    })
    await waitFor(() => expect(done).toBe(true))
  }

  it("a delete removes the deleted slug's files entry and keeps another slug's", async () => {
    const { result } = await mountWithFiles()
    expect(qc.getQueryData(filesKey)).toBeDefined()

    await run(() => result.current.m.remove.mutateAsync({ slug: 'status' }))

    expect(qc.getQueryData(filesKey)).toBeUndefined()
    expect(cached(filesKey)).toBeUndefined()
    expect(qc.getQueryData(otherFilesKey)).toEqual([fileRow('hero.png')])
    expect(cached(otherFilesKey)).toBeDefined()
  })

  it("a slug rename removes the old slug's files entry and keeps another slug's", async () => {
    const { result } = await mountWithFiles()
    expect(qc.getQueryData(filesKey)).toBeDefined()

    await run(() => result.current.m.update.mutateAsync({ slug: 'status', patch: { slug: 'board' } }))

    expect(qc.getQueryData(filesKey)).toBeUndefined()
    expect(cached(filesKey)).toBeUndefined()
    expect(qc.getQueryData(otherFilesKey)).toEqual([fileRow('hero.png')])
    expect(cached(otherFilesKey)).toBeDefined()
  })

  it('an update that keeps the slug keeps the files entry', async () => {
    const { result } = await mountWithFiles()

    await run(() => result.current.m.update.mutateAsync({ slug: 'status', patch: { title: 'T' } }))

    expect(cached(filesKey)).toBeDefined()
    // A change to the record invalidates the site's key exactly, so its files are not re-read.
    expect(cached(filesKey)?.state.isInvalidated).toBe(false)
  })
})

describe('useManagedSiteFiles re-reads before the presigned URLs expire (f5)', () => {
  /** The backend's SITE_FILE_URL_TTL_SECONDS: how long each listed file's presigned GET lives. */
  const URL_TTL_MS = 15 * 60_000
  const filesKey = adhSitesKeys.files(TENANT, 'eco_1', 'status')

  /** How many GETs went to the files list. */
  const fileGets = () =>
    fetchMock.mock.calls.filter(([input, init]) => {
      const url = new URL(String(input), 'http://x')
      return ((init as RequestInit | undefined)?.method ?? 'GET') === 'GET' && url.pathname === FILES
    }).length

  /** The options the mounted hook gave its query. */
  const observed = () => qc.getQueryCache().find({ queryKey: filesKey, exact: true })?.observers[0]?.options

  /** Moves the fake clock on by `ms`, then lets the reads that started land. */
  const advance = async (ms: number) => {
    await act(async () => {
      await vi.advanceTimersByTimeAsync(ms)
      for (let i = 0; i < 10; i++) await vi.advanceTimersByTimeAsync(0)
    })
  }

  it("polls inside the URLs' 15-minute life and re-reads on every focus", async () => {
    const { result } = renderHook(() => useManagedSiteFiles('eco_1', 'status'), { wrapper })
    await waitFor(() => expect(result.current.isSuccess).toBe(true))

    const options = observed()
    expect(options?.refetchOnWindowFocus).toBe('always')
    const interval = options?.refetchInterval
    expect(typeof interval).toBe('number')
    expect(interval as number).toBeGreaterThan(0)
    expect(interval as number).toBeLessThan(URL_TTL_MS)
  })

  it('re-reads the list once the interval has passed, not before, and again after it', async () => {
    vi.useFakeTimers()
    const { result } = renderHook(() => useManagedSiteFiles('eco_1', 'status'), { wrapper })
    await advance(0)
    expect(result.current.data?.map((f) => f.path)).toEqual(['/files/logo.png'])
    expect(fileGets()).toBe(1)
    const interval = observed()?.refetchInterval as number

    await advance(interval - 1)
    expect(fileGets()).toBe(1)
    await advance(1)
    expect(fileGets()).toBe(2)
    await advance(interval)
    expect(fileGets()).toBe(3)
    // Every URL the list handed out was re-read before it lapsed.
    expect(interval).toBeLessThan(URL_TTL_MS)
  })

  it("a focus inside the toolkit client's 5-minute staleTime re-reads the list", async () => {
    const { result } = renderHook(() => useManagedSiteFiles('eco_1', 'status'), { wrapper })
    await waitFor(() => expect(result.current.isSuccess).toBe(true))
    expect(fileGets()).toBe(1)

    act(() => {
      focusManager.setFocused(false)
      focusManager.setFocused(true)
    })
    await waitFor(() => expect(fileGets()).toBe(2))
  })
})

describe('uploadFile sends one PUT and re-reads the files list (7.1.5)', () => {
  /** An XMLHttpRequest that answers each send with the stored file, as the upload route does. */
  class FakeXhr {
    static sent: FakeXhr[] = []
    method = ''
    url = ''
    headers: Record<string, string> = {}
    responseType = ''
    responseText = ''
    status = 0
    body: unknown
    upload: { onprogress: ((e: ProgressEvent) => void) | null } = { onprogress: null }
    onload: (() => void) | null = null
    onerror: (() => void) | null = null
    onabort: (() => void) | null = null
    open(method: string, url: string) {
      this.method = method
      this.url = url
    }
    setRequestHeader(name: string, value: string) {
      this.headers[name] = value
    }
    getResponseHeader(name: string): string | null {
      return name.toLowerCase() === 'content-type' ? 'application/json' : null
    }
    send(body: unknown) {
      this.body = body
      FakeXhr.sent.push(this)
      queueMicrotask(() => {
        this.upload.onprogress?.({ loaded: 5, total: 5, lengthComputable: true } as ProgressEvent)
        this.status = 201
        this.responseText = JSON.stringify({ file: { ...fileRow('logo.png'), id: 'file_new' } })
        this.onload?.()
      })
    }
    abort() {
      this.onabort?.()
    }
  }

  const filesKey = adhSitesKeys.files(TENANT, 'eco_1', 'status')

  beforeEach(() => {
    FakeXhr.sent = []
    vi.stubGlobal('XMLHttpRequest', FakeXhr)
  })

  it('PUTs the file to the upload route, reports progress, and invalidates the files list', async () => {
    const { result } = renderHook(
      () => ({ files: useManagedSiteFiles('eco_1', 'status'), m: useAdhSiteMutations('eco_1') }),
      { wrapper },
    )
    await waitFor(() => expect(result.current.files.isSuccess).toBe(true))
    const listReads = () =>
      fetchMock.mock.calls.filter(([input]) => new URL(String(input), 'http://x').pathname === FILES).length
    const before = listReads()
    const f = new File(['12345'], 'logo.png', { type: 'image/png' })
    const onProgress = vi.fn()

    let stored: unknown
    await act(async () => {
      stored = await result.current.m.uploadFile.mutateAsync({ slug: 'status', file: f, onProgress })
    })

    expect(stored).toMatchObject({ id: 'file_new' })
    expect(FakeXhr.sent).toHaveLength(1)
    expect(FakeXhr.sent[0]!.method).toBe('PUT')
    expect(FakeXhr.sent[0]!.url).toBe('/api/ecosystem/sites/eco_1/status/uploads?path=%2Ffiles%2Flogo.png')
    expect(FakeXhr.sent[0]!.body).toBe(f)
    expect(onProgress).toHaveBeenCalledWith(5, 5)
    // No start, complete or clean-up call went through fetch: only the list re-read.
    expect(
      fetchMock.mock.calls.filter(([, init]) => ((init as RequestInit | undefined)?.method ?? 'GET') !== 'GET'),
    ).toEqual([])
    await waitFor(() => expect(listReads()).toBe(before + 1))
    expect(qc.getQueryCache().find({ queryKey: filesKey, exact: true })).toBeDefined()
  })
})
