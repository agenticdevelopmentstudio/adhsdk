// The site feed: which route each reader reads, and how the stream's events land in the state a
// renderer reads. The network and the browser's EventSource are faked, as stream/__tests__ does;
// the feed, the reads and `connectSse` are the real ones.
import { afterEach, beforeEach, describe, expect, it, vi } from 'vitest'

const token = vi.hoisted(() => ({ read: vi.fn(() => '') }))
vi.mock('@adh-sdk/auth/client', async (importOriginal) => ({
  ...(await importOriginal<typeof import('@adh-sdk/auth/client')>()),
  readAccessToken: token.read,
}))

import {
  readSiteFeed,
  SITE_FEED_COALESCE_MS,
  SITE_FEED_RETRY_MAX_MS,
  SITE_FEED_RETRY_MS,
  siteBasePath,
  siteFeedKey,
  subscribeToSiteFeed,
} from '../index'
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

type Answer = ReturnType<typeof json>

const routeOf = (input: unknown) => {
  const url = new URL(String(input), 'http://x')
  return { url, path: url.pathname.replace(/^\/api\/(public\/)?sites\/[^/]+\/[^/]+/, '') }
}

/** Answers each site route by its path; `/files` is a backend with no file storage. */
async function answer(input: unknown): Promise<Answer> {
  const { url, path } = routeOf(input)
  if (path === '') return json({ site })
  if (path === '/data') return json({ data: { a: 1, b: 2 }, documents: [] })
  if (path === '/logs') return json({ streams: [{ stream: 'build', lastSeq: 3, updatedAt: null }] })
  if (path === '/logs/build') return json({ stream: 'build', lines: url.searchParams.has('after') ? [] : [line(1), line(2), line(3)] })
  if (path === '/files') {
    return json({ error: { code: 'storage_unavailable', message: 'file storage is not configured' } }, 503)
  }
  return json({ error: { message: 'not found' } }, 404)
}

const fetchMock = vi.fn(answer)

/**
 * Answer some routes differently for one test: `over` returns the answer for a path it decides
 * (or a promise of one, to hold a read open), or undefined to fall through to {@link answer}.
 */
function route(
  over: (path: string, url: URL) => Answer | Promise<Answer | undefined> | undefined,
): void {
  fetchMock.mockImplementation(async (input: unknown) => {
    const { url, path } = routeOf(input)
    return (await over(path, url)) ?? answer(input)
  })
}

const requested = () => fetchMock.mock.calls.map((c) => String(c[0]))

const visitor: AdhSiteTarget = { kind: 'visitor', owner: 'acme', slug: 'status' }

/** Subscribe as an anonymous visitor and wait for the first load, tails and files included. */
async function openFeed(): Promise<() => void> {
  const unsubscribe = subscribeToSiteFeed(visitor, () => {}, false)
  await vi.waitFor(() => {
    const feed = readSiteFeed(siteFeedKey(visitor, false))
    expect(feed.status).toBe('ready')
    expect(feed.logsLoaded && feed.filesLoaded).toBe(true)
  })
  return unsubscribe
}

const state = () => readSiteFeed(siteFeedKey(visitor, false))

beforeEach(() => {
  sources.length = 0
  fetchMock.mockClear()
  fetchMock.mockImplementation(answer)
  token.read.mockReturnValue('')
  vi.stubGlobal('EventSource', FakeEventSource)
  vi.stubGlobal('fetch', fetchMock)
})

afterEach(() => {
  vi.useRealTimers()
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

  it('reads the file list on a poll until a read of it answers, then leaves it to the file timer', async () => {
    // The first load's file read fails: only a poll can repair it on a feed with no stream.
    route((path) => (path === '/files' ? json({ error: { message: 'boom' } }, 500) : undefined))
    const unsubscribe = await openFeed()
    const source = newest()
    source.readyState = FakeEventSource.CLOSED
    source.onerror?.()
    route((path) => (path === '/files' ? json({ files: [] }) : undefined))
    fetchMock.mockClear()
    window.dispatchEvent(new Event('focus'))
    await vi.waitFor(() => expect(requested()).toContain('/api/public/sites/acme/status/files'))
    await vi.waitFor(() => expect(requested()).toContain('/api/public/sites/acme/status/logs/build?after=3&limit=1000'))

    // The list has answered, so the next poll reads it no more.
    await new Promise((resolve) => setTimeout(resolve, 0))
    fetchMock.mockClear()
    window.dispatchEvent(new Event('focus'))
    await vi.waitFor(() => expect(requested()).toContain('/api/public/sites/acme/status/logs/build?after=3&limit=1000'))
    expect(requested()).not.toContain('/api/public/sites/acme/status/files')
    unsubscribe()
  })

  it('reads the file list on a resync when the first read of it failed', async () => {
    route((path) => (path === '/files' ? json({ error: { message: 'boom' } }, 500) : undefined))
    const unsubscribe = await openFeed()
    expect(state().files).toEqual({})
    route((path) => (path === '/files' ? json({ files: [file('a.txt', 'file_a')] }) : undefined))
    fetchMock.mockClear()
    newest().emit('resync', {})
    await vi.waitFor(() => expect(state().files).toEqual({ 'a.txt': feedFile('file_a') }))
    unsubscribe()
  })
})

// ── Recovery: the first load, 404s and the stream's `ready` ───────────────────
//
// These run on fake timers, so a backoff of a minute costs nothing. `tick` advances the clock and
// lets every read the timers started settle; `settle` also waits out the coalescing window, so
// what `readSiteFeed` returns afterwards is what a renderer would see.

const SITE = '/api/public/sites/acme/status'
const reads = (path: string) => requested().filter((u) => u === `${SITE}${path}`).length
const tick = (ms = 0) => vi.advanceTimersByTimeAsync(ms)
const settle = () => tick(SITE_FEED_COALESCE_MS)
const fakeTimers = (): void => {
  vi.useFakeTimers({ toFake: ['setTimeout', 'clearTimeout', 'setInterval', 'clearInterval'] })
}

const failure = () => json({ error: { message: 'boom' } }, 500)
const missing = () => json({ error: { message: 'not found' } }, 404)

const ready = (revision = site.revision, streams = [{ stream: 'build', lastSeq: 3 }]) => ({
  site: { state: 'active', revision },
  streams,
})

/** A file as the backend lists it. It still sends a presigned `url` until adh-sites-storage phase
 *  8; the feed ignores it (7.2.3). */
const file = (path: string, id: string) => ({
  id,
  path,
  contentType: 'text/plain',
  sizeBytes: 1,
  status: 'ready',
  updatedAt: null,
  url: `https://r2.example/${id}?X-Amz-Signature=x`,
})

/** The feed's entry for {@link file}: path → id, type and size, never a URL. */
const feedFile = (id: string) => ({ id, contentType: 'text/plain', sizeBytes: 1 })

/** A read held open until `release` is called, so a test can act while it is in flight. */
function heldOpen(): { held: Promise<undefined>; release: () => void } {
  let release!: () => void
  const held = new Promise<undefined>((resolve) => {
    release = () => resolve(undefined)
  })
  return { held, release }
}

/** Subscribe on fake timers and let the first load (failed or not) land. */
async function openOnFakeTimers(): Promise<() => void> {
  const unsubscribe = subscribeToSiteFeed(visitor, () => {}, false)
  await settle()
  return unsubscribe
}

describe('useSiteFeed — a failed first load', () => {
  beforeEach(fakeTimers)

  it('shows error and retries after 2s, doubling each time up to 60s', async () => {
    route((path) => (path === '' ? failure() : undefined))
    const unsubscribe = await openOnFakeTimers()
    expect(state().status).toBe('error')
    expect(state().error).toBeTruthy()
    expect(reads('')).toBe(1)

    // 2s, 4s, 8s, 16s, 32s, then capped at 60s rather than 64s.
    const waits = [2_000, 4_000, 8_000, 16_000, 32_000, 60_000, 60_000]
    expect(waits[0]).toBe(SITE_FEED_RETRY_MS)
    expect(Math.max(...waits)).toBe(SITE_FEED_RETRY_MAX_MS)
    // The first wait started when the first load failed, so the coalescing window `settle`
    // waited out above is already part of it.
    let elapsed = SITE_FEED_COALESCE_MS
    for (const [i, wait] of waits.entries()) {
      await tick(wait - 1 - elapsed)
      expect(reads('')).toBe(i + 1)
      await tick(1)
      expect(reads('')).toBe(i + 2)
      elapsed = 0
    }
    expect(state().status).toBe('error')
    unsubscribe()
  })

  it('moves to ready on the first retry that succeeds, and stops retrying', async () => {
    let failing = true
    route((path) => (path === '' && failing ? failure() : undefined))
    const unsubscribe = await openOnFakeTimers()
    expect(state().status).toBe('error')

    failing = false
    await tick(SITE_FEED_RETRY_MS)
    await settle()
    expect(state().status).toBe('ready')
    expect(state().error).toBeNull()
    expect(state().site?.id).toBe('site_1')
    expect(state().data).toEqual({ a: 1, b: 2 })

    const after = reads('')
    await tick(SITE_FEED_RETRY_MAX_MS * 2)
    expect(reads('')).toBe(after)
    unsubscribe()
  })

  it('retries at once on a poll, without waiting for the backoff', async () => {
    let failing = true
    route((path) => (path === '' && failing ? failure() : undefined))
    const unsubscribe = await openOnFakeTimers()
    expect(state().status).toBe('error')

    failing = false
    // A hard close drops the feed to polling; window focus runs a poll at once.
    const source = newest()
    source.readyState = FakeEventSource.CLOSED
    source.onerror?.()
    window.dispatchEvent(new Event('focus'))
    await settle()
    expect(state().status).toBe('ready')
    expect(state().error).toBeNull()
    // The poll read everything again, not only the site.
    expect(reads('/data')).toBe(2)
    unsubscribe()
  })

  it('retries at once on a stream ready, without waiting for the backoff', async () => {
    let failing = true
    route((path) => (path === '' && failing ? failure() : undefined))
    const unsubscribe = await openOnFakeTimers()
    expect(state().status).toBe('error')

    failing = false
    newest().emit('ready', ready())
    await settle()
    expect(state().status).toBe('ready')

    // The pending backoff was cancelled: nothing reads the site again on its own.
    const after = reads('')
    await tick(SITE_FEED_RETRY_MAX_MS * 2)
    expect(reads('')).toBe(after)
    unsubscribe()
  })

  it('does not start a second load while one is in flight', async () => {
    const { held, release } = heldOpen()
    let failing = true
    route((path) => {
      if (path !== '') return undefined
      return failing ? failure() : held
    })
    const unsubscribe = await openOnFakeTimers()
    failing = false
    newest().emit('ready', ready()) // starts a retry, held open
    await tick()
    newest().emit('ready', ready()) // a second ready while that retry is in flight
    await tick()
    expect(reads('')).toBe(2)
    release()
    await settle()
    expect(state().status).toBe('ready')
    unsubscribe()
  })
})

describe('useSiteFeed — what a 404 means', () => {
  beforeEach(fakeTimers)

  it("marks the feed gone on the site's own 404, and does not retry", async () => {
    route((path) => (path === '' ? missing() : undefined))
    const unsubscribe = await openOnFakeTimers()
    expect(state().status).toBe('gone')
    await tick(SITE_FEED_RETRY_MAX_MS * 2)
    expect(reads('')).toBe(1)
    unsubscribe()
  })

  it("closes the stream on the site's own 404, while the feed is still subscribed", async () => {
    route((path) => (path === '' ? missing() : undefined))
    const unsubscribe = await openOnFakeTimers()
    expect(state().status).toBe('gone')
    expect(newest().closed).toBe(true)
    unsubscribe()
  })

  it('treats a 404 on the data in the first load as a failure to retry, not a gone site', async () => {
    let failing = true
    route((path) => (path === '/data' && failing ? missing() : undefined))
    const unsubscribe = await openOnFakeTimers()
    expect(state().status).toBe('error')
    failing = false
    await tick(SITE_FEED_RETRY_MS)
    await settle()
    expect(state().status).toBe('ready')
    unsubscribe()
  })

  it('paints without the tails when the stream list 404s on the first load', async () => {
    route((path) => (path === '/logs' ? missing() : undefined))
    const unsubscribe = await openOnFakeTimers()
    expect(state().status).toBe('ready')
    expect(state().logsLoaded).toBe(true)
    expect(state().logs).toEqual({})
    unsubscribe()
  })

  it('drops a log stream that 404s and keeps the site', async () => {
    const unsubscribe = await openOnFakeTimers()
    expect(state().status).toBe('ready')
    expect(state().logs.build).toHaveLength(3)

    route((path) => (path === '/logs/build' ? missing() : undefined))
    newest().emit('resync', {})
    await settle()
    expect(state().logs).not.toHaveProperty('build')
    expect(state().status).toBe('ready')
    unsubscribe()
  })

  it('drops a log stream that 404s on the first load, and still loads', async () => {
    route((path) => (path === '/logs/build' ? missing() : undefined))
    const unsubscribe = await openOnFakeTimers()
    expect(state().status).toBe('ready')
    expect(state().logs).not.toHaveProperty('build')
    unsubscribe()
  })

  it('reads a file list that 404s as no files', async () => {
    let files: Answer = json({ files: [file('a.txt', 'file_a')] })
    route((path) => (path === '/files' ? files : undefined))
    const unsubscribe = await openOnFakeTimers()
    expect(state().files).toEqual({ 'a.txt': feedFile('file_a') })

    files = missing()
    newest().emit('file', {})
    await settle()
    expect(state().files).toEqual({})
    expect(state().status).toBe('ready')
    // Only the files were read: a missing file list does not ask whether the site is gone.
    expect(reads('')).toBe(1)
    unsubscribe()
  })

  it('loads with no files when the file list 404s on the first load', async () => {
    route((path) => (path === '/files' ? missing() : undefined))
    const unsubscribe = await openOnFakeTimers()
    expect(state().status).toBe('ready')
    expect(state().files).toEqual({})
    unsubscribe()
  })

  it('asks the site when another read 404s, and stays ready when the site is there', async () => {
    const unsubscribe = await openOnFakeTimers()
    route((path) => (path === '/data' ? missing() : undefined))
    newest().emit('resync', {})
    await settle()
    expect(reads('')).toBe(2)
    expect(state().status).toBe('ready')
    unsubscribe()
  })

  it('marks the feed gone when another read 404s and the site then 404s too', async () => {
    const unsubscribe = await openOnFakeTimers()
    route((path) => (path === '/data' || path === '' ? missing() : undefined))
    newest().emit('resync', {})
    await settle()
    expect(state().status).toBe('gone')
    unsubscribe()
  })
})

describe('useSiteFeed — the stream ready', () => {
  beforeEach(fakeTimers)

  it('keeps a ready that beats the first load and catches up to it when the load lands', async () => {
    const { held, release } = heldOpen()
    // The stream list is held open, so the first load is still in flight when ready arrives.
    route((path) => (path === '/logs' ? held : undefined))
    const unsubscribe = subscribeToSiteFeed(visitor, () => {}, false)
    await tick()
    // The site moved on to revision 2 and the build stream to seq 5 before the stream opened.
    newest().emit('ready', ready(2, [{ stream: 'build', lastSeq: 5 }]))
    await tick()
    expect(reads('')).toBe(1)
    expect(requested()).not.toContain(`${SITE}/logs/build?after=3&limit=1000`)

    release()
    await settle()
    expect(state().status).toBe('ready')
    expect(reads('')).toBe(2)
    expect(requested()).toContain(`${SITE}/logs/build?after=3&limit=1000`)
    unsubscribe()
  })

  it('reads the tail of a stream it holds no lines of when its lastSeq is past 0', async () => {
    route((path) =>
      path === '/logs/deploy' ? json({ stream: 'deploy', lines: [line(1), line(2)] }) : undefined,
    )
    const unsubscribe = await openOnFakeTimers()
    newest().emit(
      'ready',
      ready(site.revision, [
        { stream: 'build', lastSeq: 3 },
        { stream: 'deploy', lastSeq: 2 },
        { stream: 'empty', lastSeq: 0 },
      ]),
    )
    await settle()
    expect(requested()).toContain(`${SITE}/logs/deploy?limit=500`)
    expect(requested().some((u) => u.startsWith(`${SITE}/logs/empty`))).toBe(false)
    // A stream it is caught up on is not read again.
    expect(requested().some((u) => u.startsWith(`${SITE}/logs/build?after`))).toBe(false)
    expect(state().logs.deploy!.map((l) => l.seq)).toEqual([1, 2])
    unsubscribe()
  })

  it('reads the data and the file list again on each ready', async () => {
    let data: Record<string, unknown> = { a: 1, b: 2 }
    let files = [file('a.txt', 'file_a')]
    route((path) => {
      if (path === '/data') return json({ data, documents: [] })
      if (path === '/files') return json({ files })
      return undefined
    })
    const unsubscribe = await openOnFakeTimers()
    expect(reads('/data')).toBe(1)
    expect(reads('/files')).toBe(1)

    // Changes the stream's events carried while the browser was reconnecting, now lost.
    data = { a: 9 }
    files = [file('b.txt', 'file_b')]
    newest().emit('ready', ready())
    await settle()
    expect(reads('/data')).toBe(2)
    expect(reads('/files')).toBe(2)
    expect(state().data).toEqual({ a: 9 })
    expect(state().files).toEqual({ 'b.txt': feedFile('file_b') })
    // The site's revision did not move, so it is not read again.
    expect(reads('')).toBe(1)
    unsubscribe()
  })

  it('drops an older data read that lands after a newer one began', async () => {
    const older = heldOpen()
    let dataReads = 0
    route(async (path) => {
      if (path !== '/data') return undefined
      dataReads += 1
      if (dataReads === 2) {
        await older.held
        return json({ data: { a: 'old' }, documents: [] })
      }
      if (dataReads === 3) return json({ data: { a: 'new' }, documents: [] })
      return undefined
    })
    const unsubscribe = await openOnFakeTimers()

    // The first ready's data read is held open; the second ready's begins after it and lands.
    newest().emit('ready', ready())
    await settle()
    newest().emit('ready', ready())
    await settle()
    expect(dataReads).toBe(3)
    expect(state().data).toEqual({ a: 'new' })

    // The older read lands last: its answer is dropped, not written over the newer one.
    older.release()
    await settle()
    expect(state().data).toEqual({ a: 'new' })
    unsubscribe()
  })
})

describe('useSiteFeed — the first paint', () => {
  beforeEach(fakeTimers)

  it('is ready once the site and data are in, before the tails and the file list', async () => {
    const logs = heldOpen()
    const files = heldOpen()
    route((path) => (path === '/logs' ? logs.held : path === '/files' ? files.held : undefined))
    const unsubscribe = subscribeToSiteFeed(visitor, () => {}, false)
    await settle()
    expect(state().status).toBe('ready')
    expect(state().data).toEqual({ a: 1, b: 2 })
    expect(state().logsLoaded).toBe(false)
    expect(state().filesLoaded).toBe(false)

    logs.release()
    await settle()
    expect(state().logsLoaded).toBe(true)
    expect(state().logs.build!.map((l) => l.seq)).toEqual([1, 2, 3])
    expect(state().filesLoaded).toBe(false)

    files.release()
    await settle()
    expect(state().filesLoaded).toBe(true)
    unsubscribe()
  })

  it('does not read the data or files again for a ready its reads began after', async () => {
    let failing = true
    route((path) => (path === '' && failing ? failure() : undefined))
    const unsubscribe = await openOnFakeTimers()
    expect(state().status).toBe('error')
    expect(reads('/data')).toBe(1)
    expect(reads('/files')).toBe(0)

    // The ready retries the load at once; its reads begin after the ready arrived, with the stream
    // already listening, so catching up to that ready reads neither again.
    failing = false
    newest().emit('ready', ready())
    await settle()
    expect(state().status).toBe('ready')
    expect(reads('/data')).toBe(2)
    expect(reads('/files')).toBe(1)
    unsubscribe()
  })
})

describe('useSiteFeed — a manager reads through the cache', () => {
  beforeEach(fakeTimers)
  // A manager's stream is authed: with no token it would poll and open no EventSource.
  beforeEach(() => {
    token.read.mockReturnValue('token')
  })

  const manager: AdhSiteTarget = { kind: 'manager', ecosystemId: 'eco_1', slug: 'status' }
  const managerState = () => readSiteFeed(siteFeedKey(manager, false))

  function fakeCache() {
    const response = { data: { cached: true }, documents: [] }
    return {
      site: { read: vi.fn(async () => site as never), fetch: vi.fn(async () => site as never) },
      data: { read: vi.fn(async () => response), fetch: vi.fn(async () => response) },
      dataChanged: vi.fn(),
    }
  }

  it('takes the first paint from a cached read, then reads anew on a ready', async () => {
    const cache = fakeCache()
    const unsubscribe = subscribeToSiteFeed(manager, () => {}, false, cache)
    await settle()
    expect(managerState().status).toBe('ready')
    expect(managerState().data).toEqual({ cached: true })
    expect(cache.site.read).toHaveBeenCalledTimes(1)
    expect(cache.data.read).toHaveBeenCalledTimes(1)
    // Neither went to the network itself.
    expect(requested().some((u) => u === '/api/ecosystem/sites/eco_1/status')).toBe(false)
    expect(requested().some((u) => u.endsWith('/status/data'))).toBe(false)

    // A cached answer's age is unknown, so a ready reads the data anew, through the cache.
    newest().emit('ready', ready(site.revision, []))
    await settle()
    expect(cache.data.fetch).toHaveBeenCalledTimes(1)
    expect(cache.site.fetch).not.toHaveBeenCalled()
    unsubscribe()
  })

  it('tells the cache when the stream changes a key', async () => {
    const cache = fakeCache()
    const unsubscribe = subscribeToSiteFeed(manager, () => {}, false, cache)
    await settle()
    newest().emit('data', { key: 'cached', deleted: true })
    await settle()
    expect(cache.dataChanged).toHaveBeenCalledTimes(1)
    expect(managerState().data).toEqual({})
    unsubscribe()
  })

  it("never uses a cache for a visitor's feed", async () => {
    const cache = fakeCache()
    const unsubscribe = subscribeToSiteFeed(visitor, () => {}, false, cache)
    await settle()
    expect(state().status).toBe('ready')
    expect(cache.site.read).not.toHaveBeenCalled()
    expect(cache.data.read).not.toHaveBeenCalled()
    unsubscribe()
  })
})
