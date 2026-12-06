// @vitest-environment jsdom
import { act, cleanup, fireEvent, render, screen } from '@testing-library/react'
import { afterEach, describe, expect, it, vi } from 'vitest'
import { readFileSync } from 'node:fs'
import { fileURLToPath } from 'node:url'
import { useSettingsDirty } from '@adh-sdk/resource'
import { confirmNavigation } from '@adh-sdk/ui/lib/navigation-guard'
import { UserSettingsOverlay, UserSettingsSections } from '../UserSettingsOverlay'

// The settings sections drawn in place (the admin console's /me/settings mounts this), and the
// proof that they and the dialog are ONE copy. The registry's topic list is replaced: the real one
// is every settings panel and the calls each makes. What is under test is the assembly: the
// registry's sections, the default one first, the unsaved-changes gate, and no dialog.
// SettingsLayout and SettingsDirtyProvider are the real ones. The mocks are split and spelled as
// userSettingsOverlay.test.tsx explains.
afterEach(cleanup)

vi.mock('next/navigation', () => ({ useRouter: () => ({ push: vi.fn() }) }))

const registry = vi.hoisted(() => ({
  topics: [] as { id: string; label: string; href: string; content: unknown }[],
}))

vi.mock('../registry', async (importOriginal) => ({
  ...(await importOriginal<typeof import('../registry')>()),
  useSettingsTopics: () => registry.topics,
  visibleTopicId: (topics: readonly { id: string }[], id: string) =>
    topics.some((t) => t.id === id) ? id : 'a',
}))
vi.mock('@adh-sdk/adh/settings/topics', () => ({ DEFAULT_SETTINGS_TOPIC: 'a' }))

function PanelA() {
  const { reportDirty } = useSettingsDirty()
  return (
    <div>
      <p>Topic A content</p>
      <button type="button" onClick={() => reportDirty('a', true)}>
        Edit A
      </button>
    </div>
  )
}

const TOPICS = [
  { id: 'a', label: 'Topic A', href: '/a', content: <PanelA /> },
  { id: 'b', label: 'Topic B', href: '/b', content: <div>Topic B content</div> },
  { id: 'c', label: 'Topic C', href: '/c', content: <div>Topic C content</div> },
]

const show = (topics = TOPICS) => {
  registry.topics = topics
  return render(<UserSettingsSections />)
}

const makeDirty = (): void => {
  fireEvent.click(screen.getByRole('button', { name: 'Edit A' }))
}

/** The section rows the surface lists, by label, in order. */
const sectionLabels = (root: ParentNode): string[] =>
  Array.from(root.querySelectorAll('button'))
    .map((b) => b.textContent?.trim() ?? '')
    .filter((label) => label.startsWith('Topic '))

const source = readFileSync(fileURLToPath(new URL('../UserSettingsOverlay.tsx', import.meta.url)), 'utf8')

describe('UserSettingsSections: the settings, in place', () => {
  it('draws no dialog', () => {
    show()
    expect(screen.queryByRole('dialog')).toBeNull()
    expect(document.querySelector('[aria-modal]')).toBeNull()
    expect(screen.queryByText('User Settings')).toBeNull()
    expect(screen.queryByRole('button', { name: 'Close' })).toBeNull()
  })

  it('opens on the default section, as the dialog does', () => {
    show()
    expect(screen.getByText('Topic A content')).toBeTruthy()
    expect(screen.queryByText('Topic B content')).toBeNull()
  })

  // The sections the dialog shows, none missing and none added: what the registry's
  // useSettingsTopics returns, in the registry's order.
  it("lists exactly the registry's sections, in the registry's order", () => {
    const { container } = show()
    expect(sectionLabels(container)).toEqual(['Topic A', 'Topic B', 'Topic C'])
  })

  it('lists fewer when the registry does: a section the backend hides is not offered', () => {
    const { container } = show(TOPICS.slice(0, 2))
    expect(sectionLabels(container)).toEqual(['Topic A', 'Topic B'])
  })

  it('switches section in place when nothing is dirty', () => {
    show()
    fireEvent.click(screen.getByRole('button', { name: 'Topic B' }))
    expect(screen.getByText('Topic B content')).toBeTruthy()
    expect(screen.queryByRole('button', { name: 'Discard' })).toBeNull()
  })

  it('holds a dirty section switch behind the unsaved-changes alert', () => {
    show()
    makeDirty()
    fireEvent.click(screen.getByRole('button', { name: 'Topic B' }))
    expect(screen.queryByText('Topic B content')).toBeNull()
    expect(screen.getByText('Topic A content')).toBeTruthy()
    expect(screen.getByRole('button', { name: 'Discard' })).toBeTruthy()
    expect(screen.getByRole('button', { name: 'Stay' })).toBeTruthy()
  })

  it('Discard goes on to the new section', () => {
    show()
    makeDirty()
    fireEvent.click(screen.getByRole('button', { name: 'Topic B' }))
    fireEvent.click(screen.getByRole('button', { name: 'Discard' }))
    expect(screen.getByText('Topic B content')).toBeTruthy()
  })

  it('Stay keeps the section and its edits', () => {
    show()
    makeDirty()
    fireEvent.click(screen.getByRole('button', { name: 'Topic B' }))
    fireEvent.click(screen.getByRole('button', { name: 'Stay' }))
    expect(screen.queryByRole('button', { name: 'Discard' })).toBeNull()
    expect(screen.getByText('Topic A content')).toBeTruthy()
  })

  it('does not raise the alert for the section already shown', () => {
    show()
    makeDirty()
    fireEvent.click(screen.getByRole('button', { name: 'Topic A' }))
    expect(screen.queryByRole('button', { name: 'Discard' })).toBeNull()
    expect(screen.getByText('Topic A content')).toBeTruthy()
  })

  // Edits here are what a host's one guard asks about. A host that awaits confirmNavigation()
  // before it navigates or signs out (the admin rail, its Sign out row) is answered at once while
  // the surface is clean, and held behind the prompt while it is dirty.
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
    expect(screen.getByText('Topic A content')).toBeTruthy()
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

describe('the dialog and the in-place view are one copy of the sections', () => {
  // Each of these is the sections' logic. Written once, in useSettingsSections, they cannot
  // differ between the two surfaces; a second occurrence is a second copy coming back.
  it.each([
    ['the registry read', /useSettingsTopics\(\)/g],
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
    expect(source.match(/= useSettingsSections\(\)/g)).toHaveLength(2)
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
    fireEvent.click(screen.getByRole('button', { name: 'Topic B' }))
    expect(screen.getByText('Topic B content')).toBeTruthy()
    rerender(<UserSettingsOverlay open={false} onOpenChange={vi.fn()} />)
    rerender(<UserSettingsOverlay open onOpenChange={vi.fn()} />)
    expect(screen.getByText('Topic A content')).toBeTruthy()
    expect(screen.queryByText('Topic B content')).toBeNull()
  })
})
