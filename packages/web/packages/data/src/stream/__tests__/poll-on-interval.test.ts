// `pollOnInterval: false`: the interval tick only retries opening the stream, and window
// focus is the one thing that still calls `onPoll`. The default (unset) is today's behaviour.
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
})
