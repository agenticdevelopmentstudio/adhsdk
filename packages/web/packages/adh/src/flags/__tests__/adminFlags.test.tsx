/**
 * The admin site's flag read: the Operators ecosystem's table, asked for at the API base the
 * caller gives (the public auth host, for the signed-out admin login), with the admin site's
 * token and no bearer. The hub's read beside it is unchanged. Only `fetch` is stubbed, as the provider tests beside this do.
 */
import { afterEach, beforeEach, describe, expect, it, vi } from 'vitest'
import '@testing-library/jest-dom/vitest'
import { cleanup, render, screen, waitFor } from '@testing-library/react'
import { readFileSync } from 'node:fs'
import { resolve } from 'node:path'
import { FeatureFlagsProvider, FlagState, readAdminFlags, useFeatureFlag } from '@adh-sdk/adh/flags'
import { AdminFlagsShapeError } from '../adminFlags'

const AUTH_HOST = 'https://auth.example.test'
const OTHER_HOST = 'https://other-auth.example.test/'
const ADMIN_PATH = '/system/feature-flags?scope=admin'

const row = (key: string, enabled: boolean) => ({
  id: 0,
  key,
  description: `${key} flag`,
  enabled,
  createdAt: '2026-12-01T00:00:00.000Z',
  updatedAt: '2026-12-01T00:00:00.000Z',
})

/** `fetch` answering `body` as JSON with `status`. */
function stubFetch(body: unknown, status = 200) {
  const fetchMock = vi.fn(async (_url: string, _init?: RequestInit) =>
    new Response(JSON.stringify(body), { status, headers: { 'content-type': 'application/json' } }),
  )
  vi.stubGlobal('fetch', fetchMock)
  return fetchMock
}

function Probe({ flag }: { flag: string }) {
  const state = useFeatureFlag(flag)
  return <div data-testid={flag}>{state === FlagState.Yes ? 'yes' : state === FlagState.No ? 'no' : 'fetching'}</div>
}

const SITE = { siteToken: 'adhst_admin_site_token' }

beforeEach(() => {
  // Signed out: the provider's read is made with the site token (signed-in reads are in
  // siteToken.test.tsx).
  document.cookie = 'dev_flags=;max-age=0;path=/'
})
afterEach(() => {
  localStorage.clear()
  vi.unstubAllGlobals()
  cleanup()
})

describe('readAdminFlags: the admin site flag read', () => {
  // Case 2.7.1, 2.7.2
  it("asks the given base for the Operators ecosystem's flags", async () => {
    const fetchMock = stubFetch([row('ui-alpha', true)])
    await readAdminFlags(AUTH_HOST, SITE)
    expect(fetchMock).toHaveBeenCalledTimes(1)
    expect(String(fetchMock.mock.calls[0]![0])).toBe(`${AUTH_HOST}${ADMIN_PATH}`)
  })

  // Case 2.7.3
  it('asks a different base at that base, not a fixed one', async () => {
    const fetchMock = stubFetch([])
    await readAdminFlags(OTHER_HOST, SITE)
    expect(String(fetchMock.mock.calls[0]![0])).toBe(`https://other-auth.example.test${ADMIN_PATH}`)
    expect(String(fetchMock.mock.calls[0]![0])).not.toContain(AUTH_HOST)
  })

  // Case 2.7.4
  it('needs no session: the signed-out read sends no Authorization header, even when someone is signed in', async () => {
    localStorage.setItem('auth_tokens', JSON.stringify({ accessToken: 'TOK', refreshToken: '' }))
    const fetchMock = stubFetch([])
    await readAdminFlags(AUTH_HOST, SITE)
    const init = fetchMock.mock.calls[0]![1]
    expect(new Headers(init?.headers).get('authorization')).toBeNull()
    expect(init?.cache).toBe('no-store')
  })

  // Case 2.7.5
  it("returns the table's contents: none, one, or several flags", async () => {
    stubFetch([])
    expect(await readAdminFlags(AUTH_HOST, SITE)).toEqual([])
    stubFetch([row('ui-alpha', true)])
    expect((await readAdminFlags(AUTH_HOST, SITE)).map((f) => f.key)).toEqual(['ui-alpha'])
    stubFetch([row('ui-alpha', true), row('ui-beta', false), row('ui-gamma', true)])
    const several = await readAdminFlags(AUTH_HOST, SITE)
    expect(several.map((f) => [f.key, f.enabled])).toEqual([
      ['ui-alpha', true],
      ['ui-beta', false],
      ['ui-gamma', true],
    ])
  })

  // Case 2.7.6
  it('a non-OK response or a network error rejects', async () => {
    stubFetch({ error: 'down' }, 503)
    await expect(readAdminFlags(AUTH_HOST, SITE)).rejects.toThrow()
    vi.stubGlobal('fetch', vi.fn(async () => Promise.reject(new TypeError('Failed to fetch'))))
    await expect(readAdminFlags(AUTH_HOST, SITE)).rejects.toThrow('Failed to fetch')
  })

  it('a body that is not the array of flag rows rejects, never reads as an empty table', async () => {
    stubFetch({ data: [row('ui-alpha', true)] })
    await expect(readAdminFlags(AUTH_HOST, SITE)).rejects.toThrow(AdminFlagsShapeError)
    stubFetch({ data: [row('ui-alpha', true)] })
    await expect(readAdminFlags(AUTH_HOST, SITE)).rejects.toThrow(/expected an array of flag rows, got object/)
    stubFetch(null)
    await expect(readAdminFlags(AUTH_HOST, SITE)).rejects.toThrow(/got null/)
    stubFetch([row('ui-alpha', true), 'ui-beta'])
    await expect(readAdminFlags(AUTH_HOST, SITE)).rejects.toThrow(/row 1 is not an object/)
    stubFetch([{ key: 'ui-alpha', description: 'x', enabled: 'true' }])
    await expect(readAdminFlags(AUTH_HOST, SITE)).rejects.toThrow(/row 0 \(ui-alpha\) has no boolean `enabled`/)
    stubFetch([{ description: 'x', enabled: true }])
    await expect(readAdminFlags(AUTH_HOST, SITE)).rejects.toThrow(/row 0 has no string `key`/)
  })
})

describe('FeatureFlagsProvider with adminApiBase', () => {
  it("gates on the admin site's enabled flags, read from the base given", async () => {
    const fetchMock = stubFetch([row('ui-alpha', true), row('ui-beta', false)])
    render(
      <FeatureFlagsProvider adminApiBase={AUTH_HOST} siteToken={SITE.siteToken}>
        <Probe flag="ui-alpha" />
        <Probe flag="ui-beta" />
      </FeatureFlagsProvider>,
    )
    await waitFor(() => expect(screen.getByTestId('ui-alpha')).toHaveTextContent('yes'))
    expect(screen.getByTestId('ui-beta')).toHaveTextContent('no')
    expect(fetchMock).toHaveBeenCalledTimes(1)
    expect(String(fetchMock.mock.calls[0]![0])).toBe(`${AUTH_HOST}${ADMIN_PATH}`)
  })

  // Case 2.7.6
  it('a failed admin read settles to no flags', async () => {
    stubFetch({}, 500)
    render(
      <FeatureFlagsProvider adminApiBase={AUTH_HOST} siteToken={SITE.siteToken}>
        <Probe flag="ui-alpha" />
      </FeatureFlagsProvider>,
    )
    await waitFor(() => expect(screen.getByTestId('ui-alpha')).toHaveTextContent('no'))
  })

  it('a malformed admin body settles to no flags, as a failed read does', async () => {
    stubFetch({ data: [row('ui-alpha', true)] })
    render(
      <FeatureFlagsProvider adminApiBase={AUTH_HOST} siteToken={SITE.siteToken}>
        <Probe flag="ui-alpha" />
      </FeatureFlagsProvider>,
    )
    await waitFor(() => expect(screen.getByTestId('ui-alpha')).toHaveTextContent('no'))
  })

  it("a new base drops the old base's answer and reads Fetching until the new one lands", async () => {
    let answerOther: (rows: unknown) => void = () => {}
    const otherAnswered = new Promise<unknown>((resolve) => {
      answerOther = resolve
    })
    const fetchMock = vi.fn(async (url: string, _init?: RequestInit) => {
      const body = String(url).startsWith(AUTH_HOST) ? [row('ui-alpha', true)] : await otherAnswered
      return new Response(JSON.stringify(body), { status: 200, headers: { 'content-type': 'application/json' } })
    })
    vi.stubGlobal('fetch', fetchMock)
    const { rerender } = render(
      <FeatureFlagsProvider adminApiBase={AUTH_HOST} siteToken={SITE.siteToken}>
        <Probe flag="ui-alpha" />
      </FeatureFlagsProvider>,
    )
    await waitFor(() => expect(screen.getByTestId('ui-alpha')).toHaveTextContent('yes'))

    rerender(
      <FeatureFlagsProvider adminApiBase={OTHER_HOST} siteToken={SITE.siteToken}>
        <Probe flag="ui-alpha" />
      </FeatureFlagsProvider>,
    )
    // The old base's Yes is not served for the new base while its read is in flight.
    expect(screen.getByTestId('ui-alpha')).toHaveTextContent('fetching')
    await waitFor(() => expect(fetchMock).toHaveBeenCalledTimes(2))
    expect(String(fetchMock.mock.calls[1]![0])).toBe(`https://other-auth.example.test${ADMIN_PATH}`)

    answerOther([row('ui-alpha', false)])
    await waitFor(() => expect(screen.getByTestId('ui-alpha')).toHaveTextContent('no'))
  })

  it('backendFlags={false} outranks adminApiBase: no read is made, and the set settles at once', async () => {
    const fetchMock = stubFetch([row('ui-alpha', true)])
    render(
      <FeatureFlagsProvider adminApiBase={AUTH_HOST} backendFlags={false} siteToken={SITE.siteToken}>
        <Probe flag="ui-alpha" />
      </FeatureFlagsProvider>,
    )
    await waitFor(() => expect(screen.getByTestId('ui-alpha')).toHaveTextContent('no'))
    expect(fetchMock).not.toHaveBeenCalled()
  })
})

describe("FeatureFlagsProvider without adminApiBase: the hub's read is unchanged", () => {
  // Case 2.7.7, 2.7.8
  it('reads the same /api/v1/feature_flags list, never the admin table', async () => {
    const fetchMock = stubFetch({
      object: 'list',
      data: [{ id: 1, key: 'probe_flag', enabled: true }],
      has_more: false,
      url: '/v1/feature_flags',
    })
    render(
      <FeatureFlagsProvider siteToken={SITE.siteToken}>
        <Probe flag="probe_flag" />
      </FeatureFlagsProvider>,
    )
    await waitFor(() => expect(screen.getByTestId('probe_flag')).toHaveTextContent('yes'))
    expect(fetchMock).toHaveBeenCalledTimes(1)
    const url = String(fetchMock.mock.calls[0]![0])
    expect(url).toContain('/api/v1/feature_flags')
    expect(url).not.toContain('scope=admin')
    expect(url).not.toContain(AUTH_HOST)
  })
})

describe('where the read lives', () => {
  // Case 2.7.9
  it('is in adh/src/flags/ and exported from the flags entry', () => {
    // `import.meta.dirname`, not `import.meta.url`: under jsdom the URL is not a file: URL.
    const source = readFileSync(resolve(import.meta.dirname, '../adminFlags.ts'), 'utf8')
    expect(source).toContain('scope=admin')
    expect(source).toContain('export async function readAdminFlags')
    expect(typeof readAdminFlags).toBe('function')
  })
})
