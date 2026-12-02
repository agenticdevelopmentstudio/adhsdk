// uploadManagedSiteFile after the phase 9 review: a complete the backend refuses with a status
// deletes the pending file and rethrows complete's error, a complete lost to the network deletes
// nothing (f3); and the content type it stores under, `contentType` before the file's own type
// (f4). The network is faked as manage-client-create.test.ts beside it does; the presigned
// PUT is mocked, since it is not `fetch` (presigned-put.test.ts covers it).
import { afterEach, beforeEach, describe, expect, it, vi } from 'vitest'

const token = vi.hoisted(() => ({ read: vi.fn(() => 'tok') }))
vi.mock('@adh-sdk/auth/client', async (importOriginal) => ({
  ...(await importOriginal<typeof import('@adh-sdk/auth/client')>()),
  readAccessToken: token.read,
}))

const put = vi.hoisted(() => ({ fn: vi.fn(async (..._args: unknown[]) => undefined) }))
vi.mock('../../presigned-put', () => ({ putPresigned: put.fn }))

import { uploadManagedSiteFile } from '../index'
import { httpStatus } from '../../http'

const json = (body: unknown, status = 200) => ({
  ok: status >= 200 && status < 300,
  status,
  json: async () => body,
  text: async () => JSON.stringify(body),
})

type Answer = ReturnType<typeof json>

let answer: (url: URL, init: RequestInit) => Answer | Promise<Answer> = () => json({})

const fetchMock = vi.fn(async (input: unknown, init?: RequestInit) =>
  answer(new URL(String(input), 'http://x'), init ?? {}),
)

function call(i: number): { method: string; path: string; body: unknown } {
  const [input, init] = fetchMock.mock.calls[i]! as [unknown, RequestInit | undefined]
  const url = new URL(String(input), 'http://x')
  const raw = init?.body
  return {
    method: init?.method ?? 'GET',
    path: `${url.pathname}${url.search}`,
    body: typeof raw === 'string' ? JSON.parse(raw) : undefined,
  }
}

const pending = {
  id: 'file_1',
  path: '/files/logo.png',
  contentType: 'image/png',
  sizeBytes: 5,
  status: 'pending',
  updatedAt: null,
}

const START = '/api/ecosystem/sites/eco_1/status/files'
const COMPLETE = '/api/ecosystem/sites/eco_1/status/files/file_1/complete'
const FILE = '/api/ecosystem/sites/eco_1/status/files/file_1'

const file = () => new File(['12345'], 'logo.png', { type: 'image/png' })

/** Start answers a pending file, complete answers `complete`, a delete answers `remove`. */
function upload(
  complete: (url: URL, init: RequestInit) => Answer | Promise<Answer>,
  remove: () => Answer = () => json({ ok: true }),
) {
  answer = (url, init) => {
    if (init.method === 'DELETE') return remove()
    if (url.pathname.endsWith('/complete')) return complete(url, init)
    return json({ file: pending, uploadUrl: 'https://store.example/obj' }, 201)
  }
}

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
  fetchMock.mockClear()
  put.fn.mockReset()
  put.fn.mockImplementation(async () => undefined)
  answer = () => json({})
  vi.stubGlobal('fetch', fetchMock)
})

afterEach(() => {
  vi.unstubAllGlobals()
})

describe('uploadManagedSiteFile when complete fails (f3)', () => {
  it.each([
    [500, 'internal'],
    [409, 'file_not_uploaded'],
    [413, 'file_too_large'],
  ])(
    'deletes the pending file and rethrows complete\'s error on a %i %s',
    async (status, code) => {
      upload(() => json({ error: { code, message: code } }, status))

      const err = await rejection(uploadManagedSiteFile('eco_1', 'status', file()))

      expect(httpStatus(err)).toBe(status)
      expect((err as { code?: unknown }).code).toBe(code)
      expect(fetchMock).toHaveBeenCalledTimes(3)
      expect(call(0)).toMatchObject({ method: 'POST', path: START })
      expect(call(1)).toEqual({ method: 'POST', path: COMPLETE, body: undefined })
      expect(call(2)).toEqual({ method: 'DELETE', path: FILE, body: undefined })
    },
  )

  it("rethrows complete's error, not the delete's, when the clean-up delete fails too", async () => {
    upload(
      () => json({ error: { code: 'file_not_uploaded', message: 'not uploaded' } }, 409),
      () => json({ error: { code: 'internal', message: 'boom' } }, 500),
    )

    const err = await rejection(uploadManagedSiteFile('eco_1', 'status', file()))

    expect(httpStatus(err)).toBe(409)
    expect((err as { code?: unknown }).code).toBe('file_not_uploaded')
    expect(call(2)).toEqual({ method: 'DELETE', path: FILE, body: undefined })
  })

  it("rethrows complete's error when the clean-up delete is lost to the network", async () => {
    const failure = { status: 503, code: 'internal' }
    answer = (url, init) => {
      if (init.method === 'DELETE') return Promise.reject(new TypeError('Failed to fetch'))
      if (url.pathname.endsWith('/complete')) {
        return json({ error: { code: failure.code, message: 'down' } }, failure.status)
      }
      return json({ file: pending, uploadUrl: 'https://store.example/obj' }, 201)
    }

    const err = await rejection(uploadManagedSiteFile('eco_1', 'status', file()))

    expect(httpStatus(err)).toBe(503)
    expect(fetchMock).toHaveBeenCalledTimes(3)
  })

  it('deletes nothing and rethrows when complete is lost to the network (no status)', async () => {
    const failure = new TypeError('Failed to fetch')
    upload(() => Promise.reject(failure))

    await expect(uploadManagedSiteFile('eco_1', 'status', file())).rejects.toBe(failure)

    expect(fetchMock).toHaveBeenCalledTimes(2)
    expect(call(1)).toEqual({ method: 'POST', path: COMPLETE, body: undefined })
    expect(fetchMock.mock.calls.some(([, init]) => (init as RequestInit | undefined)?.method === 'DELETE')).toBe(
      false,
    )
  })

  it('deletes nothing when complete succeeds', async () => {
    upload(() => json({ file: { ...pending, status: 'ready' } }))

    const done = await uploadManagedSiteFile('eco_1', 'status', file())

    expect(done.status).toBe('ready')
    expect(fetchMock).toHaveBeenCalledTimes(2)
  })
})

describe('uploadManagedSiteFile content type (f4)', () => {
  beforeEach(() => {
    upload(() => json({ file: pending }))
  })

  /** The content type the start POST declared and the one the PUT sent. */
  const sent = () => ({
    start: (call(0).body as { contentType: string }).contentType,
    put: (put.fn.mock.calls[0]![2] as { contentType: string }).contentType,
  })

  it("sends `contentType` in place of the file's own type, to start and on the PUT", async () => {
    const f = new File(['# hi'], 'notes.md', { type: 'text/plain' })
    await uploadManagedSiteFile('eco_1', 'status', f, { contentType: 'text/markdown' })
    expect(sent()).toEqual({ start: 'text/markdown', put: 'text/markdown' })
    expect(call(0).body).toEqual({ path: '/files/notes.md', contentType: 'text/markdown', sizeBytes: 4 })
    expect(put.fn).toHaveBeenCalledWith('https://store.example/obj', f, {
      contentType: 'text/markdown',
      onProgress: undefined,
      signal: undefined,
    })
  })

  it('types an untyped file by `contentType` (Safari gives a .md no type)', async () => {
    await uploadManagedSiteFile('eco_1', 'status', new File(['# hi'], 'notes.md'), {
      contentType: 'text/markdown',
    })
    expect(sent()).toEqual({ start: 'text/markdown', put: 'text/markdown' })
  })

  it("falls back to the file's own type without `contentType`", async () => {
    await uploadManagedSiteFile('eco_1', 'status', new File(['a,b'], 'rows.csv', { type: 'text/csv' }))
    expect(sent()).toEqual({ start: 'text/csv', put: 'text/csv' })
  })

  it('falls back to application/octet-stream with neither', async () => {
    await uploadManagedSiteFile('eco_1', 'status', new File(['12345'], 'raw'))
    expect(sent()).toEqual({ start: 'application/octet-stream', put: 'application/octet-stream' })
  })
})
