// The manager's phase 9 calls: create's path and body, validate's two answers, an upload's three
// calls in order (and the pending file deleted when its PUT fails), a file's delete, and the
// refusal code read off an error. The network is faked as manage-client.test.ts beside it does;
// the presigned PUT is mocked, since it is not `fetch` (presigned-put.test.ts covers it).
import { afterEach, beforeEach, describe, expect, it, vi } from 'vitest'

const token = vi.hoisted(() => ({ read: vi.fn(() => 'tok') }))
vi.mock('@adh-sdk/auth/client', async (importOriginal) => ({
  ...(await importOriginal<typeof import('@adh-sdk/auth/client')>()),
  readAccessToken: token.read,
}))

const put = vi.hoisted(() => ({ fn: vi.fn(async (..._args: unknown[]) => undefined) }))
vi.mock('../../presigned-put', () => ({ putPresigned: put.fn }))

import {
  createManagedSite,
  deleteManagedSiteFile,
  fetchManagedSite,
  siteRefusalCode,
  uploadManagedSiteFile,
  validateManagedSiteDocument,
} from '../index'

const json = (body: unknown, status = 200) => ({
  ok: status >= 200 && status < 300,
  status,
  json: async () => body,
  text: async () => JSON.stringify(body),
})

let answer: (url: URL, init: RequestInit) => ReturnType<typeof json> = () => json({})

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

describe('createManagedSite', () => {
  it('POSTs the body to the ecosystem and returns the site of the 201', async () => {
    answer = () => json({ site: { id: 'site_1', slug: 'status', title: 'Status' } }, 201)
    const site = await createManagedSite('eco_1', {
      title: 'Status',
      slug: 'status',
      templateKey: 'status-board',
      lifespan: { inactiveAfterMinutes: 60 },
    })
    expect(site.slug).toBe('status')
    expect(fetchMock).toHaveBeenCalledTimes(1)
    expect(call(0)).toEqual({
      method: 'POST',
      path: '/api/ecosystem/sites/eco_1',
      body: {
        title: 'Status',
        slug: 'status',
        templateKey: 'status-board',
        lifespan: { inactiveAfterMinutes: 60 },
      },
    })
  })
})

describe('validateManagedSiteDocument', () => {
  const document = { schemaVersion: 1, root: [], elements: {} }

  it('POSTs { document } and returns a valid answer', async () => {
    answer = () => json({ valid: true })
    await expect(validateManagedSiteDocument('eco_1', document)).resolves.toEqual({ valid: true })
    expect(call(0)).toEqual({
      method: 'POST',
      path: '/api/ecosystem/sites/eco_1/validate',
      body: { document },
    })
  })

  it('returns the faults of an invalid answer', async () => {
    const errors = [
      { pointer: '/elements/hero', code: 'unknown_element', message: 'No such element' },
    ]
    answer = () => json({ valid: false, errors, truncated: true })
    await expect(validateManagedSiteDocument('eco_1', document)).resolves.toEqual({
      valid: false,
      errors,
      truncated: true,
    })
  })
})

describe('deleteManagedSiteFile', () => {
  it('DELETEs the file by id', async () => {
    answer = () => json({ ok: true })
    await deleteManagedSiteFile('eco_1', 'status', 'file_1')
    expect(call(0)).toEqual({
      method: 'DELETE',
      path: '/api/ecosystem/sites/eco_1/status/files/file_1',
      body: undefined,
    })
  })
})

describe('uploadManagedSiteFile', () => {
  const file = () => new File(['12345'], 'logo.png', { type: 'image/png' })

  it('starts, PUTs the bytes, then completes, in that order', async () => {
    answer = (url) =>
      url.pathname.endsWith('/complete')
        ? json({ file: { ...pending, status: 'ready' } })
        : json({ file: pending, uploadUrl: 'https://store.example/obj?sig=1' }, 201)
    const onProgress = vi.fn()
    const f = file()
    const done = await uploadManagedSiteFile('eco_1', 'status', f, { onProgress })

    expect(done.status).toBe('ready')
    expect(fetchMock).toHaveBeenCalledTimes(2)
    expect(call(0)).toEqual({
      method: 'POST',
      path: '/api/ecosystem/sites/eco_1/status/files',
      body: { path: '/files/logo.png', contentType: 'image/png', sizeBytes: 5 },
    })
    expect(put.fn).toHaveBeenCalledTimes(1)
    expect(put.fn).toHaveBeenCalledWith('https://store.example/obj?sig=1', f, {
      contentType: 'image/png',
      onProgress,
      signal: undefined,
    })
    expect(call(1)).toEqual({
      method: 'POST',
      path: '/api/ecosystem/sites/eco_1/status/files/file_1/complete',
      body: undefined,
    })
    // The PUT ran between the start and the complete.
    expect(put.fn.mock.invocationCallOrder[0]!).toBeGreaterThan(
      fetchMock.mock.invocationCallOrder[0]!,
    )
    expect(put.fn.mock.invocationCallOrder[0]!).toBeLessThan(
      fetchMock.mock.invocationCallOrder[1]!,
    )
  })

  it('names the file by `name`, and sends octet-stream for a file with no type', async () => {
    answer = (url) =>
      url.pathname.endsWith('/complete')
        ? json({ file: pending })
        : json({ file: pending, uploadUrl: 'https://store.example/obj' }, 201)
    await uploadManagedSiteFile('eco_1', 'status', new File(['12345'], 'raw'), { name: 'notes.bin' })
    expect(call(0).body).toEqual({
      path: '/files/notes.bin',
      contentType: 'application/octet-stream',
      sizeBytes: 5,
    })
  })

  it('deletes the pending file and rethrows when the PUT fails', async () => {
    answer = (url, init) =>
      init.method === 'DELETE'
        ? json({ ok: true })
        : json({ file: pending, uploadUrl: 'https://store.example/obj' }, 201)
    const failure = Object.assign(new Error('The upload failed (HTTP 403)'), { status: 403 })
    put.fn.mockRejectedValueOnce(failure)

    await expect(uploadManagedSiteFile('eco_1', 'status', file())).rejects.toBe(failure)
    expect(fetchMock).toHaveBeenCalledTimes(2)
    expect(call(1)).toEqual({
      method: 'DELETE',
      path: '/api/ecosystem/sites/eco_1/status/files/file_1',
      body: undefined,
    })
  })

  it("rethrows the PUT's error even when the clean-up delete fails too", async () => {
    answer = (url, init) =>
      init.method === 'DELETE'
        ? json({ error: { code: 'internal', message: 'boom' } }, 500)
        : json({ file: pending, uploadUrl: 'https://store.example/obj' }, 201)
    const failure = new DOMException('The upload was aborted', 'AbortError')
    put.fn.mockRejectedValueOnce(failure)

    await expect(uploadManagedSiteFile('eco_1', 'status', file())).rejects.toBe(failure)
  })
})

describe('siteRefusalCode', () => {
  const refuse = async (status: number, code: string): Promise<unknown> => {
    answer = () => json({ error: { code, message: code } }, status)
    return fetchManagedSite('eco_1', 'status').then(
      () => undefined,
      (err: unknown) => err,
    )
  }

  it("reads the backend's code off a refusal", async () => {
    expect(siteRefusalCode(await refuse(409, 'slug_taken'))).toBe('slug_taken')
    expect(siteRefusalCode(await refuse(413, 'file_too_large'))).toBe('file_too_large')
  })

  it('is undefined for an error with no code', () => {
    expect(siteRefusalCode(new Error('boom'))).toBeUndefined()
    expect(siteRefusalCode(null)).toBeUndefined()
    expect(siteRefusalCode(undefined)).toBeUndefined()
  })
})
