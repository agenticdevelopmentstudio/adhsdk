// A site's files in the manager's cache after the phase 9 review: the files entry sits under the
// site's key, so a delete or a slug rename drops the old slug's files with its site (f1). The
// network is faked, as use-managed-sites.test.tsx beside it does; the client, the hooks and the
// toolkit's own query client are the real ones.
import type { ReactNode } from 'react'
import { act, cleanup, renderHook, waitFor } from '@testing-library/react'
import { afterEach, beforeEach, describe, expect, it, vi } from 'vitest'
import { QueryClientProvider, notifyManager } from '@tanstack/react-query'

const token = vi.hoisted(() => ({ read: vi.fn(() => 'tok') }))
vi.mock('@adh-sdk/auth/client', async (importOriginal) => ({
  ...(await importOriginal<typeof import('@adh-sdk/auth/client')>()),
  readAccessToken: token.read,
}))

import { adhSitesKeys, useAdhSiteMutations, useManagedSites } from '../index'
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
    expect(cached(filesKey)?.state.isInvalidated).toBe(true)
  })
})
