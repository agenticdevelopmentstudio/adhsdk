import { describe, expect, it } from 'vitest'
import {
  decodeBase64UrlJson,
  jwtClaims,
  tokenExpiresAtMs,
  tokenSubject,
  tokenTenantId,
} from '../jwt-claims'
import { decodeBase64UrlJson as fromTokens } from '../tokens'
import * as serverEntry from '../server'

/** base64url of the UTF-8 encoding — what a backend mints (`btoa` alone throws above 0xFF). */
const b64url = (json: string) =>
  btoa(String.fromCharCode(...new TextEncoder().encode(json)))
    .replace(/\+/g, '-')
    .replace(/\//g, '_')
    .replace(/=+$/, '')
const jwt = (claims: object) => `h.${b64url(JSON.stringify(claims))}.s`

describe('jwt-claims', () => {
  it('is the one copy of the decode: tokens.ts and the server entry re-export it', () => {
    expect(fromTokens).toBe(decodeBase64UrlJson)
    expect(serverEntry.decodeBase64UrlJson).toBe(decodeBase64UrlJson)
    expect(serverEntry.jwtClaims).toBe(jwtClaims)
    expect(serverEntry.tokenSubject).toBe(tokenSubject)
    expect(serverEntry.tokenTenantId).toBe(tokenTenantId)
    expect(serverEntry.tokenExpiresAtMs).toBe(tokenExpiresAtMs)
  })

  it('decodes the claims of a three-part token, multi-byte claims included', () => {
    expect(jwtClaims(jwt({ sub: 'u1', name: '東京 José' }))).toEqual({ sub: 'u1', name: '東京 José' })
  })

  it('is null for an absent, two-part, four-part or undecodable token', () => {
    expect(jwtClaims(null)).toBeNull()
    expect(jwtClaims(undefined)).toBeNull()
    expect(jwtClaims('')).toBeNull()
    expect(jwtClaims('opaque')).toBeNull()
    expect(jwtClaims(`h.${b64url('{"sub":"u"}')}`)).toBeNull()
    expect(jwtClaims(`h.${b64url('{"sub":"u"}')}.s.x`)).toBeNull()
    expect(jwtClaims('h.!!!.s')).toBeNull()
    expect(jwtClaims(`h.${b64url('[1,2]')}.s`)).toBeNull()
    expect(jwtClaims(`h.${b64url('"text"')}.s`)).toBeNull()
  })

  it('reads the subject, and only a non-empty string one', () => {
    expect(tokenSubject(jwt({ sub: 'u1' }))).toBe('u1')
    expect(tokenSubject(jwt({ sub: 7 }))).toBeNull()
    expect(tokenSubject(jwt({ sub: '' }))).toBeNull()
    expect(tokenSubject(jwt({}))).toBeNull()
    expect(tokenSubject('garbage')).toBeNull()
  })

  it('reads the tenant as ecosystem_id, then tenant_id, then project_id', () => {
    expect(tokenTenantId(jwt({ ecosystem_id: 'e1', tenant_id: 't1', project_id: 'p1' }))).toBe('e1')
    expect(tokenTenantId(jwt({ tenant_id: 't1', project_id: 'p1' }))).toBe('t1')
    expect(tokenTenantId(jwt({ project_id: 'p1' }))).toBe('p1')
    expect(tokenTenantId(jwt({ sub: 'u1' }))).toBeNull()
    expect(tokenTenantId(null)).toBeNull()
    expect(tokenTenantId('garbage')).toBeNull()
  })

  it('reads exp as milliseconds, and null when it is missing or not a number', () => {
    expect(tokenExpiresAtMs(jwt({ exp: 1_700_000_000 }))).toBe(1_700_000_000_000)
    expect(tokenExpiresAtMs(jwt({ sub: 'u' }))).toBeNull()
    expect(tokenExpiresAtMs(jwt({ exp: '1700000000' }))).toBeNull()
    expect(tokenExpiresAtMs('h.!!!.s')).toBeNull()
    expect(tokenExpiresAtMs(null)).toBeNull()
  })
})
