// ownerSiteAt and ownerSitesBySlug: which row an address names when one list holds a slug twice.
import { describe, expect, it } from 'vitest'
import { ownerSiteAt, ownerSitesBySlug, pathElsewhere } from '../owner-site-pick'
import type { AdhOwnerSite } from '../wire'

function row(id: string, slug: string, ecosystem: string | null): AdhOwnerSite {
  return {
    id,
    owner: { kind: 'organization', handle: 'acme' },
    address: ecosystem === null ? undefined : { ecosystem, site: slug, path: `/${ecosystem}/sites/${slug}` },
    slug,
    title: id,
    description: null,
    templateKey: null,
    themeKey: null,
    colorMode: 'system',
    visibility: 'public',
    state: 'active',
    revision: 1,
    updatedAt: null,
    canManage: false,
  }
}

describe('ownerSiteAt', () => {
  it("names the owner's own site, whatever comes first in the list", () => {
    const elsewhere = row('a', 'docs', 'acme-docs')
    const here = row('b', 'docs', 'acme')
    expect(ownerSiteAt([elsewhere, here], 'acme', 'docs')).toEqual({ site: here, movedTo: null })
    expect(ownerSiteAt([here, elsewhere], 'acme', 'docs')).toEqual({ site: here, movedTo: null })
  })

  it('names a site of another ecosystem, with its address, only when the owner holds no such slug', () => {
    const elsewhere = row('a', 'docs', 'acme-docs')
    expect(ownerSiteAt([elsewhere, row('b', 'status', 'acme')], 'acme', 'docs')).toEqual({
      site: elsewhere,
      movedTo: '/acme-docs/sites/docs',
    })
  })

  it('takes a row with no address as served where it was asked for', () => {
    const old = row('a', 'docs', null)
    expect(ownerSiteAt([old], 'acme', 'docs')).toEqual({ site: old, movedTo: null })
  })

  it('compares the handle without case, as the backend stores it lowercase', () => {
    const here = row('b', 'docs', 'acme')
    expect(ownerSiteAt([here], 'Acme', 'docs')).toEqual({ site: here, movedTo: null })
    // Either side may carry a capital: the address's handle is matched without case too.
    const mixed = row('c', 'docs', 'Acme')
    expect(ownerSiteAt([mixed], 'acme', 'docs')).toEqual({ site: mixed, movedTo: null })
  })

  it('answers nothing for a slug the list does not hold, or a list not yet read', () => {
    expect(ownerSiteAt([row('a', 'docs', 'acme')], 'acme', 'nope')).toEqual({ site: undefined, movedTo: null })
    expect(ownerSiteAt(undefined, 'acme', 'docs')).toEqual({ site: undefined, movedTo: null })
  })
})

describe('pathElsewhere', () => {
  it("answers a site's path only when its address names another handle, compared without case", () => {
    expect(pathElsewhere(row('a', 'docs', 'acme-docs'), 'acme')).toBe('/acme-docs/sites/docs')
    expect(pathElsewhere(row('b', 'docs', 'Acme'), 'acme')).toBeNull()
    expect(pathElsewhere(row('c', 'docs', 'acme'), 'ACME')).toBeNull()
    expect(pathElsewhere(row('d', 'docs', null), 'acme')).toBeNull()
    expect(pathElsewhere(null, 'acme')).toBeNull()
  })
})

describe('ownerSitesBySlug', () => {
  it("keeps one row per slug, the owner's own first, in the list's order", () => {
    const elsewhere = row('a', 'docs', 'acme-docs')
    const here = row('b', 'docs', 'acme')
    const status = row('c', 'status', 'acme-status')
    const twin = row('d', 'status', 'acme-other')
    expect(ownerSitesBySlug([elsewhere, here, status, twin], 'acme')).toEqual([here, status])
  })
})
