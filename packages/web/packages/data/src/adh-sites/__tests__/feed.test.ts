// The site feed: which route each reader reads, and how the stream's events land in the state a
// renderer reads. The network and the browser's EventSource are faked, as stream/__tests__ does;
// the feed, the reads and `connectSse` are the real ones.
import { afterEach, beforeEach, describe, expect, it, vi } from 'vitest'

const token = vi.hoisted(() => ({ read: vi.fn(() => '') }))
vi.mock('@adh-sdk/auth/client', async (importOriginal) => ({
  ...(await importOriginal<typeof import('@adh-sdk/auth/client')>()),
  readAccessToken: token.read,
}))

import { readSiteFeed, siteBasePath, siteFeedKey, subscribeToSiteFeed } from '../index'
import type { AdhSiteTarget } from '../wire'

// ── The browser ──────────────────────────────────────────────────────────────

const sources: FakeEventSource[] = []

class FakeEventSource {
  static readonly CONNECTING = 0
  static readonly OPEN = 1
  static readonly CLOSED = 2

  readyState = FakeEventSource.OPEN
  onerror: (() => void) | null = null
  closed = false
  readonly listeners = new Map<string, EventListenerOrEventListenerObject[]>()

  constructor(readonly url: string) {
    sources.push(this)
  }

  addEventListener(name: string, fn: EventListenerOrEventListenerObject): void {
    const list = this.listeners.get(name) ?? []
    list.push(fn)
    this.listeners.set(name, list)
  }

  removeEventListener(name: string, fn: EventListenerOrEventListenerObject): void {
    const list = (this.listeners.get(name) ?? []).filter((f) => f !== fn)
    if (list.length === 0) this.listeners.delete(name)
    else this.listeners.set(name, list)
  }

  close(): void {
    this.closed = true
    this.readyState = FakeEventSource.CLOSED
  }

  emit(name: string, payload: unknown): void {
    const data = JSON.stringify(payload)
    for (const fn of this.listeners.get(name) ?? []) {
      const event = { type: name, data } as unknown as Event
      if (typeof fn === 'function') fn(event)
      else fn.handleEvent(event)
    }
  }
}

const newest = () => sources[sources.length - 1]!

// ── The network ──────────────────────────────────────────────────────────────

const line = (seq: number, text = `line ${seq}`) => ({
  seq,
  kind: 'info' as const,
  text,
  at: '2026-12-01T00:00:00.000Z',
})

const site = {
  id: 'site_1',
  owner: { kind: 'customer', handle: 'acme' },
  slug: 'status',
  title: 'Status',
  description: null,
  templateKey: null,
  themeKey: null,
  colorMode: 'system',
  visibility: 'public',
  state: 'active',
  revision: 1,
  updatedAt: '2026-12-01T00:00:00.000Z',
  canManage: false,
  document: { root: [] },
}

const json = (body: unknown, status = 200) => ({
  ok: status >= 200 && status < 300,
  status,
  json: async () => body,
  text: async () => JSON.stringify(body),
})

/** Answers each site route by its path; `/files` is a backend with no file storage. */
const fetchMock = vi.fn(async (input: unknown) => {
  const url = new URL(String(input), 'http://x')
  const path = url.pathname.replace(/^\/api\/(public\/)?sites\/[^/]+\/[^/]+/, '')
  if (path === '') return json({ site })
  if (path === '/data') return json({ data: { a: 1, b: 2 }, documents: [] })
  if (path === '/logs') return json({ streams: [{ stream: 'build', lastSeq: 3, updatedAt: null }] })
  if (path === '/logs/build') return json({ stream: 'build', lines: url.searchParams.has('after') ? [] : [line(1), line(2), line(3)] })
  if (path === '/files') {
    return json({ error: { code: 'storage_unavailable', message: 'file storage is not configured' } }, 503)
  }
  return json({ error: { message: 'not found' } }, 404)
})

const requested = () => fetchMock.mock.calls.map((c) => String(c[0]))

const visitor: AdhSiteTarget = { kind: 'visitor', owner: 'acme', slug: 'status' }

/** Subscribe as an anonymous visitor and wait for the first load to land. */
async function openFeed(): Promise<() => void> {
  const unsubscribe = subscribeToSiteFeed(visitor, () => {}, false)
  await vi.waitFor(() => expect(readSiteFeed(siteFeedKey(visitor, false)).status).toBe('ready'))
  return unsubscribe
}

const state = () => readSiteFeed(siteFeedKey(visitor, false))

beforeEach(() => {
  sources.length = 0
  fetchMock.mockClear()
  token.read.mockReturnValue('')
  vi.stubGlobal('EventSource', FakeEventSource)
  vi.stubGlobal('fetch', fetchMock)
})

afterEach(() => {
  vi.unstubAllGlobals()
})

// ── The tests ────────────────────────────────────────────────────────────────

describe('siteBasePath', () => {
  it('reads a visitor with a token through the signed-in route', () => {
    expect(siteBasePath(visitor, true)).toBe('/api/sites/acme/status')
  })

  it('reads a visitor without a token through the public route', () => {
    expect(siteBasePath(visitor, false)).toBe('/api/public/sites/acme/status')
  })

  it('reads a manager through the ecosystem route, token or not', () => {
    const manager: AdhSiteTarget = { kind: 'manager', ecosystemId: 'eco_1', slug: 'status' }
    expect(siteBasePath(manager, true)).toBe('/api/ecosystem/sites/eco_1/status')
    expect(siteBasePath(manager, false)).toBe('/api/ecosystem/sites/eco_1/status')
  })

  it('encodes each segment', () => {
    expect(siteBasePath({ kind: 'visitor', owner: 'a/b', slug: 'c d' }, false)).toBe(
      '/api/public/sites/a%2Fb/c%20d',
    )
  })
})

describe('useSiteFeed — the stream', () => {
  it('opens the public stream anonymously for a visitor with no token', async () => {
    const unsubscribe = await openFeed()
    expect(newest().url).toBe('/api/public/sites/acme/status/stream')
    expect(state().logs.build!.map((l) => l.seq)).toEqual([1, 2, 3])
    expect(state().files).toEqual({})
    unsubscribe()
  })

  it('drops a log seq it already holds', async () => {
    const unsubscribe = await openFeed()
    newest().emit('log', { stream: 'build', lines: [line(3, 'again'), line(4)] })
    await vi.waitFor(() => expect(state().logs.build!.map((l) => l.seq)).toEqual([1, 2, 3, 4]))
    expect(state().logs.build![2]!.text).toBe('line 3')
    unsubscribe()
  })

  it('removes a key on a deleted data event', async () => {
    const unsubscribe = await openFeed()
    expect(state().data).toEqual({ a: 1, b: 2 })
    newest().emit('data', { key: 'a', deleted: true })
    await vi.waitFor(() => expect(state().data).toEqual({ b: 2 }))
    unsubscribe()
  })

  it('marks the feed gone on unavailable', async () => {
    const unsubscribe = await openFeed()
    const source = newest()
    source.emit('unavailable', {})
    await vi.waitFor(() => expect(state().status).toBe('gone'))
    expect(source.closed).toBe(true)
    unsubscribe()
  })

  it('polls each tail after the last seq it holds', async () => {
    const unsubscribe = await openFeed()
    // A hard close drops the feed to polling; window focus runs a poll at once.
    const source = newest()
    source.readyState = FakeEventSource.CLOSED
    source.onerror?.()
    fetchMock.mockClear()
    window.dispatchEvent(new Event('focus'))
    await vi.waitFor(() =>
      expect(requested()).toContain('/api/public/sites/acme/status/logs/build?after=3&limit=1000'),
    )
    unsubscribe()
  })
})
