// @vitest-environment node
import { QueryClient, useQueryClient } from '@tanstack/react-query'
import type { ReactNode } from 'react'
import { renderToString } from 'react-dom/server'
import { describe, expect, it } from 'vitest'
import { ToolkitQueryProvider, getToolkitQueryClient, useToolkitQueryClient } from '../index'
import { resourceItemQueryKey, useResourceItemQuery } from '../../use-resource-item'
import { resourceListQueryKey, useResourceList } from '../../use-resource-list'
import { useWorkspaces } from '../../use-workspaces'
import { WORKSPACE_ROWS_QUERY_KEY } from '../../workspaces'
import {
  useWorkspaceDefaultEcosystemId,
  workspaceDefaultEcosystemKey,
} from '../../ecosystems/use-workspace-default-ecosystem'

// Phase 7: one query client per SERVER render. Before it, `getToolkitQueryClient()` minted a new
// client on every call off the browser and each hook bound its own at render time, so nothing a
// server component wrote could reach any hook. These run with no `window` (node), which is the
// server path; the browser path is pinned in browser-render-client.test.tsx.

const never = () => new Promise<never>(() => {})

function Readers() {
  const list = useResourceList<string>('things', never)
  const item = useResourceItemQuery<string>('things', 't1', never)
  const rows = useWorkspaces({ enabled: false })
  const eco = useWorkspaceDefaultEcosystemId('acme')
  const slugs = (rows.data ?? []).map((r) => r.slug).join(',')
  return (
    <p>{`list=${(list.items ?? []).join(',')};item=${item.item ?? ''};rows=${slugs};eco=${eco.ecosystemId ?? ''}`}</p>
  )
}

function Seed({ children }: { children: ReactNode }) {
  const client = useToolkitQueryClient()
  client.setQueryData(resourceListQueryKey(null, 'things'), ['a', 'b'])
  client.setQueryData(resourceItemQueryKey(null, 'things', 't1'), 'one')
  client.setQueryData(WORKSPACE_ROWS_QUERY_KEY, [{ slug: 'acme' }])
  client.setQueryData(workspaceDefaultEcosystemKey(null, 'acme'), { id: 'eco-1', canManage: true })
  return <>{children}</>
}

describe('one query client per server render', () => {
  it('runs without a window', () => {
    expect(typeof window).toBe('undefined')
  })

  it('every toolkit hook under the provider reads what was written to its client', () => {
    const html = renderToString(
      <ToolkitQueryProvider>
        <Seed>
          <Readers />
        </Seed>
      </ToolkitQueryProvider>,
    )
    expect(html).toContain('list=a,b;item=one;rows=acme;eco=eco-1')
  })

  it('hands every hook in one render the same client, and a nested provider reuses it', () => {
    const seen: QueryClient[] = []
    function Probe() {
      seen.push(useToolkitQueryClient())
      seen.push(useQueryClient())
      return null
    }
    renderToString(
      <ToolkitQueryProvider>
        <Probe />
        <ToolkitQueryProvider>
          <Probe />
        </ToolkitQueryProvider>
      </ToolkitQueryProvider>,
    )
    expect(seen).toHaveLength(4)
    expect(new Set(seen).size).toBe(1)
  })

  it('never shares a client between two renders', () => {
    const seen: QueryClient[] = []
    function Probe() {
      seen.push(useToolkitQueryClient())
      return null
    }
    const page = (
      <ToolkitQueryProvider>
        <Probe />
      </ToolkitQueryProvider>
    )
    renderToString(page)
    renderToString(page)
    expect(seen).toHaveLength(2)
    expect(seen[0]).not.toBe(seen[1])
  })

  it('does not leak one render seed into the next', () => {
    renderToString(
      <ToolkitQueryProvider>
        <Seed>
          <Readers />
        </Seed>
      </ToolkitQueryProvider>,
    )
    const html = renderToString(
      <ToolkitQueryProvider>
        <Readers />
      </ToolkitQueryProvider>,
    )
    expect(html).toContain('list=;item=;rows=;eco=')
  })

  it('honours a client passed to the provider', () => {
    const passed = new QueryClient()
    let seen: QueryClient | undefined
    function Probe() {
      seen = useToolkitQueryClient()
      return null
    }
    renderToString(
      <ToolkitQueryProvider client={passed}>
        <Probe />
      </ToolkitQueryProvider>,
    )
    expect(seen).toBe(passed)
  })

  it('renders a hook with no provider above it without throwing, on a fresh client', () => {
    expect(() => renderToString(<Readers />)).not.toThrow()
    expect(getToolkitQueryClient()).not.toBe(getToolkitQueryClient())
  })
})
