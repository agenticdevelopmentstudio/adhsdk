// uploadManagedSiteFile since adh-sites-storage phase 7 (cases 7.1.1, 7.1.2, 7.1.4): one PUT of the
// bytes to the hub's upload route, `…/<slug>/uploads?path=/files/<name>`, through @adh-sdk/auth's
// `authedUpload`, with the bearer, the stored content type and the File. No start POST, no
// presigned PUT to a storage host, no complete, and no clean-up DELETE when the hub refuses: the
// server discards a failed upload itself. XMLHttpRequest is faked (the PUT is not `fetch`), and
// `fetch` is stubbed only to prove nothing else is requested.
import { afterEach, beforeEach, describe, expect, it, vi } from 'vitest'
import { AuthHttpError, configureApiBase } from '@adh-sdk/auth/client'
import { configureAuth } from '@adh-sdk/auth'

import { uploadManagedSiteFile } from '../index'

type Answer = { status: number; body?: unknown } | 'hold'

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

  open(method: string, url: string) {
    this.method = method
    this.url = url
  }
  setRequestHeader(name: string, value: string) {
    this.headers[name] = value
  }
  getResponseHeader(name: string): string | null {
    return name.toLowerCase() === 'content-type' && this.responseText ? 'application/json' : null
  }
  send(body: unknown) {
    this.body = body
    FakeXhr.sent.push(this)
    const next = FakeXhr.script.shift() ?? { status: 201, body: { file: stored } }
    if (next === 'hold') return
    queueMicrotask(() => this.answer(next.status, next.body))
  }
  abort() {
    this.onabort?.()
  }

  answer(status: number, body?: unknown) {
    this.status = status
    if (body !== undefined) this.responseText = JSON.stringify(body)
    this.onload?.()
  }
  progress(loaded: number, total: number) {
    this.upload.onprogress?.({ loaded, total, lengthComputable: true } as ProgressEvent)
  }
}

const stored = {
  id: 'file_1',
  path: '/files/logo.png',
  contentType: 'image/png',
  sizeBytes: 5,
  status: 'ready',
  updatedAt: '2026-12-07T00:00:00Z',
}

const UPLOAD = '/api/ecosystem/sites/eco_1/status/uploads?path=%2Ffiles%2Flogo.png'

const fetchMock = vi.fn(async () => {
  throw new Error('the upload must not call fetch')
})

const file = () => new File(['12345'], 'logo.png', { type: 'image/png' })

/** The error a call rejects with. */
async function rejection(p: Promise<unknown>): Promise<unknown> {
  return p.then(
    () => {
      throw new Error('expected the upload to fail')
    },
    (err: unknown) => err,
  )
}

/** The one PUT sent. */
function sent(): FakeXhr {
  expect(FakeXhr.sent).toHaveLength(1)
  return FakeXhr.sent[0]!
}

beforeEach(() => {
  localStorage.clear()
  configureAuth({ storageKey: 'upload_test_tokens' })
  localStorage.setItem('upload_test_tokens', JSON.stringify({ accessToken: 'tok', refreshToken: '' }))
  configureApiBase(null)
  FakeXhr.sent = []
  FakeXhr.script = []
  fetchMock.mockClear()
  vi.stubGlobal('XMLHttpRequest', FakeXhr)
  vi.stubGlobal('fetch', fetchMock)
})

afterEach(() => {
  configureApiBase(null)
  vi.unstubAllGlobals()
})

describe('uploadManagedSiteFile (7.1.1)', () => {
  it('sends one PUT of the File to the upload route with the bearer and its type', async () => {
    const f = file()

    const done = await uploadManagedSiteFile('eco_1', 'status', f)

    const x = sent()
    expect(x.method).toBe('PUT')
    expect(x.url).toBe(UPLOAD)
    expect(x.headers).toEqual({ 'Content-Type': 'image/png', Authorization: 'Bearer tok' })
    expect(x.body).toBe(f)
    expect(fetchMock).not.toHaveBeenCalled()
    expect(done).toEqual(stored)
  })

  it('sends the PUT to the configured API base and to no other host', async () => {
    configureApiBase('https://api.example')

    await uploadManagedSiteFile('eco_1', 'status', file())

    expect(new URL(sent().url).origin).toBe('https://api.example')
    // apiUrl maps `/api/<rest>` to `<base>/<rest>`.
    expect(sent().url).toBe(`https://api.example${UPLOAD.slice('/api'.length)}`)
    expect(fetchMock).not.toHaveBeenCalled()
  })

  it('answers the file of a 200, a replaced path', async () => {
    FakeXhr.script = [{ status: 200, body: { file: { ...stored, id: 'file_2' } } }]
    await expect(uploadManagedSiteFile('eco_1', 'status', file())).resolves.toMatchObject({ id: 'file_2' })
  })

  it('names the file by `name` and encodes the path and every segment', async () => {
    await uploadManagedSiteFile('eco 1', 'st/atus', new File(['12345'], 'raw'), { name: 'a b.bin' })
    expect(sent().url).toBe('/api/ecosystem/sites/eco%201/st%2Fatus/uploads?path=%2Ffiles%2Fa%20b.bin')
  })

  // adh-sites-ux-fixes 4.1.11: a name with the spaces macOS puts in a screenshot (U+202F before
  // PM), `?#%&`, accents, emoji and a leading dot reaches the hub exactly, encoded in `?path=`.
  it('4.1.11 sends a name with spaces, ?#%&, accents, emoji and a leading dot exactly, encoded in ?path=', async () => {
    const names = [
      'Screenshot 2026-05-18 at 3.49.36\u202fPM.png',
      '.résumé ?#%& 🎉.pdf',
    ]
    for (const name of names) {
      FakeXhr.sent = []
      await uploadManagedSiteFile('eco_1', 'status', new File(['12345'], name, { type: 'image/png' }))
      const url = new URL(sent().url, 'https://hub.example')
      expect(url.pathname).toBe('/api/ecosystem/sites/eco_1/status/uploads')
      expect(url.searchParams.get('path')).toBe(`/files/${name}`)
      expect([...url.searchParams.keys()]).toEqual(['path'])
      expect(sent().url).toBe(`/api/ecosystem/sites/eco_1/status/uploads?path=${encodeURIComponent(`/files/${name}`)}`)
    }
  })
})

describe('uploadManagedSiteFile content type', () => {
  it("sends `contentType` in place of the file's own type", async () => {
    await uploadManagedSiteFile('eco_1', 'status', new File(['# hi'], 'notes.md', { type: 'text/plain' }), {
      contentType: 'text/markdown',
    })
    expect(sent().headers['Content-Type']).toBe('text/markdown')
  })

  it('types an untyped file by `contentType` (Safari gives a .md no type)', async () => {
    await uploadManagedSiteFile('eco_1', 'status', new File(['# hi'], 'notes.md'), {
      contentType: 'text/markdown',
    })
    expect(sent().headers['Content-Type']).toBe('text/markdown')
  })

  it("falls back to the file's own type without `contentType`", async () => {
    await uploadManagedSiteFile('eco_1', 'status', new File(['a,b'], 'rows.csv', { type: 'text/csv' }))
    expect(sent().headers['Content-Type']).toBe('text/csv')
  })

  it('falls back to application/octet-stream with neither', async () => {
    await uploadManagedSiteFile('eco_1', 'status', new File(['12345'], 'raw'))
    expect(sent().headers['Content-Type']).toBe('application/octet-stream')
  })
})

describe('uploadManagedSiteFile progress and abort (7.1.2)', () => {
  it('passes progress events to onProgress', async () => {
    FakeXhr.script = ['hold']
    const onProgress = vi.fn()
    const done = uploadManagedSiteFile('eco_1', 'status', file(), { onProgress })
    await vi.waitFor(() => expect(FakeXhr.sent).toHaveLength(1))

    sent().progress(2, 5)
    sent().progress(5, 5)
    sent().answer(201, { file: stored })

    await expect(done).resolves.toEqual(stored)
    expect(onProgress.mock.calls).toEqual([
      [2, 5],
      [5, 5],
    ])
  })

  it('rejects with an AbortError when the signal aborts', async () => {
    FakeXhr.script = ['hold']
    const ctl = new AbortController()
    const done = uploadManagedSiteFile('eco_1', 'status', file(), { signal: ctl.signal })
    await vi.waitFor(() => expect(FakeXhr.sent).toHaveLength(1))

    ctl.abort()

    const err = await rejection(done)
    expect((err as DOMException).name).toBe('AbortError')
    expect(fetchMock).not.toHaveBeenCalled()
  })
})

describe('uploadManagedSiteFile refusals (7.1.4)', () => {
  it.each([
    [413, 'file_too_large'],
    [409, 'site_not_active'],
  ])('surfaces a %i %s as AuthHttpError with the code, and sends no DELETE', async (status, code) => {
    FakeXhr.script = [{ status, body: { error: { code, message: code } } }]

    const err = await rejection(uploadManagedSiteFile('eco_1', 'status', file()))

    expect(err).toBeInstanceOf(AuthHttpError)
    expect((err as AuthHttpError).status).toBe(status)
    expect((err as AuthHttpError).code).toBe(code)
    expect(FakeXhr.sent).toHaveLength(1)
    expect(fetchMock).not.toHaveBeenCalled()
  })
})
