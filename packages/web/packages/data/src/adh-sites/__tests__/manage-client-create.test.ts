// The manager's phase 9 calls: create's path and body, validate's two answers, a file's delete, and
// the refusal code read off an error. The network is faked as manage-client.test.ts beside it does.
// The upload is one XHR PUT since adh-sites-storage phase 7; manage-client-upload.test.ts covers it.
import { afterEach, beforeEach, describe, expect, it, vi } from 'vitest'

const token = vi.hoisted(() => ({ read: vi.fn(() => 'tok') }))
vi.mock('@adh-sdk/auth/client', async (importOriginal) => ({
  ...(await importOriginal<typeof import('@adh-sdk/auth/client')>()),
  readAccessToken: token.read,
}))

import {
  createManagedSite,
  deleteManagedSiteFile,
  fetchManagedSite,
  siteRefusalCode,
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

beforeEach(() => {
  fetchMock.mockClear()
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
