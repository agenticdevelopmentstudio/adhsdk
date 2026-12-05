// @vitest-environment jsdom
import { describe, it, expect, vi, beforeEach, afterEach } from 'vitest'
import { render, cleanup, waitFor, fireEvent, screen } from '@testing-library/react'
import type { ReactNode } from 'react'
import type {
  PopoverClose,
  PopoverEntry,
  PopoverItem,
  PopoverListEntry,
  PopoverNotice,
} from '@adh-sdk/adh/header'

// The signed-in header's switcher. What it owes is data-shaped — which rows, which one is current,
// what the trigger says, and WHERE a pick goes — so the popover engine is replaced by a spy that
// records its props. The engine's own search/keyboard behaviour is the site menu's, and is covered
// there; re-testing it through this caller would pin two things to one fixture.

const push = vi.fn()
vi.mock('next/navigation', () => ({
  usePathname: () => '/mine/llm-providers',
  useRouter: () => ({ push }),
}))

const seen: { current: Record<string, unknown> | null } = { current: null }
vi.mock('@adh-sdk/adh/header', async (importOriginal) => ({
  ...(await importOriginal<typeof import('@adh-sdk/adh/header')>()),
  NavigationPopover: (props: Record<string, unknown>) => {
    seen.current = props
    return null
  },
}))

import { WorkspaceMenu } from '../WorkspaceMenu'
import type { MenuWorkspace } from '../workspaces-menu'
import { ADMIN_SITE_IDS } from '@adh-sdk/adh-registry'
import { ADMIN_CONSOLE_SITE_ID } from '../WorkspaceMenu'

const WORKSPACES: MenuWorkspace[] = [
  { id: 'individual:mine', label: 'Mike Fullerton', href: '/mine', current: true },
  { id: 'organization:temporal', label: 'Temporal', href: '/temporal' },
]

function props(): {
  entries: PopoverListEntry[]
  triggerContent: ReactNode
  triggerLabel: string
  onChoose: (item: PopoverItem) => void
  sectionLabels: Record<number, string>
  commandTrailing?: (api: { close: PopoverClose }) => ReactNode
} {
  if (!seen.current) throw new Error('NavigationPopover never rendered')
  return seen.current as never
}

function workspaceItems(): PopoverItem[] {
  return props()
    .entries.filter((e): e is Extract<PopoverEntry, { kind: 'leaf' }> => e.kind === 'leaf')
    .map((e) => e.item)
    .filter((i) => i.key.startsWith('ws:'))
}

function notices(): PopoverNotice[] {
  return props().entries.filter((e): e is PopoverNotice => e.kind === 'notice')
}

/** Where each row sits, by its label: a leaf by its item's, a topic by its own. */
function labels(): string[] {
  return props().entries.map((e) =>
    e.kind === 'leaf' ? e.item.label : e.kind === 'topic' ? e.label : `(${e.text})`,
  )
}

function topic(label: string): Extract<PopoverEntry, { kind: 'topic' }> | undefined {
  return props().entries.find(
    (e): e is Extract<PopoverEntry, { kind: 'topic' }> => e.kind === 'topic' && e.label === label,
  )
}

beforeEach(() => {
  seen.current = null
  push.mockClear()
})
afterEach(cleanup)

describe('WorkspaceMenu', () => {
  it('reads as the workspace you are in, followed by the word "Workspace", on the trigger only', () => {
    render(<WorkspaceMenu currentSiteId="hub" menu={{ workspaces: WORKSPACES, loading: false }} />)
    const trigger = render(<>{props().triggerContent}</>).container
    expect(trigger.querySelector('.adh-workspace-trigger__label')?.textContent).toBe(
      'Mike Fullerton',
    )
    expect(trigger.querySelector('.adh-workspace-trigger__suffix')?.textContent).toBe('Workspace')
    expect(trigger.textContent).toBe('Mike FullertonWorkspace')
    // The name starts with the words on screen, so "click Mike Fullerton Workspace" finds it.
    expect(props().triggerLabel).toBe('Mike Fullerton Workspace — switch workspace')
    // …and the menu's own rows are the bare names.
    expect(workspaceItems().map((i) => i.label)).toEqual(['Mike Fullerton', 'Temporal'])
  })

  it('adds no second "Workspace" to a label that already ends in the word', () => {
    // The hub labels a nameless workspace with a placeholder that already says it: "My
    // Workspace" (personal) or "Workspace" (organization, team). "My Workspace Workspace" is not
    // a phrase.
    for (const label of ['My Workspace', 'Workspace']) {
      cleanup()
      render(
        <WorkspaceMenu
          currentSiteId="hub"
          menu={{
            workspaces: [{ id: 'individual:mine', label, href: '/mine', current: true }],
            loading: false,
          }}
        />,
      )
      expect(props().triggerLabel).toBe(`${label} — switch workspace`)
      const trigger = render(<>{props().triggerContent}</>).container
      expect(trigger.querySelector('.adh-workspace-trigger__suffix')).toBeNull()
      expect(trigger.textContent).toBe(label)
    }
  })

  it('lists every workspace, marking the current one', () => {
    render(<WorkspaceMenu currentSiteId="hub" menu={{ workspaces: WORKSPACES, loading: false }} />)
    expect(workspaceItems().map((i) => [i.label, Boolean(i.current)])).toEqual([
      ['Mike Fullerton', true],
      ['Temporal', false],
    ])
  })

  it('heads the workspace rows\' section "Workspaces", and only that section', () => {
    render(<WorkspaceMenu currentSiteId="hub" menu={{ workspaces: WORKSPACES, loading: false }} />)
    const { entries, sectionLabels } = props()
    const wsSection = entries.find((e) => e.kind === 'leaf' && e.item.key.startsWith('ws:'))!.section
    const help = entries.find((e) => e.kind === 'leaf' && e.item.key === 'help')!.section
    expect(sectionLabels[wsSection]).toBe('Workspaces')
    expect(sectionLabels[help]).toBeUndefined()
  })

  describe('with no workspaces to list', () => {
    // A line of text where the rows would be — NOT a row. The rows these used to be were
    // menuitems the arrow keys landed on and Enter "chose", closing the menu and going nowhere.

    it('says it is loading rather than claiming there are no workspaces', () => {
      render(<WorkspaceMenu currentSiteId="hub" menu={{ workspaces: [], loading: true }} />)
      // No "Workspace" after a placeholder: it names no workspace.
      expect(props().triggerLabel).toBe('Loading… — switch workspace')
      expect(notices().map((n) => n.text)).toEqual(['Loading…'])
      expect(workspaceItems()).toEqual([])
    })

    it('says the list failed to load, which is not the same as an empty account', () => {
      render(
        <WorkspaceMenu currentSiteId="hub" menu={{ workspaces: [], loading: false, error: true }} />,
      )
      expect(notices().map((n) => n.text)).toEqual(["Couldn't load your workspaces"])
      expect(workspaceItems()).toEqual([])
    })

    it('says there are none only when the account really has none', () => {
      render(<WorkspaceMenu currentSiteId="hub" menu={{ workspaces: [], loading: false }} />)
      expect(notices().map((n) => n.text)).toEqual(['No workspaces yet'])
      expect(workspaceItems()).toEqual([])
    })

    it('keeps the line in the "Workspaces" section, and ONE line across its changes of text', () => {
      // One key for loading → failed, so the popover updates the one live region (which
      // announces the change) rather than mounting a second one (which may not).
      const { rerender } = render(
        <WorkspaceMenu currentSiteId="hub" menu={{ workspaces: [], loading: true }} />,
      )
      const loadingKey = notices()[0]!.key
      expect(props().sectionLabels[notices()[0]!.section]).toBe('Workspaces')
      rerender(
        <WorkspaceMenu currentSiteId="hub" menu={{ workspaces: [], loading: false, error: true }} />,
      )
      expect(notices()[0]!.key).toBe(loadingKey)
    })
  })

  it("hands a pick to the host's own switch when it supplies one", async () => {
    // The hub's switch keeps the feature you are on; a plain link to the row's href would not,
    // so it must NOT also navigate.
    const select = vi.fn()
    render(
      <WorkspaceMenu currentSiteId="hub" menu={{ workspaces: WORKSPACES, loading: false, select }} />,
    )
    const temporal = workspaceItems().find((i) => i.label === 'Temporal')!
    props().onChoose(temporal)
    await waitFor(() => expect(select).toHaveBeenCalledWith(WORKSPACES[1]))
    expect(push).not.toHaveBeenCalled()
  })

  it('asks no leave-this-page question for a pick that stays on the page', async () => {
    // A satellite's pick only records the preference: an unsaved-changes guard must not fire, and
    // a refusal must not drop the pick.
    const { registerNavigationGuard } = await import('@adh-sdk/ui/lib/navigation-guard')
    const guard = vi.fn(() => false)
    const off = registerNavigationGuard(guard)
    try {
      const select = vi.fn()
      render(
        <WorkspaceMenu
          currentSiteId="myagenticdevteam"
          menu={{ workspaces: WORKSPACES, loading: false, select, selectStaysOnPage: true }}
        />,
      )
      props().onChoose(workspaceItems().find((i) => i.label === 'Temporal')!)
      expect(select).toHaveBeenCalledWith(WORKSPACES[1])
      expect(guard).not.toHaveBeenCalled()
    } finally {
      off()
    }
  })

  it('renders a row with no href as an action that still records the pick', () => {
    // A satellite's rows only scope ownership: no href, so no row links to the hub's content.
    const select = vi.fn()
    const rows: MenuWorkspace[] = [
      { id: 'individual:mine', label: 'Mike Fullerton', current: true },
      { id: 'organization:temporal', label: 'Temporal' },
    ]
    render(
      <WorkspaceMenu
        currentSiteId="myagenticdevteam"
        menu={{ workspaces: rows, loading: false, select, selectStaysOnPage: true, scopesOwnershipOnly: true }}
      />,
    )
    expect(workspaceItems().map((i) => i.href)).toEqual([undefined, undefined])
    props().onChoose(workspaceItems().find((i) => i.label === 'Temporal')!)
    expect(select).toHaveBeenCalledWith(rows[1])
    expect(push).not.toHaveBeenCalled()
  })

  it("follows the row's href when the host supplies no switch", async () => {
    render(<WorkspaceMenu currentSiteId="hub" menu={{ workspaces: WORKSPACES, loading: false }} />)
    props().onChoose(workspaceItems().find((i) => i.label === 'Temporal')!)
    await waitFor(() => expect(push).toHaveBeenCalledWith('/temporal'))
  })

  it('ends on Help: no platform rows and no admin consoles, for a non-admin', () => {
    // Toolkit, Tools, Support and an admin's operations consoles used to close this list. They
    // left on 2026-09-26: this menu is the workspaces. An ADMIN has had one row back since
    // 2026-12-02 (the Admin section, tested below); everyone else still sees none.
    render(
      <WorkspaceMenu
        currentSiteId="hub"
        hubOffersFeature={() => true}
        menu={{ workspaces: WORKSPACES, loading: false }}
      />,
    )
    const order = labels()
    expect(order.at(-1)).toBe('Help')
    for (const gone of ['Toolkit', 'Tools', 'Support']) expect(order).not.toContain(gone)
    expect(topic('Admin')).toBeUndefined()
  })

  describe('sections', () => {
    // Mike, 2026-12-02: "the personal workspace first, then an Organizations subtitle with the
    // orgs under it". The host says which kind each row is; the menu groups by it.
    const MIXED: MenuWorkspace[] = [
      { id: 'organization:acme', label: 'Acme', href: '/acme', kind: 'organization' },
      { id: 'individual:me', label: 'Me', href: '/me', current: true, kind: 'personal' },
      { id: 'team:crew', label: 'Crew', href: '/crew', kind: 'team' },
      { id: 'legacy:old', label: 'Old', href: '/old' },
    ]

    /** Each workspace row's label beside the heading of the section it sits in. */
    function headed(): Array<[string, string | undefined]> {
      const { entries, sectionLabels } = props()
      return entries
        .filter((e): e is Extract<PopoverEntry, { kind: 'leaf' }> => e.kind === 'leaf')
        .filter((e) => e.item.key.startsWith('ws:'))
        .map((e) => [e.item.label, sectionLabels[e.section]])
    }

    it('sections the personal workspace, then Organizations, then Teams', () => {
      render(<WorkspaceMenu currentSiteId="hub" menu={{ workspaces: MIXED, loading: false }} />)
      // The kind-less row stays with the personal workspace: a host that names no kinds keeps
      // the one undivided list it always had.
      expect(headed()).toEqual([
        ['Me', 'Workspaces'],
        ['Old', 'Workspaces'],
        ['Acme', 'Organizations'],
        ['Crew', 'Teams'],
      ])
      expect(labels().at(-1)).toBe('Help')
    })

    it('keeps a row whose kind it does not know, with the personal workspace', () => {
      // Outside the type, as a host reading kinds off the wire could send one: the row must not
      // drop out of every section and vanish.
      const odd = { id: 'x:lab', label: 'Lab', href: '/lab', kind: 'ecosystem' } as unknown as MenuWorkspace
      render(
        <WorkspaceMenu currentSiteId="hub" menu={{ workspaces: [MIXED[1]!, odd], loading: false }} />,
      )
      expect(headed()).toEqual([
        ['Me', 'Workspaces'],
        ['Lab', 'Workspaces'],
      ])
    })

    it('draws no Organizations or Teams heading with none to list', () => {
      render(
        <WorkspaceMenu
          currentSiteId="hub"
          menu={{ workspaces: [MIXED[1]!], loading: false }}
        />,
      )
      // A heading is drawn over a section's rows, so no rows means no heading — asked of the
      // rows' sections rather than of `sectionLabels`, which names every section there could be.
      const used = new Set(props().entries.map((e) => props().sectionLabels[e.section]))
      expect(used.has('Organizations')).toBe(false)
      expect(used.has('Teams')).toBe(false)
      expect(headed()).toEqual([['Me', 'Workspaces']])
    })

    it('shows the Admin section only to an admin', async () => {
      // The admin site's landing, resolved from the registry for the host you are on — so the
      // fixture puts the page on production's hub, and spies the full-page load.
      const loc = Object.getOwnPropertyDescriptor(window, 'location')
      const assign = vi.fn()
      Object.defineProperty(window, 'location', {
        configurable: true,
        value: { host: 'agenticdeveloperhub.com', hostname: 'agenticdeveloperhub.com', assign },
      })
      try {
        for (const userIsAdmin of [false, undefined]) {
          cleanup()
          render(
            <WorkspaceMenu
              currentSiteId="hub"
              userIsAdmin={userIsAdmin}
              menu={{ workspaces: MIXED, loading: false }}
            />,
          )
          expect(labels()).not.toContain('Admin')
          expect(props().entries.map((e) => props().sectionLabels[e.section])).not.toContain('Admin')
        }

        cleanup()
        render(
          <WorkspaceMenu currentSiteId="hub" userIsAdmin menu={{ workspaces: MIXED, loading: false }} />,
        )
        const adminRow = (): Extract<PopoverEntry, { kind: 'leaf' }> | undefined =>
          props().entries.find(
            (e): e is Extract<PopoverEntry, { kind: 'leaf' }> =>
              e.kind === 'leaf' && e.item.key === ADMIN_CONSOLE_SITE_ID,
          )
        // The host resolves after mount (useClientHost), so the href settles a render later.
        await waitFor(() =>
          expect(adminRow()?.item.href).toMatch(/^https:\/\/admin\.agenticdeveloperhub\.com\/?$/),
        )
        const row = adminRow()!
        expect(row.item.label).toBe('Admin')
        expect(props().sectionLabels[row.section]).toBe('Admin')
        // One row, below every workspace section and above Help.
        expect(labels().filter((l) => l === 'Admin')).toHaveLength(1)
        expect(labels().slice(-2)).toEqual(['Admin', 'Help'])

        props().onChoose(row.item)
        await waitFor(() => expect(assign).toHaveBeenCalledWith(row.item.href))
        expect(push).not.toHaveBeenCalled()
      } finally {
        if (loc) Object.defineProperty(window, 'location', loc)
      }
    })

    describe('ownRowsOnly', () => {
      // The admin console's menu: its three workspaces are the whole list (WorkspacesMenu.ownRowsOnly).
      const HOST_ROWS: MenuWorkspace[] = [
        { id: 'user', label: 'Ada Lovelace', href: '/me' },
        { id: 'admin', label: 'Admin Configuration', href: '/admin' },
        { id: 'hub', label: 'Hub Configuration', href: '/hub' },
      ]

      it("with ownRowsOnly lists the host's rows and no Admin or Help row", () => {
        // An admin, who would otherwise get the Admin row, and Help, which everyone gets.
        render(
          <WorkspaceMenu
            currentSiteId="admin"
            userIsAdmin
            menu={{ workspaces: HOST_ROWS, loading: false, everyRoute: true, ownRowsOnly: true }}
          />,
        )
        expect(labels()).toEqual(['Ada Lovelace', 'Admin Configuration', 'Hub Configuration'])
        // No kinds, so one section: no divider or second heading falls among the three.
        expect(new Set(props().entries.map((e) => e.section)).size).toBe(1)
      })

      it('without ownRowsOnly keeps the Admin and Help rows after the same rows', () => {
        render(
          <WorkspaceMenu
            currentSiteId="admin"
            userIsAdmin
            menu={{ workspaces: HOST_ROWS, loading: false, everyRoute: true }}
          />,
        )
        expect(labels()).toEqual([
          'Ada Lovelace',
          'Admin Configuration',
          'Hub Configuration',
          'Admin',
          'Help',
        ])
      })
    })

    it("names a registry site that is still one of the admin consoles", () => {
      // A rename in the registry would leave the Admin row resolving to nothing (an unknown site
      // is dropped, silently); this fails instead.
      expect(ADMIN_SITE_IDS).toContain(ADMIN_CONSOLE_SITE_ID)
    })
  })

  describe('the command row', () => {
    const close = vi.fn()
    beforeEach(() => close.mockClear())

    it("carries the site menu's settings gear, which opens the overlay the menu closes for", () => {
      const onSettings = vi.fn()
      const raf = vi.spyOn(window, 'requestAnimationFrame').mockImplementation((cb) => {
        cb(0)
        return 0
      })
      try {
        render(
          <WorkspaceMenu
            currentSiteId="hub"
            onSettings={onSettings}
            menu={{ workspaces: WORKSPACES, loading: false }}
          />,
        )
        render(<>{props().commandTrailing?.({ close })}</>)
        fireEvent.click(screen.getByRole('button', { name: 'User settings' }))
        expect(close).toHaveBeenCalledWith({ restoreFocus: false })
        expect(onSettings).toHaveBeenCalledTimes(1)
      } finally {
        raf.mockRestore()
      }
    })

    it('links to the settings page for a host with no overlay', () => {
      render(
        <WorkspaceMenu
          currentSiteId="hub"
          settingsHref="/settings"
          menu={{ workspaces: WORKSPACES, loading: false }}
        />,
      )
      render(<>{props().commandTrailing?.({ close })}</>)
      expect(screen.getByRole('link', { name: 'User settings' })).toHaveAttribute('href', '/settings')
    })

    it('shows nothing there when the host offers no settings at all', () => {
      render(<WorkspaceMenu currentSiteId="hub" menu={{ workspaces: WORKSPACES, loading: false }} />)
      expect(props().commandTrailing?.({ close }) ?? null).toBeNull()
    })
  })
})
