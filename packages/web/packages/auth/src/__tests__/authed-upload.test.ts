// authedUpload (adh-sites-storage phase 7, case 7.1.3): one XHR PUT through `apiUrl` with the
// bearer and the body's content type; on a 401 one refresh and one retry, and a second 401 surfaces
// as AuthHttpError; a non-ok answer is an AuthHttpError carrying the backend's code; progress and
// abort as the old presigned PUT had them. XMLHttpRequest is faked: each send takes the next
// scripted answer. The refresh goes through `fetch`, which is stubbed.
import { afterEach, beforeEach, describe, expect, it, vi } from 'vitest'
import { configureApiBase } from '../api-base'
import { AuthHttpError, authedUpload, setAuthRetryMarker } from '../client'
import { configureAuth } from '../config'
import { invalidateRefresh } from '../refresh'
import { writeTokens } from '../tokens'

type Answer = { status: number; body?: unknown } | 'network' | 'hold'

class FakeXhr {
  static sent: FakeXhr[] = []
  static script: Answer[] = []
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
  private responseHeaders: Record<string, string> = {}

  open(method: string, url: string) {
    this.method = method
    this.url = url
  }
  setRequestHeader(name: string, value: string) {
    this.headers[name] = value
  }
  getResponseHeader(name: string): string | null {
    return this.responseHeaders[name.toLowerCase()] ?? null
  }
  send(body: unknown) {
    this.body = body
    FakeXhr.sent.push(this)
    const next = FakeXhr.script.shift() ?? { status: 200, body: {} }
    if (next === 'hold') return
    queueMicrotask(() => {
      if (next === 'network') {
        this.onerror?.()
        return
      }
      this.answer(next.status, next.body)
    })
  }
  abort() {
    this.onabort?.()
  }

  answer(status: number, body?: unknown) {
    this.status = status
    if (body !== undefined) {
      this.responseText = JSON.stringify(body)
      this.responseHeaders['content-type'] = 'application/json'
    }
    this.onload?.()
  }
  progress(loaded: number, total: number) {
    this.upload.onprogress?.({ loaded, total, lengthComputable: true } as ProgressEvent)
  }
}

const blob = () => new Blob(['hello world'], { type: 'image/png' })
const PATH = '/api/ecosystem/sites/eco_1/status/uploads?path=%2Ffiles%2Flogo.png'

/** The error a call rejects with. */
async function rejection(p: Promise<unknown>): Promise<unknown> {
  return p.then(
    () => {
      throw new Error('expected the upload to fail')
    },
    (err: unknown) => err,
  )
}

beforeEach(() => {
  localStorage.clear()
  configureAuth({ storageKey: 'test_tokens', refreshPath: '/api/v1/auth/sessions/refresh' })
  configureApiBase(null)
  invalidateRefresh()
  FakeXhr.sent = []
  FakeXhr.script = []
  vi.stubGlobal('XMLHttpRequest', FakeXhr)
  writeTokens({ accessToken: 'OLD', refreshToken: '' })
})

afterEach(() => {
  setAuthRetryMarker(null)
  configureApiBase(null)
  vi.unstubAllGlobals()
  vi.restoreAllMocks()
})

describe('authedUpload', () => {
  it('PUTs the body to the path with the bearer and the content type, and answers the Response', async () => {
    FakeXhr.script = [{ status: 201, body: { file: { id: 'file_1' } } }]
    const body = blob()

    const res = await authedUpload(PATH, body, { contentType: 'image/png' })

    expect(FakeXhr.sent).toHaveLength(1)
    const x = FakeXhr.sent[0]!
    expect(x.method).toBe('PUT')
    expect(x.url).toBe(PATH)
    expect(x.headers).toEqual({ 'Content-Type': 'image/png', Authorization: 'Bearer OLD' })
    expect(x.body).toBe(body)
    expect(res.status).toBe(201)
    await expect(res.json()).resolves.toEqual({ file: { id: 'file_1' } })
  })

  it('sends the path to the configured API base, its /api prefix dropped as apiUrl does', async () => {
    configureApiBase('https://api.example')
    await authedUpload(PATH, blob(), { contentType: 'image/png' })
    expect(FakeXhr.sent[0]!.url).toBe(`https://api.example${PATH.slice('/api'.length)}`)
  })

  it('on a 401 refreshes once and retries once with the new token', async () => {
    FakeXhr.script = [{ status: 401, body: { error: { code: 'unauthorized' } } }, { status: 200, body: {} }]
    const fetchMock = vi.fn().mockResolvedValue({ ok: true, json: async () => ({ token: 'NEW' }) } as Response)
    vi.stubGlobal('fetch', fetchMock)
    const body = blob()

    const res = await authedUpload(PATH, body, { contentType: 'image/png' })

    expect(res.status).toBe(200)
    expect(fetchMock).toHaveBeenCalledTimes(1)
    expect(FakeXhr.sent).toHaveLength(2)
    expect(FakeXhr.sent[1]!.headers.Authorization).toBe('Bearer NEW')
    expect(FakeXhr.sent[1]!.body).toBe(body)
  })

  it('marks only the retry as the post-refresh retry', async () => {
    FakeXhr.script = [{ status: 401, body: { error: { code: 'unauthorized' } } }, { status: 200, body: {} }]
    vi.stubGlobal('fetch', vi.fn().mockResolvedValue({ ok: true, json: async () => ({ token: 'NEW' }) } as Response))
    const marked: RequestInit[] = []
    setAuthRetryMarker((init) => marked.push(init as RequestInit))

    await authedUpload(PATH, blob(), { contentType: 'image/png' })

    expect(marked).toHaveLength(1)
    expect(marked[0]!.method).toBe('PUT')
    expect((marked[0]!.headers as Record<string, string>).Authorization).toBe('Bearer NEW')
  })

  /** A JWT whose `exp` is `secondsFromNow` away. The signature is never checked client-side. */
  function jwtExpiringIn(secondsFromNow: number): string {
    const seg = (o: object) => btoa(JSON.stringify(o)).replace(/=+$/, '').replace(/\+/g, '-').replace(/\//g, '_')
    return `${seg({ alg: 'none' })}.${seg({ exp: Math.floor(Date.now() / 1000) + secondsFromNow })}.sig`
  }

  it.each([
    ['has expired', -10],
    ['expires within the margin', 30],
  ])('refreshes before sending when the stored token %s, sending the body once', async (_, secs) => {
    writeTokens({ accessToken: jwtExpiringIn(secs), refreshToken: '' })
    const fetchMock = vi.fn().mockResolvedValue({ ok: true, json: async () => ({ token: 'NEW' }) } as Response)
    vi.stubGlobal('fetch', fetchMock)
    const marked: object[] = []
    setAuthRetryMarker((init) => marked.push(init))

    const res = await authedUpload(PATH, blob(), { contentType: 'image/png' })

    expect(res.status).toBe(200)
    expect(fetchMock).toHaveBeenCalledTimes(1)
    expect(FakeXhr.sent).toHaveLength(1)
    expect(FakeXhr.sent[0]!.headers.Authorization).toBe('Bearer NEW')
    expect(marked).toHaveLength(0)
  })

  it('sends with the stored token and no refresh when it has time left', async () => {
    const live = jwtExpiringIn(3600)
    writeTokens({ accessToken: live, refreshToken: '' })
    const fetchMock = vi.fn()
    vi.stubGlobal('fetch', fetchMock)

    await authedUpload(PATH, blob(), { contentType: 'image/png' })

    expect(fetchMock).not.toHaveBeenCalled()
    expect(FakeXhr.sent[0]!.headers.Authorization).toBe(`Bearer ${live}`)
  })

  it('does not refresh a second time when a token refreshed before the send still gets a 401', async () => {
    writeTokens({ accessToken: jwtExpiringIn(-10), refreshToken: '' })
    FakeXhr.script = [{ status: 401, body: { error: { code: 'unauthorized', message: 'no' } } }]
    const fetchMock = vi.fn().mockResolvedValue({ ok: true, json: async () => ({ token: 'NEW' }) } as Response)
    vi.stubGlobal('fetch', fetchMock)

    const err = await rejection(authedUpload(PATH, blob(), { contentType: 'image/png' }))

    expect((err as AuthHttpError).status).toBe(401)
    expect(fetchMock).toHaveBeenCalledTimes(1)
    expect(FakeXhr.sent).toHaveLength(1)
  })

  it('surfaces a second 401 as AuthHttpError, with no further retry', async () => {
    FakeXhr.script = [
      { status: 401, body: { error: { code: 'unauthorized', message: 'no' } } },
      { status: 401, body: { error: { code: 'unauthorized', message: 'still no' } } },
    ]
    vi.stubGlobal(
      'fetch',
      vi.fn().mockResolvedValue({ ok: true, json: async () => ({ token: 'NEW' }) } as Response),
    )

    const err = await rejection(authedUpload(PATH, blob(), { contentType: 'image/png' }))

    expect(err).toBeInstanceOf(AuthHttpError)
    expect((err as AuthHttpError).status).toBe(401)
    expect(FakeXhr.sent).toHaveLength(2)
  })

  it.each([
    [413, 'file_too_large'],
    [409, 'site_not_active'],
    [411, 'length_required'],
  ])('throws AuthHttpError carrying the status and code on a %i %s', async (status, code) => {
    FakeXhr.script = [{ status, body: { error: { code, message: code } } }]

    const err = await rejection(authedUpload(PATH, blob(), { contentType: 'image/png' }))

    expect(err).toBeInstanceOf(AuthHttpError)
    expect((err as AuthHttpError).status).toBe(status)
    expect((err as AuthHttpError).code).toBe(code)
    expect(FakeXhr.sent).toHaveLength(1)
  })

  it('reports progress as (loaded, total)', async () => {
    FakeXhr.script = ['hold']
    const onProgress = vi.fn()
    const done = authedUpload(PATH, blob(), { contentType: 'image/png', onProgress })
    await vi.waitFor(() => expect(FakeXhr.sent).toHaveLength(1))
    const x = FakeXhr.sent[0]!

    x.progress(4, 11)
    x.progress(11, 11)
    x.answer(201, { file: {} })

    await expect(done).resolves.toBeInstanceOf(Response)
    expect(onProgress.mock.calls).toEqual([
      [4, 11],
      [11, 11],
    ])
  })

  it('rejects with an AbortError when the signal aborts', async () => {
    FakeXhr.script = ['hold']
    const ctl = new AbortController()
    const done = authedUpload(PATH, blob(), { contentType: 'image/png', signal: ctl.signal })
    await vi.waitFor(() => expect(FakeXhr.sent).toHaveLength(1))

    ctl.abort()

    const err = await rejection(done)
    expect(err).toBeInstanceOf(DOMException)
    expect((err as DOMException).name).toBe('AbortError')
  })

  it('rejects with an AbortError and sends nothing when the signal has already aborted', async () => {
    const ctl = new AbortController()
    ctl.abort()

    const err = await rejection(authedUpload(PATH, blob(), { contentType: 'image/png', signal: ctl.signal }))

    expect((err as DOMException).name).toBe('AbortError')
    expect(FakeXhr.sent).toHaveLength(0)
  })

  it.each([0, 101, 199, 600, 999])(
    'rejects with a TypeError carrying no status, never hanging, when the answer has status %i',
    async (status) => {
      FakeXhr.script = [{ status }]

      const err = await rejection(authedUpload(PATH, blob(), { contentType: 'image/png' }))

      expect(err).toBeInstanceOf(TypeError)
      expect((err as { status?: unknown }).status).toBeUndefined()
      expect(FakeXhr.sent).toHaveLength(1)
    },
  )

  it('rejects with a TypeError carrying no status when the network drops', async () => {
    FakeXhr.script = ['network']

    const err = await rejection(authedUpload(PATH, blob(), { contentType: 'image/png' }))

    expect(err).toBeInstanceOf(TypeError)
    expect((err as { status?: unknown }).status).toBeUndefined()
  })
})
