// @vitest-environment jsdom
import { afterEach, beforeEach, describe, expect, it, vi } from 'vitest'
import { configureAuth } from '../config'
import { setAuthErrorReporter } from '../report'
import { configureSessionCookieSync } from '../session-cookie-sync'
import { clearTokens, setAccessTokenSource, writeTokens } from '../tokens'

const PATH = '/api/hub-session'
const MARKER = 'test_tokens:cookie-exp'

const b64url = (json: string) =>
  btoa(json).replace(/\+/g, '-').replace(/\//g, '_').replace(/=+$/, '')
const jwt = (claims: object) => `h.${b64url(JSON.stringify(claims))}.s`
const signIn = (exp: number, sub = 'u1') => writeTokens({ accessToken: jwt({ sub, exp }), refreshToken: '' })

/** What the hub's route answers when it set the cookie: 204 with the outcome header. */
const setAnswer = () => new Response(null, { status: 204, headers: { 'X-Hub-Session': 'set' } })

/** Let the deferred start sync, the fetch promise and its `.finally` all settle. */
const flush = async () => {
  for (let i = 0; i < 10; i += 1) await Promise.resolve()
}

let fetchMock: ReturnType<typeof vi.fn>
let stop: () => void = () => {}

beforeEach(() => {
  localStorage.clear()
  configureAuth({ storageKey: 'test_tokens' })
  fetchMock = vi.fn(async () => setAnswer())
  vi.stubGlobal('fetch', fetchMock)
  vi.spyOn(console, 'error').mockImplementation(() => {})
})

afterEach(() => {
  stop()
  setAccessTokenSource(null)
  setAuthErrorReporter(null)
  vi.unstubAllGlobals()
  vi.restoreAllMocks()
  localStorage.clear()
})

const methods = () => fetchMock.mock.calls.map(([, init]) => (init as RequestInit).method)

describe('configureSessionCookieSync', () => {
  it('POSTs the token with its Bearer on sign-in, and stores its exp', async () => {
    stop = configureSessionCookieSync({ path: PATH })
    await flush()
    expect(fetchMock).not.toHaveBeenCalled() // signed out, no marker: nothing at start
    signIn(2000)
    await flush()
    expect(fetchMock).toHaveBeenCalledTimes(1)
    const [url, init] = fetchMock.mock.calls[0] as [string, RequestInit]
    expect(url).toBe(PATH)
    expect(init.method).toBe('POST')
    expect(init.credentials).toBe('same-origin')
    expect((init.headers as Record<string, string>).Authorization).toBe(`Bearer ${jwt({ sub: 'u1', exp: 2000 })}`)
    expect(localStorage.getItem(MARKER)).toBe('2000')
  })

  it('sends nothing on a refresh that keeps the same exp', async () => {
    stop = configureSessionCookieSync({ path: PATH })
    signIn(2000)
    await flush()
    signIn(2000)
    await flush()
    expect(methods()).toEqual(['POST'])
  })

  it('POSTs again on a new exp', async () => {
    stop = configureSessionCookieSync({ path: PATH })
    signIn(2000)
    await flush()
    signIn(5600)
    await flush()
    expect(methods()).toEqual(['POST', 'POST'])
    expect(localStorage.getItem(MARKER)).toBe('5600')
  })

  it('DELETEs with keepalive on clearTokens, and drops the marker', async () => {
    stop = configureSessionCookieSync({ path: PATH })
    signIn(2000)
    await flush()
    clearTokens()
    await flush()
    expect(methods()).toEqual(['POST', 'DELETE'])
    const [, init] = fetchMock.mock.calls[1] as [string, RequestInit]
    expect(init.keepalive).toBe(true)
    expect(init.credentials).toBe('same-origin')
    expect(localStorage.getItem(MARKER)).toBeNull()
  })

  it('keeps a failed DELETE pending and sends it again at the next start', async () => {
    const reporter = vi.fn()
    setAuthErrorReporter(reporter)
    stop = configureSessionCookieSync({ path: PATH })
    signIn(2000)
    await flush()
    fetchMock.mockImplementationOnce(async () => new Response(null, { status: 503 }))
    clearTokens()
    await flush()
    expect(methods()).toEqual(['POST', 'DELETE'])
    expect(reporter).toHaveBeenCalledTimes(1)
    expect(localStorage.getItem(MARKER)).toBe('clear-pending')
    // The next page load: a fresh start with no token retries the DELETE, and only its success
    // drops the mark.
    stop()
    stop = configureSessionCookieSync({ path: PATH })
    await flush()
    expect(methods()).toEqual(['POST', 'DELETE', 'DELETE'])
    expect(localStorage.getItem(MARKER)).toBeNull()
  })

  it('keeps the DELETE pending when the request never answers (a network error)', async () => {
    setAuthErrorReporter(vi.fn())
    stop = configureSessionCookieSync({ path: PATH })
    signIn(2000)
    await flush()
    fetchMock.mockImplementationOnce(async () => {
      throw new TypeError('Failed to fetch')
    })
    clearTokens()
    await flush()
    expect(localStorage.getItem(MARKER)).toBe('clear-pending')
  })

  it('POSTs over a pending DELETE when a token is present at start', async () => {
    localStorage.setItem(MARKER, 'clear-pending')
    signIn(2000)
    stop = configureSessionCookieSync({ path: PATH })
    await flush()
    expect(methods()).toEqual(['POST'])
    expect(localStorage.getItem(MARKER)).toBe('2000')
  })

  it('is skipped under an AccessTokenSource', async () => {
    setAccessTokenSource({ read: () => jwt({ sub: 'admin', exp: 9000 }), refresh: async () => null })
    stop = configureSessionCookieSync({ path: PATH })
    await flush()
    signIn(2000)
    await flush()
    clearTokens()
    await flush()
    expect(fetchMock).not.toHaveBeenCalled()
  })

  it('lets only the newest outcome write the marker', async () => {
    let releaseFirst: (r: Response) => void = () => {}
    fetchMock.mockImplementationOnce(
      () => new Promise<Response>((resolve) => {
        releaseFirst = resolve
      }),
    )
    stop = configureSessionCookieSync({ path: PATH })
    signIn(2000)
    await flush()
    signIn(5600) // lands while the first POST is in flight
    await flush()
    expect(fetchMock).toHaveBeenCalledTimes(1) // single flight
    releaseFirst(setAnswer())
    await flush()
    expect(methods()).toEqual(['POST', 'POST'])
    const [, second] = fetchMock.mock.calls[1] as [string, RequestInit]
    expect((second.headers as Record<string, string>).Authorization).toContain(b64url(JSON.stringify({ sub: 'u1', exp: 5600 })))
    expect(localStorage.getItem(MARKER)).toBe('5600')
  })

  it('records the exp when a refresh that keeps it lands mid-flight, and POSTs once', async () => {
    let releaseFirst: (r: Response) => void = () => {}
    fetchMock.mockImplementationOnce(
      () => new Promise<Response>((resolve) => {
        releaseFirst = resolve
      }),
    )
    stop = configureSessionCookieSync({ path: PATH })
    signIn(2000)
    await flush()
    signIn(2000) // a refresh with the same exp, while the POST is in flight
    await flush()
    expect(fetchMock).toHaveBeenCalledTimes(1)
    releaseFirst(setAnswer())
    await flush()
    expect(methods()).toEqual(['POST'])
    expect(localStorage.getItem(MARKER)).toBe('2000')
  })

  it('syncs once at start when the marker is missing', async () => {
    signIn(2000) // signed in before the sync existed
    stop = configureSessionCookieSync({ path: PATH })
    await flush()
    expect(methods()).toEqual(['POST'])
    expect(localStorage.getItem(MARKER)).toBe('2000')
  })

  it('POSTs at start even when the marker already names this token (a cookie the user cleared)', async () => {
    signIn(2000)
    localStorage.setItem(MARKER, '2000')
    stop = configureSessionCookieSync({ path: PATH })
    await flush()
    expect(methods()).toEqual(['POST'])
    expect(localStorage.getItem(MARKER)).toBe('2000')
  })

  it('records the exp only when the route confirms it set the cookie', async () => {
    const reporter = vi.fn()
    setAuthErrorReporter(reporter)
    // The route declined (the token was inside the skew) and said so: nothing recorded, nothing reported.
    fetchMock.mockImplementationOnce(async () => new Response(null, { status: 204, headers: { 'X-Hub-Session': 'cleared' } }))
    stop = configureSessionCookieSync({ path: PATH })
    signIn(2000)
    await flush()
    expect(localStorage.getItem(MARKER)).toBeNull()
    expect(reporter).not.toHaveBeenCalled()
    // A 2xx with no outcome header does not meet the contract: reported, nothing recorded.
    fetchMock.mockImplementationOnce(async () => new Response(null, { status: 204 }))
    signIn(5600)
    await flush()
    expect(localStorage.getItem(MARKER)).toBeNull()
    expect(reporter).toHaveBeenCalledTimes(1)
    // So a refresh with the same exp still sends it, and the confirmed answer records it.
    signIn(5600)
    await flush()
    expect(methods()).toEqual(['POST', 'POST', 'POST'])
    expect(localStorage.getItem(MARKER)).toBe('5600')
  })

  it('clears at start when a marker outlived the session', async () => {
    localStorage.setItem(MARKER, '2000')
    stop = configureSessionCookieSync({ path: PATH })
    await flush()
    expect(methods()).toEqual(['DELETE'])
    expect(localStorage.getItem(MARKER)).toBeNull()
  })

  it('is idempotent for the same path', async () => {
    stop = configureSessionCookieSync({ path: PATH })
    configureSessionCookieSync({ path: PATH })
    await flush()
    signIn(2000)
    await flush()
    expect(methods()).toEqual(['POST'])
  })

  it('labels a failure with the trigger that asked for the sync, not the rules it ran under', async () => {
    const reporter = vi.fn()
    setAuthErrorReporter(reporter)
    // A sign-in runs the first sync (under the start rules), but it was a session change.
    fetchMock.mockImplementationOnce(async () => new Response(null, { status: 502 }))
    stop = configureSessionCookieSync({ path: PATH })
    signIn(2000)
    await flush()
    expect(reporter).toHaveBeenCalledTimes(1)
    expect(reporter.mock.calls[0][1]).toEqual({ where: 'session-cookie-sync', trigger: 'change' })
    // A page load with a token: the start trigger.
    stop()
    fetchMock.mockImplementationOnce(async () => new Response(null, { status: 502 }))
    stop = configureSessionCookieSync({ path: PATH })
    await flush()
    expect(reporter).toHaveBeenCalledTimes(2)
    expect(reporter.mock.calls[1][1]).toEqual({ where: 'session-cookie-sync', trigger: 'start' })
  })

  it('labels a re-run with every kind of trigger that waited for it', async () => {
    const reporter = vi.fn()
    setAuthErrorReporter(reporter)
    let releaseFirst: (r: Response) => void = () => {}
    fetchMock.mockImplementationOnce(
      () => new Promise<Response>((resolve) => {
        releaseFirst = resolve
      }),
    )
    signIn(2000)
    stop = configureSessionCookieSync({ path: PATH })
    await flush() // the start sync's POST is in flight
    // A reconfigure's start, then a session change, both wait behind it.
    stop = configureSessionCookieSync({ path: '/api/other-session' })
    await flush()
    signIn(5600)
    await flush()
    expect(fetchMock).toHaveBeenCalledTimes(1)
    fetchMock.mockImplementationOnce(async () => new Response(null, { status: 504 }))
    releaseFirst(setAnswer())
    await flush()
    expect(fetchMock).toHaveBeenCalledTimes(2)
    expect(reporter).toHaveBeenCalledTimes(1)
    expect(reporter.mock.calls[0][1]).toEqual({ where: 'session-cookie-sync', trigger: 'start+change' })
  })

  it('reports a failure, does not throw, and leaves the marker for the next change', async () => {
    const reporter = vi.fn()
    setAuthErrorReporter(reporter)
    fetchMock.mockImplementationOnce(async () => new Response(null, { status: 500 }))
    stop = configureSessionCookieSync({ path: PATH })
    expect(() => signIn(2000)).not.toThrow()
    await flush()
    expect(reporter).toHaveBeenCalledTimes(1)
    expect(localStorage.getItem(MARKER)).toBeNull()
    // A network error is reported the same way. Its message is this test's own: the reporter
    // drops a repeat of the same message and context for a minute, across tests, and the
    // network-error test above already reported a bare 'Failed to fetch' from a change sync.
    fetchMock.mockImplementationOnce(async () => {
      throw new TypeError('Failed to fetch (sign-in POST)')
    })
    signIn(5600)
    await flush()
    expect(reporter).toHaveBeenCalledTimes(2)
    // No retry loop: two changes, two requests.
    expect(fetchMock).toHaveBeenCalledTimes(2)
  })
})
