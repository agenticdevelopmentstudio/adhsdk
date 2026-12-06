// @vitest-environment jsdom
import { act, cleanup, fireEvent, render, screen } from '@testing-library/react'
import { afterEach, describe, expect, it, vi } from 'vitest'
import { readFileSync } from 'node:fs'
import { resolve } from 'node:path'
import { useSettingsDirty } from '@adh-sdk/resource'
import { confirmNavigation } from '@adh-sdk/ui/lib/navigation-guard'
import { UserSettingsOverlay, UserSettingsSections } from '../UserSettingsOverlay'
import type { SettingsTopicId } from '../topics'

// The settings sections drawn in place (the admin console's /me/settings mounts this), and the
// proof that they and the dialog are ONE copy. What is under test is the assembly: the registry's
// sections, the one opened first, the unsaved-changes gate, no dialog, and the optional
// allowlist (`sections`) a host narrows them with.
//
// The registry decides WHICH sections are listed, for real: the mocked useSettingsTopics calls the
// real one (with the same `only`) and keeps the fixtures whose ids it returned, so the filtering,
// the order and the support-grants read are the registry's own. Only what each section DRAWS is
// replaced, by the light fixtures below: the real panels are every settings panel and the calls
// each makes. The ids are the registry's real ids, and the default section is the real one
// (Appearance). SettingsLayout and SettingsDirtyProvider are the real ones. The mocks are split
// and spelled as userSettingsOverlay.test.tsx explains.
afterEach(() => {
  cleanup()
  grants.current = { data: undefined, error: null }
  grants.sides.length = 0
  registry.only.length = 0
})

vi.mock('next/navigation', () => ({ useRouter: () => ({ push: vi.fn() }) }))

const { grants, registry } = vi.hoisted(() => ({
  grants: {
    current: { data: undefined as unknown, error: null as unknown },
    /** Every side useSupportGrants was asked for; `null` is no read. */
    sides: [] as unknown[],
  },
  registry: {
    topics: [] as { id: string; label: string; href: string; content: unknown }[],
    /** Every `only` the sections handed the registry. */
    only: [] as unknown[],
  },
}))

vi.mock('@adh-sdk/data/support', async (importOriginal) => ({
  ...(await importOriginal<typeof import('@adh-sdk/data/support')>()),
  useSupportGrants: (side: unknown) => {
    grants.sides.push(side)
    return grants.current
  },
  isSupportOff: (e: unknown) =>
    typeof e === 'object' && e !== null && (e as { status?: number }).status === 404,
}))

vi.mock('../registry', async (importOriginal) => {
  const actual = await importOriginal<typeof import('../registry')>()
  return {
    ...actual,
    useSettingsTopics: (opts?: Parameters<typeof actual.useSettingsTopics>[0]) => {
      registry.only.push(opts?.only)
      const listed = new Set(actual.useSettingsTopics(opts).map((t) => t.id))
      return registry.topics.filter((t) => listed.has(t.id))
    },
  }
})

function AppearanceFixture() {
  const { reportDirty } = useSettingsDirty()
  return (
    <div>
      <p>Appearance content</p>
      <button type="button" onClick={() => reportDirty('appearance', true)}>
        Edit Appearance
      </button>
    </div>
  )
}

// In the registry's order (SETTINGS_TOPICS is alphabetical by label).
const TOPICS = [
  { id: 'account', label: 'Account', href: '/settings/account', content: <div>Account content</div> },
  { id: 'appearance', label: 'Appearance', href: '/settings/appearance', content: <AppearanceFixture /> },
  { id: 'security', label: 'Security', href: '/settings/security', content: <div>Security content</div> },
  {
    id: 'support-access',
    label: 'Support access',
    href: '/settings/support-access',
    content: <div>Support access content</div>,
  },
]
const LABELS = new Set(TOPICS.map((t) => t.label))

const show = (sections?: readonly SettingsTopicId[]) => {
  registry.topics = TOPICS
  return render(sections === undefined ? <UserSettingsSections /> : <UserSettingsSections sections={sections} />)
}

const makeDirty = (): void => {
  fireEvent.click(screen.getByRole('button', { name: 'Edit Appearance' }))
}

/** The section rows the surface lists, by label, in order. */
const sectionLabels = (root: ParentNode): string[] =>
  Array.from(root.querySelectorAll('button'))
    .map((b) => b.textContent?.trim() ?? '')
    .filter((label) => LABELS.has(label))

// Read by path, not by `new URL(..., import.meta.url)`: under jsdom that URL is not file:,
// and fileURLToPath throws before any test runs (the workspaceBarLayout.test.tsx idiom).
const source = readFileSync(resolve(import.meta.dirname, '../UserSettingsOverlay.tsx'), 'utf8')

describe('UserSettingsSections: the settings, in place', () => {
  // Case 5.2.1: the sections are drawn in place, not in a dialog.
  it('draws no dialog', () => {
    show()
    expect(screen.queryByRole('dialog')).toBeNull()
    expect(document.querySelector('[aria-modal]')).toBeNull()
    expect(screen.queryByText('User Settings')).toBeNull()
    expect(screen.queryByRole('button', { name: 'Close' })).toBeNull()
  })

  it('opens on the default section, as the dialog does', () => {
    show()
    expect(screen.getByText('Appearance content')).toBeTruthy()
    expect(screen.queryByText('Account content')).toBeNull()
  })

  // The sections the dialog shows, none missing and none added: what the registry's
  // useSettingsTopics returns, in the registry's order.
  it("lists exactly the registry's sections, in the registry's order", () => {
    const { container } = show()
    expect(sectionLabels(container)).toEqual(['Account', 'Appearance', 'Security', 'Support access'])
  })

  it('lists fewer when the registry does: a section the backend hides is not offered', () => {
    grants.current = { data: undefined, error: { status: 404 } }
    const { container } = show()
    expect(sectionLabels(container)).toEqual(['Account', 'Appearance', 'Security'])
  })

  it('switches section in place when nothing is dirty', () => {
    show()
    fireEvent.click(screen.getByRole('button', { name: 'Security' }))
    expect(screen.getByText('Security content')).toBeTruthy()
    expect(screen.queryByRole('button', { name: 'Discard' })).toBeNull()
  })

  it('holds a dirty section switch behind the unsaved-changes alert', () => {
    show()
    makeDirty()
    fireEvent.click(screen.getByRole('button', { name: 'Security' }))
    expect(screen.queryByText('Security content')).toBeNull()
    expect(screen.getByText('Appearance content')).toBeTruthy()
    expect(screen.getByRole('button', { name: 'Discard' })).toBeTruthy()
    expect(screen.getByRole('button', { name: 'Stay' })).toBeTruthy()
  })

  it('Discard goes on to the new section', () => {
    show()
    makeDirty()
    fireEvent.click(screen.getByRole('button', { name: 'Security' }))
    fireEvent.click(screen.getByRole('button', { name: 'Discard' }))
    expect(screen.getByText('Security content')).toBeTruthy()
  })

  it('Stay keeps the section and its edits', () => {
    show()
    makeDirty()
    fireEvent.click(screen.getByRole('button', { name: 'Security' }))
    fireEvent.click(screen.getByRole('button', { name: 'Stay' }))
    expect(screen.queryByRole('button', { name: 'Discard' })).toBeNull()
    expect(screen.getByText('Appearance content')).toBeTruthy()
  })

  it('does not raise the alert for the section already shown', () => {
    show()
    makeDirty()
    fireEvent.click(screen.getByRole('button', { name: 'Appearance' }))
    expect(screen.queryByRole('button', { name: 'Discard' })).toBeNull()
    expect(screen.getByText('Appearance content')).toBeTruthy()
  })

  // Edits here are what a host's one guard asks about. A host that awaits confirmNavigation()
  // before it navigates or signs out is answered at once while the surface is clean, and held
  // behind the prompt while it is dirty.
  it('answers confirmNavigation() at once while clean', async () => {
    show()
    await expect(confirmNavigation()).resolves.toBe(true)
  })

  it('holds confirmNavigation() behind the unsaved-changes prompt while dirty, and Stay refuses it', async () => {
    show()
    makeDirty()
    let answer: boolean | undefined
    await act(async () => {
      void confirmNavigation().then((ok) => {
        answer = ok
      })
    })
    expect(answer).toBeUndefined()
    await act(async () => {
      fireEvent.click(screen.getByRole('button', { name: 'Stay' }))
    })
    expect(answer).toBe(false)
    expect(screen.getByText('Appearance content')).toBeTruthy()
  })

  it('lets confirmNavigation() through once the operator discards', async () => {
    show()
    makeDirty()
    let answer: boolean | undefined
    await act(async () => {
      void confirmNavigation().then((ok) => {
        answer = ok
      })
    })
    await act(async () => {
      fireEvent.click(screen.getByRole('button', { name: 'Discard' }))
    })
    expect(answer).toBe(true)
  })
})

// The allowlist a host narrows the sections with (the admin console hands it Appearance alone).
describe('UserSettingsSections: the sections allowlist', () => {
  // Cases 5.2.2 and 5.2.9: the console's one section, and nothing else.
  it('given sections, lists exactly those', () => {
    const { container } = show(['appearance'])
    expect(sectionLabels(container)).toEqual(['Appearance'])
    expect(registry.only.every((only) => JSON.stringify(only) === '["appearance"]')).toBe(true)
  })

  // Case 5.2.10: several sections, listed exactly and in the registry's order, whatever order the
  // host wrote them in.
  it("given several sections, lists exactly those, in the registry's order", () => {
    const { container } = show(['security', 'appearance', 'account'])
    expect(sectionLabels(container)).toEqual(['Account', 'Appearance', 'Security'])
    expect(screen.getByText('Appearance content')).toBeTruthy()
  })

  // Cases 5.2.3 to 5.2.7: a hub-account section the host did not list is never drawn, as a row or
  // as a pane.
  it('given sections, draws no section it was not given', () => {
    const { container } = show(['appearance'])
    for (const label of ['Account', 'Security', 'Support access']) {
      expect(sectionLabels(container), label).not.toContain(label)
      expect(screen.queryByText(`${label} content`), label).toBeNull()
    }
  })

  // Case 5.2.13: with Appearance alone nothing asks for the hub account, so a missing session has
  // nothing to fail on.
  it('given sections without Support access, makes no support-grants read', () => {
    show(['appearance'])
    expect(grants.sides.length).toBeGreaterThan(0)
    expect(grants.sides.every((side) => side === null)).toBe(true)
  })

  // Case 5.2.14: a failing hub-account read cannot reach a list that left it out: the pane still
  // draws Appearance and no hub-account section stands in for it.
  it('given sections without Support access, a failing support read changes nothing', () => {
    grants.current = { data: undefined, error: { status: 500 } }
    const { container } = show(['appearance'])
    expect(sectionLabels(container)).toEqual(['Appearance'])
    expect(screen.getByText('Appearance content')).toBeTruthy()
    expect(screen.queryByText('Support access content')).toBeNull()
  })

  it("given sections without the default, opens on the rail's first section", () => {
    const { container } = show(['account', 'security'])
    expect(sectionLabels(container)).toEqual(['Account', 'Security'])
    expect(screen.getByText('Account content')).toBeTruthy()
    expect(screen.queryByText('Appearance content')).toBeNull()
  })

  // The opening section is the first one the rail DRAWS, in the registry's order, not the first
  // the host happened to write.
  it("given sections without the default in another order, opens on the rail's first, not the list's", () => {
    const { container } = show(['security', 'account'])
    expect(sectionLabels(container)).toEqual(['Account', 'Security'])
    expect(screen.getByText('Account content')).toBeTruthy()
    expect(screen.queryByText('Security content')).toBeNull()
  })

  // A listed section the registry hides (Support access with its switch off) is never the one the
  // surface opens on: it opens on the first section the rail still shows, not on an empty pane.
  it('given a first-listed section the backend hides, opens on the first section still shown', () => {
    grants.current = { data: undefined, error: { status: 404 } }
    const { container } = show(['support-access', 'security'])
    expect(sectionLabels(container)).toEqual(['Security'])
    expect(screen.getByText('Security content')).toBeTruthy()
    expect(screen.queryByText('Support access content')).toBeNull()
  })

  it('given sections that list Support access, reads support grants for the account', () => {
    show(['appearance', 'support-access'])
    expect(grants.sides.every((side) => side === 'account')).toBe(true)
  })

  it("given no sections, lists the registry's sections and reads support grants, as before", () => {
    const { container } = show()
    expect(sectionLabels(container)).toEqual(['Account', 'Appearance', 'Security', 'Support access'])
    expect(grants.sides.length).toBeGreaterThan(0)
    expect(grants.sides.every((side) => side === 'account')).toBe(true)
    expect(registry.only.every((only) => only === undefined)).toBe(true)
  })

  // Case 5.2.11: an empty list lists no sections and says so in one plain line, rather than an
  // empty rail beside an empty pane; nothing breaks.
  it('given an empty list, lists no sections and says there are none', () => {
    expect(() => show([])).not.toThrow()
    expect(screen.getByTestId('settings-sections')).toBeTruthy()
    expect(sectionLabels(document.body)).toEqual([])
    for (const t of TOPICS) expect(screen.queryByText(`${t.label} content`), t.label).toBeNull()
    expect(screen.getByTestId('settings-sections-empty')).toBeTruthy()
    expect(screen.getByText('No settings here.')).toBeTruthy()
    expect(grants.sides.every((side) => side === null)).toBe(true)
  })

  // A list whose every section the backend hides is an empty rail too, and says so the same way.
  it('given a list whose every section the backend hides, says there are none', () => {
    grants.current = { data: undefined, error: { status: 404 } }
    show(['support-access'])
    expect(sectionLabels(document.body)).toEqual([])
    expect(screen.queryByText('Support access content')).toBeNull()
    expect(screen.getByText('No settings here.')).toBeTruthy()
  })

  it('given sections the rail draws, shows no empty state', () => {
    show(['appearance'])
    expect(screen.queryByTestId('settings-sections-empty')).toBeNull()
  })
})

describe('the dialog and the in-place view are one copy of the sections', () => {
  // Each of these is the sections' logic. Written once, in useSettingsSections, they cannot
  // differ between the two surfaces; a second occurrence is a second copy coming back.
  it.each([
    ['the registry read', /useSettingsTopics\(/g],
    ['the visible-section rule', /visibleTopicId\(/g],
    ['the dirty read', /useSettingsDirty\(\)/g],
    ['the unsaved-changes gate', /useExitGate\(/g],
    ['the layout', /<SettingsLayout\b/g],
    ['the alert', /<UnsavedChangesAlert\b/g],
    ['the same-section guard', /if \(t\.id === shown\) return/g],
  ])('%s is written once', (_what, pattern) => {
    expect(source.match(pattern)).toHaveLength(1)
  })

  it('both surfaces are drawn from that one hook', () => {
    expect(source.match(/= useSettingsSections\(/g)).toHaveLength(2)
  })

  it('the dialog lists the sections the in-place view lists', () => {
    const inPlace = sectionLabels(show().container)
    cleanup()
    render(<UserSettingsOverlay open onOpenChange={vi.fn()} />)
    expect(sectionLabels(screen.getByRole('dialog'))).toEqual(inPlace)
  })

  // The dialog's own rule, kept through the move to the shared hook: every open starts on the
  // default section, whatever was showing when it closed.
  it('the dialog reopens on the default section', () => {
    registry.topics = TOPICS
    const { rerender } = render(<UserSettingsOverlay open onOpenChange={vi.fn()} />)
    fireEvent.click(screen.getByRole('button', { name: 'Security' }))
    expect(screen.getByText('Security content')).toBeTruthy()
    rerender(<UserSettingsOverlay open={false} onOpenChange={vi.fn()} />)
    rerender(<UserSettingsOverlay open onOpenChange={vi.fn()} />)
    expect(screen.getByText('Appearance content')).toBeTruthy()
    expect(screen.queryByText('Security content')).toBeNull()
  })
})
