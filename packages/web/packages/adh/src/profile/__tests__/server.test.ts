import { afterEach, beforeEach, describe, expect, it, vi } from 'vitest'
import { fetchPublicPrincipal } from '../server'

/**
 * `fetchPublicPrincipal` keeps no copy of a card between requests: a part of a persona its owner hides is
 * gone from the card at the next read (tenant isolation phase 24, 24.1(e)).
 */
const reply = (status: number, body: unknown = {}) =>
  ({ ok: status === 200, status, json: async () => body }) as Response

const card = (description: string | null) => ({
  slug: 'ann',
  display_name: 'Ann',
  avatar_url: null,
  created: 1767225600,
  social_links: [],
  emails: [],
  phones: [],
  addresses: [],
  personas: [{ slug: 'bob', name: 'Bob', description, visibility: 'public', created: 1767225600 }],
})

const fetchMock = vi.fn()
beforeEach(() => {
  vi.stubEnv('API_BACKEND_URL', 'https://api.example.test/')
  vi.stubGlobal('fetch', fetchMock)
})
afterEach(() => {
  vi.unstubAllEnvs()
  vi.unstubAllGlobals()
  fetchMock.mockReset()
})

describe('fetchPublicPrincipal', () => {
  it('asks the backend every time, for a person and for an organization, and stores neither answer', async () => {
    fetchMock.mockResolvedValue(reply(404))
    expect(await fetchPublicPrincipal('nobody')).toBeNull()
    expect(fetchMock.mock.calls.map(([url]) => url)).toEqual([
      'https://api.example.test/v1/users?handle=nobody',
      'https://api.example.test/v1/organizations?slug=nobody',
    ])
    for (const [, init] of fetchMock.mock.calls) expect(init).toEqual({ cache: 'no-store' })
  })

  it('shows what the card says now', async () => {
    fetchMock.mockResolvedValueOnce(reply(200, card('One line.')))
    fetchMock.mockResolvedValueOnce(reply(200, card(null)))
    expect((await fetchPublicPrincipal('ann'))?.personas[0]?.description).toBe('One line.')
    expect((await fetchPublicPrincipal('ann'))?.personas[0]?.description).toBeNull()
  })
})
