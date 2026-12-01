// The anonymous stream: a public site's visitor stream serves anyone, so `connectSse` must open it
// with no token on the URL and never ask for one. Reading the token at all would be wrong twice:
// a held token would ride a public URL (and its logs) for no reason, and a missing one would park
// the stream in polling waiting for a login that is never coming.
import { afterEach, beforeEach, describe, expect, it, vi } from 'vitest'

const token = vi.hoisted(() => ({ read: vi.fn(() => 'tok') }))
vi.mock('@adh-sdk/auth/client', async (importOriginal) => ({
  ...(await importOriginal<typeof import('@adh-sdk/auth/client')>()),
  readAccessToken: token.read,
}))

import { connectSse } from '../index'

const sources: FakeEventSource[] = []

class FakeEventSource {
  static readonly CONNECTING = 0
  static readonly OPEN = 1
  static readonly CLOSED = 2

  readyState = FakeEventSource.OPEN
  onerror: (() => void) | null = null
  closed = false

  constructor(readonly url: string) {
    sources.push(this)
  }

  addEventListener(): void {}
  removeEventListener(): void {}

  close(): void {
    this.closed = true
    this.readyState = FakeEventSource.CLOSED
  }
}

const newest = () => sources[sources.length - 1]!

beforeEach(() => {
  sources.length = 0
  token.read.mockClear()
  token.read.mockReturnValue('tok')
  vi.stubGlobal('EventSource', FakeEventSource)
})

afterEach(() => {
  vi.useRealTimers()
  vi.unstubAllGlobals()
  vi.restoreAllMocks()
})

describe('connectSse — anonymous', () => {
  it('opens the stream with no access_token, even when a token is held', () => {
    const handle = connectSse({
      url: '/api/public/sites/acme/status/stream',
      event: ['ready', 'data'],
      onEvent: vi.fn(),
      onPoll: vi.fn(),
      anonymous: true,
    })
    expect(sources).toHaveLength(1)
    expect(newest().url).toBe('/api/public/sites/acme/status/stream')
    expect(newest().url).not.toContain('access_token')
    handle.close()
  })

  it('never reads the token', () => {
    const handle = connectSse({
      url: '/api/public/sites/acme/status/stream',
      event: 'ready',
      onEvent: vi.fn(),
      onPoll: vi.fn(),
      anonymous: true,
    })
    expect(token.read).not.toHaveBeenCalled()
    handle.close()
  })

  it('opens at once when no token is held, rather than polling for one', () => {
    token.read.mockReturnValue('')
    const onPoll = vi.fn()
    const handle = connectSse({
      url: '/api/public/sites/acme/status/stream',
      event: 'ready',
      onEvent: vi.fn(),
      onPoll,
      anonymous: true,
    })
    expect(sources).toHaveLength(1)
    expect(onPoll).not.toHaveBeenCalled()
    handle.close()
  })

  it('polls after a hard close, and a poll tick reopens the stream without a token', () => {
    vi.useFakeTimers()
    const onPoll = vi.fn()
    const handle = connectSse({
      url: '/api/public/sites/acme/status/stream',
      event: 'ready',
      onEvent: vi.fn(),
      onPoll,
      anonymous: true,
      pollIntervalMs: 1000,
    })
    const first = newest()
    first.readyState = FakeEventSource.CLOSED
    first.onerror?.()
    vi.advanceTimersByTime(1000)
    expect(onPoll).toHaveBeenCalledTimes(1)
    expect(sources).toHaveLength(2)
    expect(newest().url).not.toContain('access_token')
    expect(token.read).not.toHaveBeenCalled()
    handle.close()
  })

  it('without the option, still appends the token', () => {
    const handle = connectSse({
      url: '/api/sites/acme/status/stream',
      event: 'ready',
      onEvent: vi.fn(),
      onPoll: vi.fn(),
    })
    expect(newest().url).toBe('/api/sites/acme/status/stream?access_token=tok')
    handle.close()
  })
})
