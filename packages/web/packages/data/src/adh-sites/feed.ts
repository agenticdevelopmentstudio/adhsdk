'use client'

// One site's live feed: the site and its document, its data, its log tails and its file URLs,
// loaded once and kept current by the site's stream (adhbackend `lib/sites/siteStreamWatch.ts`).
//
// Module-scoped and ref-counted per target, as ../projects/live.ts does: the first subscriber
// loads the site and opens the stream, the last one closes it, so two components on one site
// cost one EventSource. Changes are coalesced over 150ms, so a burst of events (a log stream
// catching up, several data keys at once) settles into one render.
//
// The stream says what changed and, for data and logs, the new content:
//   ready     on each connect (the browser reconnects on its own, with no poll): catches the site
//             and the tails up to its cursors, and refetches the data and the file list unless
//             the feed read them after this ready arrived (they carry no cursor)
//   data     sets or deletes a key
//   log       appends lines, drops any seq already held, keeps the newest 1000 a stream
//   file      refetches the file list (the event names the path, not the file's new id)
//   site      refetches the site when its revision moved
//   resync    refetches the data and every tail
//   deleted / unavailable   the site is gone (or no longer visible): the feed says so and closes
//
// With no stream (no EventSource, a backend with no notification hub, a CLOSED stream) it polls:
// the site, the data, and each tail after the last seq held. The file list is refetched every 10
// minutes while there are files, the only read that picks up a file added in poll mode.
//
// The first load reads the site and its data, and the feed is `ready` as soon as both are in, so
// the page paints; the log tails and the file list load after it (`logsLoaded`, `filesLoaded`),
// and a failure there is not the site's: the stream's ready, a resync or a poll repairs it.
//
// A manager's feed reads the site and data through the toolkit query cache ({@link SiteFeedCache}),
// so a list's hover prefetch or the Data topic's read serves the first paint and the site is read
// once; every later read the feed makes is a fresh one, written back to the cache.
//
// A first load that fails (other than the site's own 404) shows `error` and is retried with
// backoff, and again on each poll or stream connect; the first one that succeeds moves the feed
// to `ready`. Only the site's own 404 means the site is gone: a log stream that 404s is dropped,
// a file list that 404s is empty, and a 404 from any other read asks the site.

import { useCallback, useRef, useSyncExternalStore } from 'react'
import { isNotFound } from '../http'
import { useToolkitQueryClient } from '../query'
import { connectSse, type SseHandle } from '../stream'
import { useTenantId } from '../tenant'
import { managedSiteFeedCache } from './use-managed-sites'
import {
  fetchSite,
  fetchSiteData,
  fetchSiteFiles,
  fetchSiteLogLines,
  fetchSiteLogStreams,
  isSiteReaderSignedIn,
  siteBasePath,
  siteReadIsAuthed,
} from './site-client'
import {
  ADH_SITE_STREAM_CLOSING_EVENTS,
  ADH_SITE_STREAM_EVENTS,
  type AdhSiteLogLine,
  type AdhSiteDataResponse,
  type AdhSiteRecord,
  type AdhSiteStreamData,
  type AdhSiteStreamLog,
  type AdhSiteStreamReady,
  type AdhSiteStreamSite,
  type AdhSiteTarget,
} from './wire'

/** Coalescing window for a burst of changes, as ../projects/live.ts. */
export const SITE_FEED_COALESCE_MS = 150
/** Lines read per stream on the first load and on a resync. */
export const SITE_FEED_TAIL_LINES = 500
/** Lines kept per stream; older lines fall off the front. */
export const SITE_FEED_MAX_LINES = 1000
/**
 * How often the file list is read again while the site has files. A file's content address does
 * not expire, but without a stream (poll mode) this read is the only thing that picks up a file
 * someone else added or replaced.
 */
export const SITE_FEED_FILE_REFRESH_MS = 10 * 60_000
/** The wait before retrying a first load that failed; each further retry waits twice as long. */
export const SITE_FEED_RETRY_MS = 2_000
/** The longest wait between first-load retries. */
export const SITE_FEED_RETRY_MAX_MS = 60_000

export type AdhSiteFeedStatus = 'loading' | 'ready' | 'gone' | 'error'

/**
 * A file as the feed holds it: enough to address its bytes, `…/files/<id>/content`, and to say what
 * they are. A file replaced at the same path gets a new `id`.
 */
export interface AdhSiteFeedFile {
  id: string
  contentType: string
  sizeBytes: number
}

/** What `useSiteFeed` returns. */
export interface AdhSiteFeed {
  status: AdhSiteFeedStatus
  site: AdhSiteRecord | null
  /** Each data key's value. */
  data: Record<string, unknown>
  /** Each log stream's lines, oldest first, at most {@link SITE_FEED_MAX_LINES}. */
  logs: Record<string, AdhSiteLogLine[]>
  /** Each file's path → its id, type and size. */
  files: Record<string, AdhSiteFeedFile>
  /** The failure's message when `status` is `error`. */
  error: string | null
  /** Whether the first read of the log tails has finished (or failed): until then `logs` may be
   *  empty only because it has not been read. */
  logsLoaded: boolean
  /** Whether the first read of the file list has finished (or failed). */
  filesLoaded: boolean
}

/**
 * One cached read the feed goes through: `read` answers what the cache holds while it is fresh,
 * joins a read in flight, or reads and keeps the answer; `fetch` always reads anew and keeps it.
 */
export interface SiteFeedCacheSlot<T> {
  read(): Promise<T>
  fetch(): Promise<T>
}

/**
 * The cache a manager's feed reads its site and data through (the toolkit query client, under
 * `adhSitesKeys.site` and `adhSitesKeys.data`), given by `useSiteFeed`. `dataChanged` is told when
 * the stream changed a key, so a cached read of the data is no longer fresh.
 */
export interface SiteFeedCache {
  site: SiteFeedCacheSlot<AdhSiteRecord>
  data: SiteFeedCacheSlot<AdhSiteDataResponse>
  dataChanged(): void
}

const IDLE: AdhSiteFeed = Object.freeze({
  status: 'loading',
  site: null,
  data: Object.freeze({}) as Record<string, unknown>,
  logs: Object.freeze({}) as Record<string, AdhSiteLogLine[]>,
  files: Object.freeze({}) as Record<string, AdhSiteFeedFile>,
  error: null,
  logsLoaded: false,
  filesLoaded: false,
}) as AdhSiteFeed

/**
 * The key a feed is shared under. A visitor's reads differ by whether a token is held (two
 * routes), so that is part of the key; a manager's do not.
 */
export function siteFeedKey(target: AdhSiteTarget, signedIn: boolean): string {
  return target.kind === 'manager'
    ? `manager:${target.ecosystemId}/${target.slug}`
    : `visitor:${target.owner}/${target.slug}:${signedIn ? 'in' : 'anon'}`
}

/** A data change the stream sent while a data read was in flight: it beats the read. */
type DataTouch = { deleted: true } | { deleted: false; value: unknown }

interface SiteFeedEntry {
  target: AdhSiteTarget
  signedIn: boolean
  /** The cache the site and data are read through, for a manager; null reads the network. */
  cache: SiteFeedCache | null
  /** Updated at once; published to `snapshot` after the coalescing window. */
  working: AdhSiteFeed
  snapshot: AdhSiteFeed
  listeners: Set<() => void>
  handle: SseHandle
  timer: ReturnType<typeof setTimeout> | null
  fileTimer: ReturnType<typeof setInterval> | null
  /** A first load in flight; a retry, a poll or a connect does not start a second. */
  loading: boolean
  /** The next retry of a first load that failed, and how many have been made. */
  retryTimer: ReturnType<typeof setTimeout> | null
  retries: number
  /** Set once a first load has succeeded and its tails and file list have been read: there is
   *  something to compare a `ready` against. */
  loaded: boolean
  /** How many `ready`s have arrived: 0 before the first. A count, not a clock, so a read is
   *  ordered against a `ready` exactly, even when both fall in the same millisecond. */
  readies: number
  /** `readies` when the latest data read that answered from the network began, or null when the
   *  data held came from a cached read whose start is unknown. */
  dataSince: number | null
  /** `readies` when the latest file-list read that answered began, or null before one has. */
  filesSince: number | null
  /** A `ready` that arrived before that: caught up to when the first load finishes. */
  pendingReady: AdhSiteStreamReady | null
  /** Set when the last subscriber leaves: late answers are dropped. */
  closed: boolean
  /** Set by a closing event or a 404 on the site itself: the feed stops changing. */
  gone: boolean
  /** Data reads in flight, and the keys the stream changed meanwhile. */
  dataReads: number
  /** The sequence number of the data read that began last: only its answer is written. */
  dataSeq: number
  dataTouched: Map<string, DataTouch>
}

const feeds = new Map<string, SiteFeedEntry>()

function publish(entry: SiteFeedEntry): void {
  if (entry.closed || entry.timer) return
  entry.timer = setTimeout(() => {
    entry.timer = null
    if (entry.closed) return
    entry.snapshot = entry.working
    // Snapshot: a listener may unsubscribe (unmount) while the set is being walked.
    for (const listener of [...entry.listeners]) listener()
  }, SITE_FEED_COALESCE_MS)
}

function update(entry: SiteFeedEntry, change: (s: AdhSiteFeed) => AdhSiteFeed): void {
  if (entry.closed) return
  const next = change(entry.working)
  if (next === entry.working) return
  entry.working = next
  publish(entry)
}

/**
 * Merge `lines` into a stream's held lines: a seq already held is dropped, the result is in seq
 * order, and only the newest {@link SITE_FEED_MAX_LINES} are kept. Returns `logs` itself when
 * nothing is new.
 */
export function mergeSiteLogLines(
  logs: Record<string, AdhSiteLogLine[]>,
  stream: string,
  lines: readonly AdhSiteLogLine[],
): Record<string, AdhSiteLogLine[]> {
  const held = logs[stream] ?? []
  const seen = new Set(held.map((l) => l.seq))
  const fresh: AdhSiteLogLine[] = []
  for (const line of lines) {
    if (seen.has(line.seq)) continue
    seen.add(line.seq)
    fresh.push(line)
  }
  if (fresh.length === 0 && stream in logs) return logs
  const last = held.length > 0 ? held[held.length - 1]!.seq : -Infinity
  // Lines nearly always arrive in order after what is held; sort only when they do not.
  const inOrder = fresh.every((l, i) => l.seq > (i === 0 ? last : fresh[i - 1]!.seq))
  let merged = held.concat(fresh)
  if (!inOrder) merged = merged.sort((a, b) => a.seq - b.seq)
  if (merged.length > SITE_FEED_MAX_LINES) merged = merged.slice(merged.length - SITE_FEED_MAX_LINES)
  return { ...logs, [stream]: merged }
}

const lastSeqOf = (entry: SiteFeedEntry, stream: string): number | undefined => {
  const lines = entry.working.logs[stream]
  return lines && lines.length > 0 ? lines[lines.length - 1]!.seq : undefined
}

const message = (err: unknown): string =>
  err instanceof Error && err.message ? err.message : 'The site could not be loaded.'

/** The site is gone: the feed stops changing, and its stream (or poll) is closed, since nothing
 *  it brings is read any more. A closing event's stream has closed itself; closing again is a
 *  no-op. */
function markGone(entry: SiteFeedEntry): void {
  entry.gone = true
  stopFileRefresh(entry)
  cancelRetry(entry)
  entry.handle.close()
  update(entry, (s) => (s.status === 'gone' ? s : { ...s, status: 'gone' }))
}

// ── Reads ────────────────────────────────────────────────────────────────────

/**
 * The site. `cached` lets the first load take a fresh cached answer (a manager's feed); every
 * other read is anew, and a manager's is written back to the cache.
 */
async function loadSite(entry: SiteFeedEntry, cached = false): Promise<void> {
  const { cache } = entry
  const site = cache
    ? await (cached ? cache.site.read() : cache.site.fetch())
    : await fetchSite(entry.target, entry.signedIn)
  update(entry, (s) =>
    // An older answer racing a newer one never wins.
    s.site && s.site.revision > site.revision ? s : { ...s, site },
  )
}

/** The data. `cached` as {@link loadSite}; a cached answer leaves when it was read unknown. */
async function loadData(entry: SiteFeedEntry, cached = false): Promise<void> {
  entry.dataReads += 1
  const startedAt = entry.readies
  const seq = ++entry.dataSeq
  try {
    const { cache } = entry
    const { data } = cache
      ? await (cached ? cache.data.read() : cache.data.fetch())
      : await fetchSiteData(entry.target, entry.signedIn)
    // The read that began last wins: once a newer one has started, this answer may be older than
    // what it will bring, and the data carries no revision to tell. It is dropped, and the newer
    // read writes. (A newer read that then fails leaves the held data; the next poll, ready or
    // resync reads again.)
    if (seq !== entry.dataSeq) return
    entry.dataSince = cache && cached ? null : startedAt
    const merged: Record<string, unknown> = { ...data }
    for (const [key, touch] of entry.dataTouched) {
      if (touch.deleted) delete merged[key]
      else merged[key] = touch.value
    }
    update(entry, (s) => ({ ...s, data: merged }))
  } finally {
    entry.dataReads -= 1
    if (entry.dataReads === 0) entry.dataTouched.clear()
  }
}

/**
 * One stream's lines: after `after` when given, else its newest {@link SITE_FEED_TAIL_LINES}.
 * A 404 means the stream is gone, not the site: the stream is dropped.
 */
async function loadTail(entry: SiteFeedEntry, stream: string, after?: number): Promise<void> {
  let lines: AdhSiteLogLine[]
  try {
    lines = await fetchSiteLogLines(
      entry.target,
      stream,
      after === undefined ? { limit: SITE_FEED_TAIL_LINES } : { after, limit: SITE_FEED_MAX_LINES },
      entry.signedIn,
    )
  } catch (err) {
    if (!isNotFound(err)) throw err
    update(entry, (s) => {
      if (!(stream in s.logs)) return s
      const logs = { ...s.logs }
      delete logs[stream]
      return { ...s, logs }
    })
    return
  }
  update(entry, (s) => {
    const logs = mergeSiteLogLines(s.logs, stream, lines)
    return logs === s.logs ? s : { ...s, logs }
  })
}

/**
 * Every stream's lines. `fromLastSeq` asks each held stream only for what follows its last seq
 * (a poll); otherwise each stream's tail is read again (the first load, a resync).
 */
async function loadLogs(entry: SiteFeedEntry, fromLastSeq: boolean): Promise<void> {
  const streams = await fetchSiteLogStreams(entry.target, entry.signedIn)
  await Promise.all(
    streams.map((s) =>
      loadTail(entry, s.stream, fromLastSeq ? lastSeqOf(entry, s.stream) : undefined),
    ),
  )
}

/** The file list. A 404 means no files, not no site: the list is emptied. */
async function loadFiles(entry: SiteFeedEntry): Promise<void> {
  const startedAt = entry.readies
  let files: Awaited<ReturnType<typeof fetchSiteFiles>>
  try {
    files = await fetchSiteFiles(entry.target, entry.signedIn)
  } catch (err) {
    if (!isNotFound(err)) throw err
    files = []
  }
  if (entry.closed) return
  entry.filesSince = startedAt
  const map: Record<string, AdhSiteFeedFile> = {}
  for (const f of files) map[f.path] = { id: f.id, contentType: f.contentType, sizeBytes: f.sizeBytes }
  update(entry, (s) => ({ ...s, files: map }))
  if (files.length > 0) startFileRefresh(entry)
  else stopFileRefresh(entry)
}

function startFileRefresh(entry: SiteFeedEntry): void {
  if (entry.fileTimer || entry.closed || entry.gone) return
  entry.fileTimer = setInterval(() => {
    loadFiles(entry).catch(() => {})
  }, SITE_FEED_FILE_REFRESH_MS)
}

function stopFileRefresh(entry: SiteFeedEntry): void {
  if (!entry.fileTimer) return
  clearInterval(entry.fileTimer)
  entry.fileTimer = null
}

/** A refetch of the site the stream or a poll asked for. A 404 means the site is gone; other
 *  failures wait for the next event or poll. */
function refreshSite(entry: SiteFeedEntry): void {
  loadSite(entry).catch((err) => {
    if (isNotFound(err)) markGone(entry)
  })
}

/** Any other refetch. Only the site's own read decides the site is gone, so a 404 here asks it;
 *  other failures wait for the next event or poll. */
function refresh(entry: SiteFeedEntry, read: Promise<void>): void {
  read.catch((err) => {
    if (isNotFound(err) && !entry.closed && !entry.gone) refreshSite(entry)
  })
}

function scheduleRetry(entry: SiteFeedEntry): void {
  if (entry.retryTimer || entry.closed || entry.gone) return
  const delay = Math.min(SITE_FEED_RETRY_MS * 2 ** entry.retries, SITE_FEED_RETRY_MAX_MS)
  entry.retries += 1
  entry.retryTimer = setTimeout(() => {
    entry.retryTimer = null
    void firstLoad(entry)
  }, delay)
}

function cancelRetry(entry: SiteFeedEntry): void {
  if (!entry.retryTimer) return
  clearTimeout(entry.retryTimer)
  entry.retryTimer = null
}

/**
 * The log tails and the file list, after the first paint. A failure is not the site's: each is
 * marked loaded all the same, and the stream's ready, a resync or a poll fills it in.
 */
async function loadRest(entry: SiteFeedEntry): Promise<void> {
  await Promise.all([
    loadLogs(entry, false)
      .catch(() => {})
      .finally(() => update(entry, (s) => (s.logsLoaded ? s : { ...s, logsLoaded: true }))),
    // A file list that fails to load is not a site that failed to load: no files.
    loadFiles(entry)
      .catch(() => {})
      .finally(() => update(entry, (s) => (s.filesLoaded ? s : { ...s, filesLoaded: true }))),
  ])
}

/**
 * Load the site and its data, and paint: the feed is `ready` once both are in. The tails and the
 * file list follow ({@link loadRest}), and a `ready` that came meanwhile is caught up to after
 * them. Run once when the feed opens, and again after it failed until it succeeds.
 */
async function firstLoad(entry: SiteFeedEntry): Promise<void> {
  if (entry.loading || entry.closed || entry.gone) return
  entry.loading = true
  cancelRetry(entry)
  try {
    await Promise.all([
      // Only the site's own 404 means the site is gone.
      loadSite(entry, true).catch((err) => {
        if (isNotFound(err)) markGone(entry)
        throw err
      }),
      loadData(entry, true),
    ])
    entry.retries = 0
    update(entry, (s) =>
      s.status === 'loading' || s.status === 'error' ? { ...s, status: 'ready', error: null } : s,
    )
  } catch (err) {
    // A 404 from any other read (the data, the stream list) is a failure to retry.
    if (!entry.gone) {
      update(entry, (s) =>
        s.status === 'gone' ? s : { ...s, status: 'error', error: message(err) },
      )
      scheduleRetry(entry)
    }
    return
  } finally {
    entry.loading = false
  }
  await loadRest(entry)
  if (entry.closed || entry.gone) return
  entry.loaded = true
  const pending = entry.pendingReady
  entry.pendingReady = null
  if (pending) catchUp(entry, pending)
}

// ── The stream ───────────────────────────────────────────────────────────────

/**
 * Catch up to the cursors a stream starts from. Anything past what the feed holds is fetched, so
 * a change that landed between the reads and the subscribe is not lost: the site when its
 * revision moved, each held stream after its last seq, and each stream the feed holds no lines
 * of (one created after the first load listed them) from its tail; a site whose revision matches
 * and a stream whose last seq matches are not read. The data and the file list carry no cursor:
 * they are read again unless the read the feed holds began after this `ready` arrived, when the
 * stream was already listening, so no change can have fallen between the two. A reconnect the
 * browser makes on its own calls no poll and brings a new `ready`, so it always reads them again.
 */
function catchUp(entry: SiteFeedEntry, ready: AdhSiteStreamReady): void {
  if (entry.closed || entry.gone) return
  const held = entry.working.site
  if (!held || (ready.site && ready.site.revision !== held.revision)) refreshSite(entry)
  for (const s of ready.streams ?? []) {
    const last = lastSeqOf(entry, s.stream)
    if (last === undefined) {
      if (s.lastSeq > 0) refresh(entry, loadTail(entry, s.stream))
    } else if (s.lastSeq > last) {
      refresh(entry, loadTail(entry, s.stream, last))
    }
  }
  // Held only when the read began after the latest `ready` arrived: no later `ready` has come
  // since it started. A read that began before it, even in the same millisecond, is not held.
  const heldSince = (since: number | null): boolean =>
    since !== null && entry.readies > 0 && since === entry.readies
  if (!heldSince(entry.dataSince)) refresh(entry, loadData(entry))
  if (!heldSince(entry.filesSince)) refresh(entry, loadFiles(entry))
}

function parse<T>(raw: string): T | null {
  try {
    return JSON.parse(raw) as T
  } catch {
    return null
  }
}

function onStreamEvent(entry: SiteFeedEntry, raw: string, event: string): void {
  if (entry.closed || entry.gone) return
  switch (event) {
    case 'ready': {
      // The cursors the stream starts from. It usually arrives before the first load returns,
      // when there is nothing yet to compare them against: it is kept and caught up to then.
      const ready = parse<AdhSiteStreamReady>(raw)
      if (!ready) return
      entry.readies += 1
      // A first load that failed is retried now rather than at its next backoff.
      if (entry.working.status === 'error') void firstLoad(entry)
      if (entry.loaded) catchUp(entry, ready)
      else entry.pendingReady = ready
      return
    }
    case 'data': {
      const change = parse<AdhSiteStreamData>(raw)
      if (!change || typeof change.key !== 'string') return
      const { key } = change
      entry.cache?.dataChanged()
      if (change.deleted) {
        if (entry.dataReads > 0) entry.dataTouched.set(key, { deleted: true })
        update(entry, (s) => {
          if (!(key in s.data)) return s
          const data = { ...s.data }
          delete data[key]
          return { ...s, data }
        })
      } else {
        const { value } = change
        if (entry.dataReads > 0) entry.dataTouched.set(key, { deleted: false, value })
        update(entry, (s) => ({ ...s, data: { ...s.data, [key]: value } }))
      }
      return
    }
    case 'log': {
      const log = parse<AdhSiteStreamLog>(raw)
      if (!log || typeof log.stream !== 'string' || !Array.isArray(log.lines)) return
      update(entry, (s) => {
        const logs = mergeSiteLogLines(s.logs, log.stream, log.lines)
        return logs === s.logs ? s : { ...s, logs }
      })
      return
    }
    case 'file':
      refresh(entry, loadFiles(entry))
      return
    case 'site': {
      const head = parse<AdhSiteStreamSite>(raw)
      if (!head) return
      const held = entry.working.site
      if (held && held.state !== head.state && held.revision === head.revision) {
        update(entry, (s) => (s.site ? { ...s, site: { ...s.site, state: head.state } } : s))
      }
      if (!held || head.revision !== held.revision) refreshSite(entry)
      return
    }
    case 'resync':
      refresh(entry, loadData(entry))
      refresh(entry, loadLogs(entry, false))
      repairFiles(entry)
      return
    case 'deleted':
    case 'unavailable':
      // `connectSse` closes the stream itself (`closeOn`).
      markGone(entry)
      return
  }
}

/**
 * Read the file list again when no read of it has answered yet (the first load's failed). Once one
 * has, the file timer and `file` events keep it current; until then nothing else would, on a feed
 * with no stream to bring a `ready`.
 */
function repairFiles(entry: SiteFeedEntry): void {
  if (entry.filesSince === null) refresh(entry, loadFiles(entry))
}

function onPoll(entry: SiteFeedEntry): void {
  if (entry.closed || entry.gone) return
  // A first load that failed reads everything again; a poll would leave `error` showing.
  if (entry.working.status === 'error') {
    void firstLoad(entry)
    return
  }
  refreshSite(entry)
  refresh(entry, loadData(entry))
  refresh(entry, loadLogs(entry, true))
  repairFiles(entry)
}

// ── Subscribing ──────────────────────────────────────────────────────────────

/**
 * Subscribe to a site's feed. `onChange` is called after each coalesced change; read the state
 * with {@link readSiteFeed}. Returns the unsubscribe; the last one closes the feed.
 */
export function subscribeToSiteFeed(
  target: AdhSiteTarget,
  onChange: () => void,
  signedIn: boolean = isSiteReaderSignedIn(),
  cache: SiteFeedCache | null = null,
): () => void {
  const key = siteFeedKey(target, signedIn)
  let entry = feeds.get(key)
  if (!entry) {
    const created: SiteFeedEntry = {
      target,
      signedIn,
      // Only a manager's reads are the cache's: a visitor's go through other routes.
      cache: target.kind === 'manager' ? cache : null,
      working: IDLE,
      snapshot: IDLE,
      listeners: new Set(),
      // Assigned below, once the entry is registered: `connectSse` may call back at once.
      handle: { close() {} },
      timer: null,
      fileTimer: null,
      loading: false,
      retryTimer: null,
      retries: 0,
      loaded: false,
      readies: 0,
      dataSince: null,
      filesSince: null,
      pendingReady: null,
      closed: false,
      gone: false,
      dataReads: 0,
      dataSeq: 0,
      dataTouched: new Map(),
    }
    feeds.set(key, created)
    void firstLoad(created)
    created.handle = connectSse({
      url: `${siteBasePath(target, signedIn)}/stream`,
      event: ADH_SITE_STREAM_EVENTS,
      closeOn: ADH_SITE_STREAM_CLOSING_EVENTS,
      anonymous: !siteReadIsAuthed(target, signedIn),
      onEvent: (raw, event) => onStreamEvent(created, raw, event),
      onPoll: () => onPoll(created),
    })
    entry = created
  }
  entry.listeners.add(onChange)

  return () => {
    const current = feeds.get(key)
    if (!current) return
    current.listeners.delete(onChange)
    if (current.listeners.size > 0) return
    current.closed = true
    if (current.timer) clearTimeout(current.timer)
    current.timer = null
    stopFileRefresh(current)
    cancelRetry(current)
    current.handle.close()
    feeds.delete(key)
  }
}

/** The published state of the feed under `key`, or the loading state when there is none. */
export function readSiteFeed(key: string): AdhSiteFeed {
  return feeds.get(key)?.snapshot ?? IDLE
}

/**
 * A site's live feed. A null target reads nothing and stays `loading`, so a component can call
 * this before it knows which site it shows. A manager's feed reads the site and data through the
 * toolkit query cache, under the keys `useManagedSite` and the Data topic read.
 */
export function useSiteFeed(target: AdhSiteTarget | null): AdhSiteFeed {
  const signedIn = target ? isSiteReaderSignedIn() : false
  const key = target ? siteFeedKey(target, signedIn) : null
  const client = useToolkitQueryClient()
  const tenant = useTenantId()
  // The target is read through a ref, so a caller that builds a new object each render keeps
  // one subscription: the key is what names the feed.
  const targetRef = useRef(target)
  targetRef.current = target

  const subscribe = useCallback(
    (onChange: () => void) => {
      const current = targetRef.current
      if (!key || !current) return () => {}
      const cache = current.kind === 'manager' ? managedSiteFeedCache(client, tenant, current) : null
      return subscribeToSiteFeed(current, onChange, signedIn, cache)
    },
    [key, signedIn, client, tenant],
  )
  const getSnapshot = useCallback(() => (key ? readSiteFeed(key) : IDLE), [key])
  return useSyncExternalStore(subscribe, getSnapshot, () => IDLE)
}
