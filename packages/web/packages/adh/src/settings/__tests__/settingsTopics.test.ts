// @vitest-environment jsdom
/** The settings rail is ordered for a READER — alphabetically — which is a different
 *  question from where Settings opens. These cases hold those two apart, because the
 *  cheap way to write the default (`SETTINGS_TOPICS[0].id`) silently re-answers the
 *  second question every time someone renames a section.
 *
 *  The last two blocks are the registry's allowlist (`only`), which a host whose user owns only
 *  some sections (the admin console) narrows the rail with. The panels are replaced, as in
 *  supportAccessTopic.test.tsx: what is under test is which sections are listed and whether the
 *  support-grants read is made, not what each panel draws. */
import { describe, it, expect, afterEach, vi } from 'vitest'
import { cleanup, renderHook } from '@testing-library/react'

import {
  SETTINGS_TOPICS,
  DEFAULT_SETTINGS_TOPIC,
  resolveSettingsTopic,
} from '../topics'

const { grants } = vi.hoisted(() => ({
  grants: {
    current: { data: undefined as unknown, error: null as unknown },
    sides: [] as unknown[],
  },
}))

vi.mock('@adh-sdk/data/support', () => ({
  useSupportGrants: (side: unknown) => {
    grants.sides.push(side)
    return grants.current
  },
  isSupportOff: (e: unknown) =>
    typeof e === 'object' && e !== null && (e as { status?: number }).status === 404,
}))
vi.mock('@adh-sdk/support-access', () => ({ SupportAccessPane: () => null }))
vi.mock('next/navigation', () => ({ useRouter: () => ({ push: vi.fn() }) }))
vi.mock('@adh-sdk/account', () => ({
  SettingsLayout: () => null,
  AccountPanel: () => null,
  ArchivedPanel: () => null,
  ContactInfoPanel: () => null,
  NotificationsWorkspace: () => null,
  ProfilePanel: () => null,
  SecurityWorkspace: () => null,
  SubscriptionPanel: () => null,
}))
vi.mock('../AppearancePanel', () => ({ AppearancePanel: () => null }))
vi.mock('@adh-sdk/profile', () => ({
  UsagePanel: () => null,
  SocialLinksPanel: () => null,
  AddressesPanel: () => null,
}))
vi.mock('@adh-sdk/authentication', () => ({ TokensPanel: () => null }))
vi.mock('@adh-sdk/personas', () => ({ AssistantsPanel: () => null }))
vi.mock('@adh-sdk/api-explorer', () => ({ RecordApiButton: () => null }))

import { buildSettingsTopics, useSettingsTopics } from '../registry'

afterEach(() => {
  cleanup()
  grants.current = { data: undefined, error: null }
  grants.sides.length = 0
})

const idsOf = (topics: readonly { id: string }[]): string[] => topics.map((t) => t.id)

describe('SETTINGS_TOPICS', () => {
  it('is ordered alphabetically by label, the way the rail reads', () => {
    const labels = SETTINGS_TOPICS.map((t) => t.label)
    // Case-insensitive, because the rail is scanned by eye and "API tokens" sits between
    // "Addresses" and "Appearance" to a reader, not before all three the way ASCII sorts.
    const sorted = [...labels].sort((a, b) =>
      a.toLowerCase().localeCompare(b.toLowerCase()),
    )
    expect(labels).toEqual(sorted)
  })

  it('gives every section a distinct id, since the id is what the URL carries', () => {
    const ids = SETTINGS_TOPICS.map((t) => t.id)
    expect(new Set(ids).size).toBe(ids.length)
  })

  it('includes Hub Preferences, where the site-menu chord is set', () => {
    expect(SETTINGS_TOPICS).toContainEqual({ id: 'preferences', label: 'Hub Preferences' })
  })

  it('labels and ids are all non-empty', () => {
    for (const topic of SETTINGS_TOPICS) {
      expect(topic.id, JSON.stringify(topic)).not.toBe('')
      expect(topic.label, JSON.stringify(topic)).not.toBe('')
    }
  })
})

describe('DEFAULT_SETTINGS_TOPIC', () => {
  it('is Appearance', () => {
    expect(DEFAULT_SETTINGS_TOPIC).toBe('appearance')
  })

  it('is NOT whatever sorts first — the two coincided until the rail was alphabetized', () => {
    // Before the rail was sorted, Appearance was first and the default could be read off
    // the array without anyone noticing the conflation. Alphabetizing moved Account to the
    // front, so this is the assertion that fails if the shortcut is ever reintroduced.
    expect(SETTINGS_TOPICS[0].id).toBe('account')
    expect(DEFAULT_SETTINGS_TOPIC).not.toBe(SETTINGS_TOPICS[0].id)
  })

  it('names a section that actually exists', () => {
    expect(SETTINGS_TOPICS.map((t) => t.id)).toContain(DEFAULT_SETTINGS_TOPIC)
  })
})

describe('resolveSettingsTopic', () => {
  it('passes a known topic through untouched', () => {
    for (const topic of SETTINGS_TOPICS) {
      expect(resolveSettingsTopic(topic.id)).toBe(topic.id)
    }
  })

  it('clamps anything it does not recognize to the default', () => {
    // '' and undefined are the two shapes a missing query param arrives as; the rest are
    // a stale bookmark, a renamed section, and a hand-typed URL.
    for (const bad of ['', undefined, 'notebook', 'Appearance', 'preferences ']) {
      expect(resolveSettingsTopic(bad), JSON.stringify(bad)).toBe(DEFAULT_SETTINGS_TOPIC)
    }
  })

  it('takes no argument at all, which is how the overlay opens cold', () => {
    expect(resolveSettingsTopic()).toBe(DEFAULT_SETTINGS_TOPIC)
  })
})

describe('buildSettingsTopics: the `only` allowlist', () => {
  // Case 5.2.10 (several sections): the rail holds exactly the listed ones, in SETTINGS_TOPICS'
  // order whatever order the list is written in.
  it("`only` keeps the listed sections, in the registry's order", () => {
    const shown = idsOf(buildSettingsTopics({ only: ['usage', 'appearance', 'account'] }))
    expect(shown).toEqual(['account', 'appearance', 'usage'])
  })

  it('`only` with an id that `hidden` also names leaves it out', () => {
    const shown = idsOf(
      buildSettingsTopics({ only: ['appearance', 'support-access'], hidden: new Set(['support-access']) }),
    )
    expect(shown).toEqual(['appearance'])
  })

  it('no `only` lists all fifteen, as before', () => {
    const shown = idsOf(buildSettingsTopics())
    expect(shown).toHaveLength(15)
    expect(shown).toEqual(SETTINGS_TOPICS.map((t) => t.id))
  })

  // Case 5.2.9: one section.
  it('`only` with one section lists that section alone', () => {
    expect(idsOf(buildSettingsTopics({ only: ['appearance'] }))).toEqual(['appearance'])
  })

  // Case 5.2.11: an empty list is an empty rail, not a throw and not every section.
  it('`only` that is empty lists no sections and does not throw', () => {
    expect(() => buildSettingsTopics({ only: [] })).not.toThrow()
    expect(buildSettingsTopics({ only: [] })).toEqual([])
  })

  // Cases 5.2.3 to 5.2.7, at the registry: the console's list keeps every hub-account section out.
  it("`only: ['appearance']` leaves out every hub-account section", () => {
    const shown = idsOf(buildSettingsTopics({ only: ['appearance'] }))
    for (const t of SETTINGS_TOPICS.filter((x) => x.id !== 'appearance'))
      expect(shown, t.label).not.toContain(t.id)
  })
})

describe('useSettingsTopics: the `only` allowlist and the support-grants read', () => {
  // Cases 5.2.13 and 5.2.14: a list without Support access makes no support-grants read, so no
  // hub-account request is made, with or without a session, and there is no hub-account data
  // for a failed load to fall back to.
  it('`only` without Support access makes no support-grants read', () => {
    const { result } = renderHook(() => useSettingsTopics({ only: ['appearance'] }))
    expect(grants.sides.length).toBeGreaterThan(0)
    expect(grants.sides.every((side) => side === null)).toBe(true)
    expect(idsOf(result.current)).toEqual(['appearance'])
  })

  // Case 5.2.14: a failing support-grants read changes nothing about a list that left it out.
  it('`only` without Support access lists the same sections when the support read fails', () => {
    grants.current = { data: undefined, error: { status: 500 } }
    const { result } = renderHook(() => useSettingsTopics({ only: ['appearance'] }))
    expect(idsOf(result.current)).toEqual(['appearance'])
  })

  // Case 5.2.11: the hook, too, takes an empty list without a read and without a throw.
  it('`only` that is empty lists no sections and makes no support-grants read', () => {
    const { result } = renderHook(() => useSettingsTopics({ only: [] }))
    expect(result.current).toEqual([])
    expect(grants.sides.every((side) => side === null)).toBe(true)
  })

  it('`only` that lists Support access reads the account side, and hides it on a 404', () => {
    grants.current = { data: undefined, error: { status: 404 } }
    const { result } = renderHook(() => useSettingsTopics({ only: ['appearance', 'support-access'] }))
    expect(grants.sides.every((side) => side === 'account')).toBe(true)
    expect(idsOf(result.current)).toEqual(['appearance'])
  })

  it('no `only` reads the account side and lists all fifteen, as before', () => {
    const { result } = renderHook(() => useSettingsTopics())
    expect(grants.sides.length).toBeGreaterThan(0)
    expect(grants.sides.every((side) => side === 'account')).toBe(true)
    expect(idsOf(result.current)).toEqual(SETTINGS_TOPICS.map((t) => t.id))
  })
})
