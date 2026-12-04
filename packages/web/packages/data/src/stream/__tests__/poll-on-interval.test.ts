// `pollOnInterval: false`: the interval tick only retries opening the stream, and window
// focus is the one thing that still calls `onPoll`. The default (unset) is today's behaviour.
import { afterEach, beforeEach, describe, expect, it, vi } from 'vitest'

const token = vi.hoisted(() => ({
  read: vi.fn(() => 'tok'),
  refresh: vi.fn(async (): Promise<string | null> => null),
}))
vi.mock('@adh-sdk/auth/client', async (importOriginal) => ({
  ...(await importOriginal<typeof import('@adh-sdk/auth/client')>()),
  readAccessToken: token.read,
  refreshAccessToken: token.refresh,
}))

/** A JWT-shaped token whose `exp` is `expSeconds` (unsigned: only the expiry is read). */
const jwt = (expSeconds: number, tag = 'a') =>
  `h.${btoa(JSON.stringify({ exp: expSeconds, tag })).replace(/=+$/, '')}.s`

import { connectSse } from '../index'

const sources: FakeEventSource[] = []

class FakeEventSource {
  static readonly CONNECTING = 0
  static readonly OPEN = 1
  static readonly CLOSED = 2

  readyState = FakeEventSource.OPEN
  onerror: (() => void) | null = null

  constructor(readonly url: string) {
    sources.push(this)
  }

  addEventListener(): void {}
  removeEventListener(): void {}

  close(): void {
    this.readyState = FakeEventSource.CLOSED
  }
}

beforeEach(() => {
  sources.length = 0
  token.read.mockReturnValue('')
  token.refresh.mockReset()
  token.refresh.mockResolvedValue(null)
  vi.useFakeTimers()
  vi.stubGlobal('EventSource', FakeEventSource)
})

afterEach(() => {
  vi.useRealTimers()
  vi.unstubAllGlobals()
  vi.restoreAllMocks()
})

const open = (extra: { pollOnInterval?: boolean }, onPoll = vi.fn()) =>
  connectSse({
    url: '/api/x/stream',
    event: 'ping',
    onEvent: vi.fn(),
    onPoll,
    pollIntervalMs: 1000,
    ...extra,
  })

describe('connectSse — pollOnInterval', () => {
  it('defaults to polling on every interval tick', () => {
    const onPoll = vi.fn()
    const handle = open({}, onPoll)
    vi.advanceTimersByTime(2000)
    expect(onPoll).toHaveBeenCalledTimes(2)
    handle.close()
  })

  it('false: the tick does not call onPoll', () => {
    const onPoll = vi.fn()
    const handle = open({ pollOnInterval: false }, onPoll)
    vi.advanceTimersByTime(3000)
    expect(onPoll).not.toHaveBeenCalled()
    handle.close()
  })

  it('false: the tick still retries SSE, and a successful open stops the timer', () => {
    const onPoll = vi.fn()
    const handle = open({ pollOnInterval: false }, onPoll)
    expect(sources).toHaveLength(0)
    token.read.mockReturnValue('tok')
    vi.advanceTimersByTime(1000)
    expect(sources).toHaveLength(1)
    vi.advanceTimersByTime(5000)
    expect(sources).toHaveLength(1)
    expect(onPoll).not.toHaveBeenCalled()
    handle.close()
  })

  it('false: window focus still calls onPoll', () => {
    const onPoll = vi.fn()
    const handle = open({ pollOnInterval: false }, onPoll)
    window.dispatchEvent(new Event('focus'))
    expect(onPoll).toHaveBeenCalledTimes(1)
    handle.close()
  })

  it('false: an expired token is refreshed before the stream is retried', async () => {
    const now = Math.floor(Date.now() / 1000)
    const expired = jwt(now - 60, 'old')
    const fresh = jwt(now + 3600, 'new')
    token.read.mockReturnValue(expired)
    const handle = open({ pollOnInterval: false })
    // The first open uses the stored (expired) token; the server refuses it and the stream closes.
    expect(sources).toHaveLength(1)
    sources[0]!.readyState = FakeEventSource.CLOSED
    sources[0]!.onerror?.()

    token.refresh.mockImplementation(async () => {
      token.read.mockReturnValue(fresh)
      return fresh
    })
    await vi.advanceTimersByTimeAsync(1000)
    expect(token.refresh).toHaveBeenCalledTimes(1)
    expect(sources).toHaveLength(2)
    expect(sources[1]!.url).toContain(`access_token=${encodeURIComponent(fresh)}`)
    handle.close()
  })

  it('false: an unexpired token is retried without a refresh', async () => {
    token.read.mockReturnValue(jwt(Math.floor(Date.now() / 1000) + 3600))
    const handle = open({ pollOnInterval: false })
    sources[0]!.readyState = FakeEventSource.CLOSED
    sources[0]!.onerror?.()
    await vi.advanceTimersByTimeAsync(1000)
    expect(token.refresh).not.toHaveBeenCalled()
    expect(sources).toHaveLength(2)
    handle.close()
  })

  it('onDisconnect runs on a transient error and on a close into the fallback', () => {
    token.read.mockReturnValue('tok')
    const onDisconnect = vi.fn()
    const handle = connectSse({
      url: '/api/x/stream',
      event: 'ping',
      onEvent: vi.fn(),
      onPoll: vi.fn(),
      onDisconnect,
    })
    sources[0]!.readyState = FakeEventSource.CONNECTING
    sources[0]!.onerror?.()
    expect(onDisconnect).toHaveBeenCalledTimes(1)
    sources[0]!.readyState = FakeEventSource.CLOSED
    sources[0]!.onerror?.()
    expect(onDisconnect).toHaveBeenCalledTimes(2)
    handle.close()
  })

  it('default: the tick never refreshes (the poll does that through authedJson)', async () => {
    token.read.mockReturnValue(jwt(Math.floor(Date.now() / 1000) - 60))
    const handle = open({})
    sources[0]!.readyState = FakeEventSource.CLOSED
    sources[0]!.onerror?.()
    await vi.advanceTimersByTimeAsync(1000)
    expect(token.refresh).not.toHaveBeenCalled()
    handle.close()
  })
})
