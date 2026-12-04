/// <reference types="@testing-library/jest-dom/vitest" />
import { cleanup, render, screen, waitFor } from '@testing-library/react'
import * as rq from '@tanstack/react-query'
import { afterEach, beforeEach, describe, expect, it, vi } from 'vitest'

// IndexedDB is replaced by an in-memory map behind idb-keyval's API (fake-indexeddb is not a
// dependency here). The map is hoisted so every fresh copy of the modules shares it.
const idb = vi.hoisted(() => ({
  data: new Map<string, string>(),
  sets: [] as string[],
  // Set to model a page that has unloaded: a write it still had queued never lands.
  frozen: false,
}))

vi.mock('idb-keyval', () => ({
  createStore: () => 'adh-query-cache-store',
  get: async (key: string) => idb.data.get(key),
  set: async (key: string, value: string) => {
    if (idb.frozen) return
    idb.sets.push(key)
    idb.data.set(key, value)
  },
  del: async (key: string) => {
    idb.data.delete(key)
  },
  delMany: async (keys: string[]) => {
    for (const key of keys) idb.data.delete(key)
  },
  keys: async () => [...idb.data.keys()],
  clear: async () => {
    idb.data.clear()
  },
}))

const h = vi.hoisted(() => ({
  subject: null as string | null,
  listeners: [] as Array<() => void>,
}))

type QueryModule = typeof import('..')

// The persistence state and the session watch are once-per-module, so each test loads a FRESH copy
// with the signed-in subject mocked (the pattern of query-client.test.tsx).
async function freshQueryModule(): Promise<QueryModule> {
  vi.resetModules()
  vi.doMock('@adh-sdk/auth/client', () => ({
    readTokenSubject: () => h.subject,
    onSessionChange: (fn: () => void) => {
      h.listeners.push(fn)
      return () => {}
    },
  }))
  return import('..')
}

/** A stored entry as the persister writes it, holding one workspaces row. */
function entry(opts: { sub: string; buster: string; timestamp?: number; rows?: unknown }): string {
  const scratch = new rq.QueryClient()
  scratch.setQueryData(['workspaces'], opts.rows ?? [{ id: 'ws-1' }])
  return JSON.stringify({
    sub: opts.sub,
    client: {
      timestamp: opts.timestamp ?? Date.now(),
      buster: opts.buster,
      clientState: rq.dehydrate(scratch),
    },
  })
}

function query(queryKey: unknown[], data: unknown, status: 'success' | 'pending' | 'error' = 'success') {
  return { queryKey, state: { status, data } } as unknown as Parameters<QueryModule['shouldPersistQuery']>[0]
}

const flush = () => new Promise((r) => setTimeout(r, 0))

/** The change marker of `sub`'s query `queryKey` (persist.ts changedMarkerKey). */
const marker = (sub: string, queryKey: unknown[]) => `rq-changed:${encodeURIComponent(sub)}:${JSON.stringify(queryKey)}`

beforeEach(() => {
  idb.data.clear()
  idb.sets.length = 0
  idb.frozen = false
  localStorage.clear()
  h.subject = 'user-1'
  h.listeners = []
  // jsdom has no IndexedDB; persistence only needs to see that one exists.
  vi.stubGlobal('indexedDB', {})
})

afterEach(() => {
  cleanup()
  vi.unstubAllGlobals()
  vi.doUnmock('@adh-sdk/auth/client')
  vi.resetModules()
})

describe('what is persisted', () => {
  it('query-cache-024 the allowlist on queryKey[0] decides, and the never-list beats it', async () => {
    const { shouldPersistQuery } = await freshQueryModule()
    expect(shouldPersistQuery(query(['workspaces'], [{ id: 'a' }]))).toBe(true)
    expect(shouldPersistQuery(query(['workspace-members', 'ws-1'], []))).toBe(true)
    expect(shouldPersistQuery(query(['eco-features', 'eco-1'], {}))).toBe(true)
    // Not listed: stays in memory.
    expect(shouldPersistQuery(query(['something-new'], 1))).toBe(false)
    expect(shouldPersistQuery(query([42], 1))).toBe(false)
    for (const head of ['api-tokens', 'api-token-scopes', 'token-principals', 'status-tokens',
      'ecosystem-server-bags', 'admin', 'support', 'account', 'profile', 'auth', 'audience']) {
      expect(shouldPersistQuery(query([head], { x: 1 }))).toBe(false)
    }
  })

  it('query-cache-025 inside resource-list and resource-item the cache-key denylist decides', async () => {
    const { shouldPersistQuery } = await freshQueryModule()
    const list = (cacheKey: string) => query(['resource-list', 'u', cacheKey], [])
    const item = (cacheKey: string) => query(['resource-item', 'u', cacheKey], {})
    expect(shouldPersistQuery(list('/ws-1/projects'))).toBe(true)
    expect(shouldPersistQuery(list('persona-services'))).toBe(true)
    expect(shouldPersistQuery(item('workspace-prefs'))).toBe(true)
    for (const denied of [
      'billing:eco-1:accounts', 'billing:context:ws-1', 'application:app-1:access-tokens',
      'ecosystem:eco-1:applications', 'ecosystem:eco-1:users',
      'ecosystem:eco-1:access-principal-users', 'ecosystem:eco-1:access-principal-apps',
      'ecosystem:eco-1:access-subjects', 'product:p-1:access-assignments',
      'bucket-markdown-rows:eco-1:b-1', 'ecosystem:eco-1:integrations',
      'ecosystem:eco-1:integration-connections', 'ecosystem-client-auth',
      'application-client-auth', 'signup-list:eco-1', 'storage-download-url',
      'registries/r-1/entries', 'registries/r-1/entries?status=pending',
    ]) {
      expect(shouldPersistQuery(list(denied)), denied).toBe(false)
      expect(shouldPersistQuery(item(denied)), denied).toBe(false)
    }
    // A resource key with no cache key is not persisted.
    expect(shouldPersistQuery(query(['resource-list', 'u'], []))).toBe(false)
  })

  it('query-cache-026 only settled successes with plain-JSON data', async () => {
    const { shouldPersistQuery } = await freshQueryModule()
    expect(shouldPersistQuery(query(['workspaces'], undefined))).toBe(false)
    expect(shouldPersistQuery(query(['workspaces'], [], 'pending'))).toBe(false)
    expect(shouldPersistQuery(query(['workspaces'], [], 'error'))).toBe(false)
    expect(shouldPersistQuery(query(['workspaces'], new Map([['a', 1]])))).toBe(false)
    expect(shouldPersistQuery(query(['workspaces'], { byId: new Set(['a']) }))).toBe(false)
    expect(shouldPersistQuery(query(['workspaces'], [{ at: new Date() }]))).toBe(false)
    expect(shouldPersistQuery(query(['workspaces'], { n: null, list: [1, 'a', true] }))).toBe(true)
  })
})

describe('turning persistence on', () => {
  it('query-cache-027 writes nothing until a host configures it', async () => {
    const mod = await freshQueryModule()
    const client = mod.getToolkitQueryClient()
    client.setQueryData(['workspaces'], [{ id: 'ws-1' }])
    await new Promise((r) => setTimeout(r, 1200))
    expect(mod.isQueryPersistenceConfigured()).toBe(false)
    expect(idb.sets).toHaveLength(0)

    mod.configureQueryPersistence({ buster: 'b1' })
    client.setQueryData(['workspaces'], [{ id: 'ws-2' }])
    await waitFor(() => expect(idb.data.has('rq:user-1')).toBe(true), { timeout: 3000 })
    const stored = JSON.parse(idb.data.get('rq:user-1')!)
    expect(stored.sub).toBe('user-1')
    expect(stored.client.buster).toBe(`${mod.TOOLKIT_CACHE_SCHEMA}:b1`)
  })

  it('query-cache-028 configuring before the client exists works the same', async () => {
    const mod = await freshQueryModule()
    mod.configureQueryPersistence({ buster: 'b1' })
    mod.configureQueryPersistence({ buster: 'b1' }) // idempotent
    idb.data.set('rq:user-1', entry({ sub: 'user-1', buster: '1:b1' }))
    const client = mod.getToolkitQueryClient()
    await waitFor(() => expect(client.getQueryData(['workspaces'])).toEqual([{ id: 'ws-1' }]))
  })

  it('query-cache-029 is a no-op on the server', async () => {
    const mod = await freshQueryModule()
    vi.stubGlobal('window', undefined)
    mod.configureQueryPersistence({ buster: 'b1' })
    vi.unstubAllGlobals()
    expect(mod.isQueryPersistenceConfigured()).toBe(false)
  })
})

describe('restore', () => {
  it('query-cache-030 ignores, and deletes, a blob written for another subject', async () => {
    idb.data.set('rq:user-1', entry({ sub: 'user-2', buster: '1:b1' }))
    const mod = await freshQueryModule()
    const client = mod.getToolkitQueryClient()
    mod.configureQueryPersistence({ buster: 'b1' })
    await waitFor(() => expect(idb.data.has('rq:user-1')).toBe(false))
    expect(client.getQueryData(['workspaces'])).toBeUndefined()
  })

  it('query-cache-031 ignores, and deletes, a blob under an old buster', async () => {
    idb.data.set('rq:user-1', entry({ sub: 'user-1', buster: '1:old-release' }))
    const mod = await freshQueryModule()
    const client = mod.getToolkitQueryClient()
    mod.configureQueryPersistence({ buster: 'new-release' })
    await waitFor(() => expect(idb.data.has('rq:user-1')).toBe(false))
    expect(client.getQueryData(['workspaces'])).toBeUndefined()
  })

  it('query-cache-032 ignores, and deletes, a blob older than a day', async () => {
    idb.data.set('rq:user-1', entry({ sub: 'user-1', buster: '1:b1', timestamp: Date.now() - 25 * 3600_000 }))
    const mod = await freshQueryModule()
    const client = mod.getToolkitQueryClient()
    mod.configureQueryPersistence({ buster: 'b1' })
    await waitFor(() => expect(idb.data.has('rq:user-1')).toBe(false))
    expect(client.getQueryData(['workspaces'])).toBeUndefined()
  })

  it('query-cache-044 hydrates only what the current allowlist and denylists would persist', async () => {
    // Written by an older build, before these keys were denied, under a buster nobody changed.
    const scratch = new rq.QueryClient()
    scratch.setQueryData(['workspaces'], [{ id: 'ws-1' }])
    scratch.setQueryData(['resource-list', 'u', 'billing:eco-1:accounts'], [{ id: 'payer' }])
    scratch.setQueryData(['api-tokens'], [{ id: 'tok' }])
    scratch.setQueryData(['never-listed'], { x: 1 })
    idb.data.set('rq:user-1', JSON.stringify({
      sub: 'user-1',
      client: { timestamp: Date.now(), buster: '1:b1', clientState: rq.dehydrate(scratch) },
    }))
    const mod = await freshQueryModule()
    const client = mod.getToolkitQueryClient()
    mod.configureQueryPersistence({ buster: 'b1' })
    await waitFor(() => expect(client.getQueryData(['workspaces'])).toEqual([{ id: 'ws-1' }]))
    expect(client.getQueryData(['resource-list', 'u', 'billing:eco-1:accounts'])).toBeUndefined()
    expect(client.getQueryData(['api-tokens'])).toBeUndefined()
    expect(client.getQueryData(['never-listed'])).toBeUndefined()
  })

  it('query-cache-033 hydrates the signed-in subject’s current blob', async () => {
    idb.data.set('rq:user-1', entry({ sub: 'user-1', buster: '1:b1' }))
    const mod = await freshQueryModule()
    const client = mod.getToolkitQueryClient()
    mod.configureQueryPersistence({ buster: 'b1' })
    await waitFor(() => expect(client.getQueryData(['workspaces'])).toEqual([{ id: 'ws-1' }]))
    expect(client.getQueryDefaults(['workspaces']).gcTime).toBe(mod.PERSIST_MAX_AGE)
  })

  it('query-cache-055 a plain restore with nothing new does not rewrite or re-timestamp the entry', async () => {
    const written = Date.now() - 3600_000
    const stored = entry({ sub: 'user-1', buster: '1:b1', timestamp: written })
    idb.data.set('rq:user-1', stored)
    const mod = await freshQueryModule()
    const client = mod.getToolkitQueryClient()
    mod.configureQueryPersistence({ buster: 'b1' })
    await waitFor(() => expect(client.getQueryData(['workspaces'])).toEqual([{ id: 'ws-1' }]))
    await new Promise((r) => setTimeout(r, 1200)) // past the write throttle
    expect(idb.sets).toHaveLength(0)
    expect(idb.data.get('rq:user-1')).toBe(stored)
    expect(JSON.parse(idb.data.get('rq:user-1')!).client.timestamp).toBe(written)
  })

  it('query-cache-043 persistence leaves resource-list and resource-item at the resource lifetime', async () => {
    const mod = await freshQueryModule()
    const client = mod.getToolkitQueryClient()
    mod.configureQueryPersistence({ buster: 'b1' })
    // Their defaults cover denylisted entries (tokens, signed URLs) too, so persistence must not
    // raise them to a day.
    expect(client.getQueryDefaults(['resource-list', 'u', 'storage-download-url']).gcTime).toBe(
      mod.RESOURCE_GC_TIME,
    )
    expect(client.getQueryDefaults(['resource-item', 'u', 'workspace-prefs']).gcTime).toBe(
      mod.RESOURCE_GC_TIME,
    )
    expect(client.getQueryDefaults(['personas']).gcTime).toBe(mod.PERSIST_MAX_AGE)
  })
})

describe('a reload right after a change', () => {
  /** Mounts a reader of `['workspaces']` at the client's default staleTime; returns its server reads. */
  function mountReader(mod: QueryModule, serverRows: unknown) {
    const reads = vi.fn(async () => serverRows)
    function Probe() {
      const q = mod.useQuery({ queryKey: ['workspaces'], queryFn: reads })
      return <div data-testid="rows">{JSON.stringify(q.data)}</div>
    }
    render(
      <mod.ToolkitQueryProvider>
        <Probe />
      </mod.ToolkitQueryProvider>,
    )
    return reads
  }

  // Both module copies stay alive after the test; unmount, and let any write they still have
  // queued fall due while the store is frozen, so it cannot land in a later test.
  async function drainWhileUnloaded() {
    idb.frozen = true
    cleanup()
    await new Promise((r) => setTimeout(r, 1200))
  }

  it('query-cache-056 a reload before the throttled write lands re-reads the restored rows', async () => {
    idb.data.set('rq:user-1', entry({ sub: 'user-1', buster: '1:b1', timestamp: Date.now() - 60_000 }))
    const first = await freshQueryModule()
    const firstClient = first.getToolkitQueryClient()
    first.configureQueryPersistence({ buster: 'b1' })
    await waitFor(() => expect(firstClient.getQueryData(['workspaces'])).toEqual([{ id: 'ws-1' }]))
    await flush() // the run subscribes once restore settles
    firstClient.setQueryData(['workspaces'], [{ id: 'ws-changed' }])
    expect(Number(localStorage.getItem(marker('user-1', ['workspaces']))))
      .toBe(firstClient.getQueryState(['workspaces'])!.dataUpdatedAt)
    // The page unloads inside the throttle window: its queued write never lands.
    idb.frozen = true

    const mod = await freshQueryModule()
    const client = mod.getToolkitQueryClient()
    mod.configureQueryPersistence({ buster: 'b1' })
    // The pre-change rows still paint at once...
    await waitFor(() => expect(client.getQueryData(['workspaces'])).toEqual([{ id: 'ws-1' }]))
    // ...but are known to be older than what the last page held, so they are not fresh.
    expect(client.getQueryState(['workspaces'])?.isInvalidated).toBe(true)
    const reads = mountReader(mod, [{ id: 'ws-changed' }])
    await waitFor(() => expect(screen.getByTestId('rows')).toHaveTextContent('ws-changed'))
    expect(reads).toHaveBeenCalledTimes(1)
    await drainWhileUnloaded()
  })

  it('query-cache-057 a reload after the write landed trusts the restored rows', async () => {
    idb.data.set('rq:user-1', entry({ sub: 'user-1', buster: '1:b1', timestamp: Date.now() - 60_000 }))
    const first = await freshQueryModule()
    const firstClient = first.getToolkitQueryClient()
    first.configureQueryPersistence({ buster: 'b1' })
    await waitFor(() => expect(firstClient.getQueryData(['workspaces'])).toEqual([{ id: 'ws-1' }]))
    await flush()
    firstClient.setQueryData(['workspaces'], [{ id: 'ws-changed' }])
    await waitFor(() => expect(JSON.parse(idb.data.get('rq:user-1')!).client.clientState.queries[0].state.data)
      .toEqual([{ id: 'ws-changed' }]), { timeout: 3000 })
    const written = JSON.parse(idb.data.get('rq:user-1')!).client.clientState.queries[0].state.dataUpdatedAt
    expect(Number(localStorage.getItem(marker('user-1', ['workspaces'])))).toBeLessThanOrEqual(written)
    idb.frozen = true

    const mod = await freshQueryModule()
    const client = mod.getToolkitQueryClient()
    mod.configureQueryPersistence({ buster: 'b1' })
    await waitFor(() => expect(client.getQueryData(['workspaces'])).toEqual([{ id: 'ws-changed' }]))
    expect(client.getQueryState(['workspaces'])?.isInvalidated).toBe(false)
    const reads = mountReader(mod, [{ id: 'from-server' }])
    expect(screen.getByTestId('rows')).toHaveTextContent('ws-changed')
    await new Promise((r) => setTimeout(r, 50))
    expect(reads).not.toHaveBeenCalled()
    expect(screen.getByTestId('rows')).toHaveTextContent('ws-changed')
    await drainWhileUnloaded()
  })

  it('query-cache-058 a sweep removes the change marker of a user whose entry it deletes', async () => {
    localStorage.setItem(marker('left-behind', ['workspaces']), String(Date.now()))
    localStorage.setItem(marker('user-1', ['workspaces']), String(Date.now()))
    // A marker in the format of an earlier build (one per user, no query) is swept too.
    localStorage.setItem('rq-changed:user-1', String(Date.now()))
    idb.data.set('rq:left-behind', entry({ sub: 'left-behind', buster: '1:b1' }))
    const mod = await freshQueryModule()
    mod.getToolkitQueryClient()
    mod.configureQueryPersistence({ buster: 'b1' })
    await waitFor(() => expect(idb.data.has('rq:left-behind')).toBe(false))
    expect(localStorage.getItem(marker('left-behind', ['workspaces']))).toBeNull()
    expect(localStorage.getItem('rq-changed:user-1')).toBeNull()
    expect(localStorage.getItem(marker('user-1', ['workspaces']))).not.toBeNull()
  })

  it.each([
    ['invalidateQueries', (c: rq.QueryClient) => void c.invalidateQueries({ queryKey: ['workspaces'], refetchType: 'none' })],
    ['removeQueries', (c: rq.QueryClient) => c.removeQueries({ queryKey: ['workspaces'] })],
  ])('query-cache-062 a change by %s with no new answer before the reload is doubted too', async (_name, change) => {
    idb.data.set('rq:user-1', entry({ sub: 'user-1', buster: '1:b1', timestamp: Date.now() - 60_000 }))
    const first = await freshQueryModule()
    const firstClient = first.getToolkitQueryClient()
    first.configureQueryPersistence({ buster: 'b1' })
    await waitFor(() => expect(firstClient.getQueryData(['workspaces'])).toEqual([{ id: 'ws-1' }]))
    await flush()
    const answeredAt = firstClient.getQueryState(['workspaces'])!.dataUpdatedAt
    // A mutation's follow-up: no refetch lands before the page unloads.
    change(firstClient)
    expect(Number(localStorage.getItem(marker('user-1', ['workspaces'])))).toBeGreaterThan(answeredAt)
    idb.frozen = true

    const mod = await freshQueryModule()
    const client = mod.getToolkitQueryClient()
    mod.configureQueryPersistence({ buster: 'b1' })
    await waitFor(() => expect(client.getQueryData(['workspaces'])).toEqual([{ id: 'ws-1' }]))
    expect(client.getQueryState(['workspaces'])?.isInvalidated).toBe(true)
    await drainWhileUnloaded()
  })

  /** An entry holding `workspaces` and `organizations`, each answered at its own time. */
  function twoQueryEntry(at: { workspaces: number; organizations: number; timestamp: number }): string {
    const scratch = new rq.QueryClient()
    scratch.setQueryData(['workspaces'], [{ id: 'ws-old' }], { updatedAt: at.workspaces })
    scratch.setQueryData(['organizations'], [{ id: 'org-1' }], { updatedAt: at.organizations })
    return JSON.stringify({
      sub: 'user-1',
      client: { timestamp: at.timestamp, buster: '1:b1', clientState: rq.dehydrate(scratch) },
    })
  }

  it('query-cache-059 a change to one query re-reads that query, not everything restored', async () => {
    const answered = Date.now() - 60_000
    idb.data.set('rq:user-1', twoQueryEntry({ workspaces: answered, organizations: answered, timestamp: answered }))
    // The last page changed `workspaces` and unloaded before its write landed.
    localStorage.setItem(marker('user-1', ['workspaces']), String(answered + 30_000))
    idb.frozen = true
    const mod = await freshQueryModule()
    const client = mod.getToolkitQueryClient()
    mod.configureQueryPersistence({ buster: 'b1' })
    await waitFor(() => expect(client.getQueryState(['workspaces'])?.isInvalidated).toBe(true))
    expect(client.getQueryData(['organizations'])).toEqual([{ id: 'org-1' }])
    expect(client.getQueryState(['organizations'])?.isInvalidated).toBe(false)
    await drainWhileUnloaded()
  })

  it('query-cache-060 a later write from a tab that never saw the change is still doubted', async () => {
    const answered = Date.now() - 60_000
    const changed = answered + 10_000
    // Another tab, still holding the pre-change `workspaces`, wrote the entry AFTER the change was
    // stamped: the entry is newer than the stamp, its `workspaces` answer is not.
    idb.data.set('rq:user-1', twoQueryEntry({ workspaces: answered, organizations: answered, timestamp: changed + 20_000 }))
    localStorage.setItem(marker('user-1', ['workspaces']), String(changed))
    idb.frozen = true
    const mod = await freshQueryModule()
    const client = mod.getToolkitQueryClient()
    mod.configureQueryPersistence({ buster: 'b1' })
    await waitFor(() => expect(client.getQueryState(['workspaces'])?.isInvalidated).toBe(true))
    expect(client.getQueryState(['organizations'])?.isInvalidated).toBe(false)
    await drainWhileUnloaded()
  })

  it('query-cache-061 a stamp the stored answer already covers is trusted, and a day-old stamp is dropped', async () => {
    const answered = Date.now() - 60_000
    // The entry was never rewritten since (its writes keep failing), but its `workspaces` answer is
    // as new as the stamp and `organizations` was stamped more than a day ago.
    idb.data.set('rq:user-1', twoQueryEntry({ workspaces: answered, organizations: answered, timestamp: answered }))
    localStorage.setItem(marker('user-1', ['workspaces']), String(answered))
    localStorage.setItem(marker('user-1', ['organizations']), String(Date.now() - 25 * 3600_000))
    idb.frozen = true
    const mod = await freshQueryModule()
    const client = mod.getToolkitQueryClient()
    mod.configureQueryPersistence({ buster: 'b1' })
    await waitFor(() => expect(client.getQueryData(['workspaces'])).toEqual([{ id: 'ws-old' }]))
    await flush()
    expect(client.getQueryState(['workspaces'])?.isInvalidated).toBe(false)
    expect(client.getQueryState(['organizations'])?.isInvalidated).toBe(false)
    expect(localStorage.getItem(marker('user-1', ['organizations']))).toBeNull()
    expect(localStorage.getItem(marker('user-1', ['workspaces']))).not.toBeNull()
    await drainWhileUnloaded()
  })
})

describe('a change of user', () => {
  it('query-cache-034 a change to another subject deletes the previous entry and restores the next', async () => {
    idb.data.set('rq:user-1', entry({ sub: 'user-1', buster: '1:b1' }))
    const mod = await freshQueryModule()
    const client = mod.getToolkitQueryClient()
    mod.configureQueryPersistence({ buster: 'b1' })
    await waitFor(() => expect(client.getQueryData(['workspaces'])).toEqual([{ id: 'ws-1' }]))
    // 'user-2's entry is stored only now, after configuring swept every entry but 'user-1's
    // (persistence-sweep): user-2 signed in and wrote it from another tab.
    await flush()
    idb.data.set('rq:user-2', entry({ sub: 'user-2', buster: '1:b1', rows: [{ id: 'ws-2' }] }))

    h.subject = 'user-2'
    h.listeners[0]!()
    await waitFor(() => expect(idb.data.has('rq:user-1')).toBe(false))
    await waitFor(() => expect(client.getQueryData(['workspaces'])).toEqual([{ id: 'ws-2' }]))
    // The previous user's run is stopped: a throttled write cannot bring its entry back.
    await new Promise((r) => setTimeout(r, 1200))
    expect(idb.data.has('rq:user-1')).toBe(false)
  })

  it('query-cache-035 the storage event path does the same', async () => {
    idb.data.set('rq:user-1', entry({ sub: 'user-1', buster: '1:b1' }))
    const mod = await freshQueryModule()
    mod.getToolkitQueryClient()
    mod.configureQueryPersistence({ buster: 'b1' })
    await flush()
    h.subject = 'user-2'
    window.dispatchEvent(new StorageEvent('storage', { key: 'auth_tokens' }))
    await waitFor(() => expect(idb.data.has('rq:user-1')).toBe(false))
  })

  it('query-cache-036 sign-out empties the whole store and stops persisting', async () => {
    idb.data.set('rq:user-1', entry({ sub: 'user-1', buster: '1:b1' }))
    idb.data.set('rq:someone-else', entry({ sub: 'someone-else', buster: '1:b1' }))
    const mod = await freshQueryModule()
    const client = mod.getToolkitQueryClient()
    mod.configureQueryPersistence({ buster: 'b1' })
    await waitFor(() => expect(client.getQueryData(['workspaces'])).toEqual([{ id: 'ws-1' }]))

    h.subject = null
    h.listeners[0]!()
    await waitFor(() => expect(idb.data.size).toBe(0))
    expect(client.getQueryData(['workspaces'])).toBeUndefined()

    idb.sets.length = 0
    client.setQueryData(['workspaces'], [{ id: 'anon' }])
    await new Promise((r) => setTimeout(r, 1200))
    expect(idb.sets).toHaveLength(0)
  })
})

describe('sweeping the store', () => {
  it('query-cache-039 a configured load deletes every entry but the signed-in subject’s', async () => {
    // Left behind by a sign-out whose wipe never committed (the page navigated away first).
    idb.data.set('rq:user-1', entry({ sub: 'user-1', buster: '1:b1' }))
    idb.data.set('rq:left-behind', entry({ sub: 'left-behind', buster: '1:b1' }))
    const mod = await freshQueryModule()
    const client = mod.getToolkitQueryClient()
    mod.configureQueryPersistence({ buster: 'b1' })
    await waitFor(() => expect(idb.data.has('rq:left-behind')).toBe(false))
    await waitFor(() => expect(client.getQueryData(['workspaces'])).toEqual([{ id: 'ws-1' }]))
    expect(idb.data.has('rq:user-1')).toBe(true)
  })

  it('query-cache-040 a configured load with no one signed in empties the store', async () => {
    idb.data.set('rq:left-behind', entry({ sub: 'left-behind', buster: '1:b1' }))
    h.subject = null
    const mod = await freshQueryModule()
    mod.configureQueryPersistence({ buster: 'b1' })
    mod.getToolkitQueryClient()
    await waitFor(() => expect(idb.data.size).toBe(0))
  })

  it('query-cache-041 a sign-in from no one deletes a previous user’s entry left on the device', async () => {
    h.subject = null
    const mod = await freshQueryModule()
    mod.getToolkitQueryClient()
    // Persistence is configured only after the load, so the attach-time sweep never ran.
    idb.data.set('rq:left-behind', entry({ sub: 'left-behind', buster: '1:b1' }))
    idb.data.set('rq:user-2', entry({ sub: 'user-2', buster: '1:b1', rows: [{ id: 'ws-2' }] }))
    h.subject = 'user-2'
    h.listeners[0]!()
    // Not yet configured: nothing is touched.
    await flush()
    expect(idb.data.has('rq:left-behind')).toBe(true)
    mod.configureQueryPersistence({ buster: 'b1' })
    await waitFor(() => expect(idb.data.has('rq:left-behind')).toBe(false))
    expect(idb.data.has('rq:user-2')).toBe(true)
  })

  it('query-cache-042 a change from no one to a subject, while configured, sweeps the rest', async () => {
    h.subject = null
    const mod = await freshQueryModule()
    mod.getToolkitQueryClient()
    mod.configureQueryPersistence({ buster: 'b1' })
    await flush()
    // Written by another tab that never ran the wipe.
    idb.data.set('rq:left-behind', entry({ sub: 'left-behind', buster: '1:b1' }))
    h.subject = 'user-2'
    h.listeners[0]!()
    await waitFor(() => expect(idb.data.has('rq:left-behind')).toBe(false))
  })
})

describe('the server-safe persistence entry', () => {
  it('query-cache-046 @adh-sdk/data/query-persist has no "use client" and shares the query module’s state', async () => {
    const { readFileSync } = await import('node:fs')
    const { dirname, resolve } = await import('node:path')
    const { fileURLToPath } = await import('node:url')
    // Resolved as a path, not as `new URL(rel, import.meta.url)`: Vite rewrites that pattern into a
    // dev-server asset URL (http://localhost:3000/...) under jsdom, which fs cannot read.
    const here = dirname(fileURLToPath(import.meta.url))
    const source = readFileSync(resolve(here, '../../query-persist/index.ts'), 'utf8')
    expect(source).not.toMatch(/^\s*["']use client["']/m)
    const mod = await freshQueryModule()
    const persist = await import('../../query-persist')
    expect(persist.PERSIST_MAX_AGE).toBe(24 * 60 * 60 * 1000)
    expect(persist.configureQueryPersistence).toBe(mod.configureQueryPersistence)
    persist.configureQueryPersistence({ buster: 'b1' })
    expect(mod.isQueryPersistenceConfigured()).toBe(true)
  })
})

describe('the re-exported react-query', () => {
  it('query-cache-037 useQuery from @adh-sdk/data/query reads the same client as useToolkitQueryClient', async () => {
    const mod = await freshQueryModule()
    const client = mod.getToolkitQueryClient()
    client.setQueryData(['workspaces'], [{ id: 'seeded' }])
    let seen: unknown
    function Probe() {
      seen = mod.useToolkitQueryClient()
      const q = mod.useQuery({
        queryKey: ['workspaces'],
        queryFn: () => [{ id: 'fetched' }],
        staleTime: Infinity,
      })
      return <div data-testid="rows">{JSON.stringify(q.data)}</div>
    }
    render(
      <mod.ToolkitQueryProvider>
        <Probe />
      </mod.ToolkitQueryProvider>,
    )
    expect(screen.getByTestId('rows')).toHaveTextContent('seeded')
    expect(seen).toBe(client)
    expect('useQueryClient' in mod).toBe(false)
    // A host cannot mount the toolkit's context with its own client: the provider is not exported.
    expect('QueryClientProvider' in mod).toBe(false)
  })

  it('query-cache-045 re-exports the library’s runtime surface from the same copy, minus the client readers and providers', async () => {
    const mod = (await freshQueryModule()) as unknown as Record<string, unknown>
    const lib = rq as unknown as Record<string, unknown>
    for (const name of [
      'useQuery', 'useQueries', 'useInfiniteQuery', 'useSuspenseQuery', 'useSuspenseQueries',
      'useSuspenseInfiniteQuery', 'usePrefetchQuery', 'usePrefetchInfiniteQuery', 'useMutation',
      'useMutationState', 'useIsFetching', 'useIsMutating', 'useIsRestoring',
      'useQueryErrorResetBoundary', 'queryOptions', 'infiniteQueryOptions', 'mutationOptions',
      'keepPreviousData', 'skipToken', 'HydrationBoundary', 'QueryErrorResetBoundary', 'QueryClient',
      'QueryCache', 'MutationCache', 'dehydrate', 'hydrate', 'hashKey', 'matchQuery', 'matchMutation',
      'focusManager', 'onlineManager',
    ]) {
      // Identity with the toolkit's own copy: a second copy would be a second context.
      expect(mod[name], name).toBe(lib[name])
    }
    for (const name of ['useQueryClient', 'QueryClientProvider', 'QueryClientContext', 'IsRestoringProvider']) {
      expect(name in mod, name).toBe(false)
    }
  })

  it('query-cache-038 ToolkitQueryProvider hands down a test-supplied client, and the toolkit one by default', async () => {
    const mod = await freshQueryModule()
    const isolated = new mod.QueryClient()
    let inside: unknown
    let byDefault: unknown
    function Probe({ onClient }: { onClient: (c: unknown) => void }) {
      // The context value, read with the toolkit's own copy of the hook.
      onClient(rq.useQueryClient())
      return null
    }
    render(
      <>
        <mod.ToolkitQueryProvider client={isolated}>
          <Probe onClient={(c) => (inside = c)} />
        </mod.ToolkitQueryProvider>
        <mod.ToolkitQueryProvider>
          <Probe onClient={(c) => (byDefault = c)} />
        </mod.ToolkitQueryProvider>
      </>,
    )
    expect(inside).toBe(isolated)
    expect(byDefault).toBe(mod.getToolkitQueryClient())
  })
})
