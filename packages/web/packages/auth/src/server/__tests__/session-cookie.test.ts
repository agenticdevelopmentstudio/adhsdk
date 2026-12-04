// @vitest-environment node
import { describe, expect, it } from 'vitest'
import {
  HUB_SESSION_COOKIE_ATTRS,
  HUB_SESSION_COOKIE_LOCAL,
  HUB_SESSION_COOKIE_SECURE,
  hubSessionCookie,
  hubSessionCookieName,
  readHubSessionCookie,
} from '../session-cookie'
import * as serverEntry from '..'

const b64url = (json: string) =>
  btoa(String.fromCharCode(...new TextEncoder().encode(json)))
    .replace(/\+/g, '-')
    .replace(/\//g, '_')
    .replace(/=+$/, '')
const jwt = (claims: object) => `h.${b64url(JSON.stringify(claims))}.s`

const NOW = 1_700_000_000_000
const EXP_S = NOW / 1000 + 3600 // one hour of life left

/** A cookie jar holding exactly `cookies`, shaped like Next's `cookies()`. */
const jar = (cookies: Record<string, string>) => ({
  get: (name: string) => (name in cookies ? { value: cookies[name] as string } : undefined),
})

describe('hub session cookie', () => {
  it('is exported from @adh-sdk/auth/server', () => {
    expect(serverEntry.hubSessionCookie).toBe(hubSessionCookie)
    expect(serverEntry.readHubSessionCookie).toBe(readHubSessionCookie)
    expect(serverEntry.HUB_SESSION_COOKIE_SECURE).toBe('__Host-adh_hub_at')
    expect(serverEntry.HUB_SESSION_COOKIE_LOCAL).toBe('adh_hub_at')
    // The route confirms a POST through this header; the browser sync reads the same constant.
    expect(serverEntry.HUB_SESSION_OUTCOME_HEADER).toBe('X-Hub-Session')
  })

  it('names the cookie by scheme', () => {
    expect(hubSessionCookieName(true)).toBe(HUB_SESSION_COOKIE_SECURE)
    expect(hubSessionCookieName(false)).toBe(HUB_SESSION_COOKIE_LOCAL)
  })

  it('carries HttpOnly, SameSite=Lax and Path=/', () => {
    expect(HUB_SESSION_COOKIE_ATTRS).toEqual({ httpOnly: true, sameSite: 'lax', path: '/' })
  })

  it('sets Max-Age to the token life left, less 30 s', () => {
    const token = jwt({ sub: 'u1', exp: EXP_S })
    expect(hubSessionCookie(token, { secure: true, now: NOW })).toEqual({
      name: HUB_SESSION_COOKIE_SECURE,
      value: token,
      maxAge: 3600 - 30,
    })
    // Floors a fractional second before taking the skew off.
    expect(hubSessionCookie(token, { secure: false, now: NOW + 500 })?.maxAge).toBe(3599 - 30)
    expect(hubSessionCookie(token, { secure: false, now: NOW })?.name).toBe(HUB_SESSION_COOKIE_LOCAL)
  })

  it('is null when the token has expired, is inside the skew, or has no exp', () => {
    expect(hubSessionCookie(jwt({ exp: NOW / 1000 - 1 }), { secure: true, now: NOW })).toBeNull()
    expect(hubSessionCookie(jwt({ exp: NOW / 1000 + 30 }), { secure: true, now: NOW })).toBeNull()
    expect(hubSessionCookie(jwt({ exp: NOW / 1000 + 31 }), { secure: true, now: NOW })?.maxAge).toBe(1)
    expect(hubSessionCookie(jwt({ sub: 'u1' }), { secure: true, now: NOW })).toBeNull()
    expect(hubSessionCookie('opaque', { secure: true, now: NOW })).toBeNull()
  })

  it('reads the secure cookie into token, subject, tenant and exp', () => {
    const token = jwt({ sub: 'u1', ecosystem_id: 'e1', exp: EXP_S })
    expect(readHubSessionCookie(jar({ [HUB_SESSION_COOKIE_SECURE]: token }), NOW)).toEqual({
      token,
      subject: 'u1',
      tenantId: 'e1',
      exp: EXP_S * 1000,
    })
  })

  it('refuses the plain name unless allowed', () => {
    const token = jwt({ sub: 'u1', exp: EXP_S })
    const plain = jar({ [HUB_SESSION_COOKIE_LOCAL]: token })
    expect(readHubSessionCookie(plain, NOW)).toBeNull()
    expect(readHubSessionCookie(plain, NOW, { allowInsecureName: false })).toBeNull()
    expect(readHubSessionCookie(plain, NOW, { allowInsecureName: true })?.token).toBe(token)
  })

  it('prefers the secure name when both are present', () => {
    const secure = jwt({ sub: 'secure', exp: EXP_S })
    const plain = jwt({ sub: 'plain', exp: EXP_S })
    const both = jar({ [HUB_SESSION_COOKIE_SECURE]: secure, [HUB_SESSION_COOKIE_LOCAL]: plain })
    expect(readHubSessionCookie(both, NOW, { allowInsecureName: true })?.subject).toBe('secure')
  })

  it('refuses a missing, expired or malformed value', () => {
    expect(readHubSessionCookie(jar({}), NOW)).toBeNull()
    expect(readHubSessionCookie(jar({ [HUB_SESSION_COOKIE_SECURE]: '' }), NOW)).toBeNull()
    expect(
      readHubSessionCookie(jar({ [HUB_SESSION_COOKIE_SECURE]: jwt({ sub: 'u', exp: NOW / 1000 }) }), NOW),
    ).toBeNull()
    expect(readHubSessionCookie(jar({ [HUB_SESSION_COOKIE_SECURE]: jwt({ sub: 'u' }) }), NOW)).toBeNull()
    expect(readHubSessionCookie(jar({ [HUB_SESSION_COOKIE_SECURE]: 'garbage' }), NOW)).toBeNull()
    expect(readHubSessionCookie(jar({ [HUB_SESSION_COOKIE_SECURE]: 'h.!!!.s' }), NOW)).toBeNull()
  })
})
