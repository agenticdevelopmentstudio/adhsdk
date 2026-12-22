import { afterEach, describe, expect, it, vi } from 'vitest'
import { SITE_TOKEN_HEADER, siteTokenFromEnv, withSiteToken } from '../site-token'
import * as clientEntry from '../client'
import * as serverEntry from '../server'

afterEach(() => {
  vi.unstubAllEnvs()
})

describe('site-token', () => {
  it('withSiteToken sets the header and keeps the init and its other headers', () => {
    const init = withSiteToken({ cache: 'no-store', headers: { accept: 'application/json' } }, ' adhst_x ')
    const headers = new Headers(init.headers)
    expect(headers.get(SITE_TOKEN_HEADER)).toBe('adhst_x')
    expect(headers.get('accept')).toBe('application/json')
    expect(init.cache).toBe('no-store')
  })

  it('withSiteToken throws on a blank token rather than sending an empty header', () => {
    expect(() => withSiteToken({}, '  ')).toThrow(/empty/)
  })

  it('siteTokenFromEnv reads NEXT_PUBLIC_ADH_SITE_TOKEN and treats blank as unset', () => {
    vi.stubEnv('NEXT_PUBLIC_ADH_SITE_TOKEN', ' adhst_env ')
    expect(siteTokenFromEnv()).toBe('adhst_env')
    vi.stubEnv('NEXT_PUBLIC_ADH_SITE_TOKEN', '   ')
    expect(siteTokenFromEnv()).toBeUndefined()
  })

  it('the client and the server entries export the same helpers', () => {
    expect(serverEntry.withSiteToken).toBe(withSiteToken)
    expect(serverEntry.siteTokenFromEnv).toBe(siteTokenFromEnv)
    expect(serverEntry.SITE_TOKEN_HEADER).toBe(SITE_TOKEN_HEADER)
    expect(clientEntry.withSiteToken).toBe(withSiteToken)
    expect(clientEntry.siteTokenFromEnv).toBe(siteTokenFromEnv)
    expect(clientEntry.SITE_TOKEN_HEADER).toBe(SITE_TOKEN_HEADER)
  })
})
