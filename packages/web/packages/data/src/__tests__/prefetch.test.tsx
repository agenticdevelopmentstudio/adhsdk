/// <reference types="@testing-library/jest-dom/vitest" />
import { act, cleanup, renderHook } from '@testing-library/react'
import { afterEach, describe, expect, it, vi } from 'vitest'
import { notifyManager } from '@tanstack/react-query'
import {
  prefetchQueryQuietly,
  prefetchResourceItem,
  prefetchResourceList,
  workspaceFeaturePath,
} from '../prefetch'
import { resourceListQueryKey, useResourceList } from '../use-resource-list'
import { resourceItemQueryKey, useResourceItemQuery } from '../use-resource-item'
import { RESOURCE_GC_TIME, getToolkitQueryClient } from '../query'

// Synchronous notifications, as in use-resource-list.test.tsx: a settled query has re-rendered by
// the time `await act(…)` returns.
notifyManager.setScheduler((cb) => cb())

const base64url = (json: string) =>
  btoa(json).replace(/\+/g, '-').replace(/\//g, '_').replace(/=+$/, '')
const tokenForTenant = (id: string) => `x.${base64url(JSON.stringify({ ecosystem_id: id }))}.y`
const signInAs = (tenant: string) =>
  localStorage.setItem('auth_tokens', JSON.stringify({ accessToken: tokenForTenant(tenant) }))

const flush = () => act(async () => {})
const SIX_MINUTES = 6 * 60 * 1000

afterEach(() => {
  cleanup()
  getToolkitQueryClient().clear()
  localStorage.clear()
  vi.restoreAllMocks()
})

describe('resource key builders', () => {
  it('build the documented shapes', () => {
    expect(resourceListQueryKey('t1', 'projects')).toEqual(['resource-list', 't1', 'projects'])
    expect(resourceItemQueryKey('t1', 'projects', 'p-1')).toEqual([
      'resource-item',
      't1',
      'projects',
      'p-1',
    ])
    expect(resourceListQueryKey(null, 'projects')).toEqual(['resource-list', null, 'projects'])
  })

  it('are the keys the hooks read', async () => {
    signInAs('t1')
    // The loaders are hoisted out of the render callbacks: `useResourceList` refetches whenever
    // `load` changes identity (its documented contract), so an inline closure re-reads on every
    // render and never settles.
    const loadList = () => Promise.resolve(['a'])
    const loadItem = () => Promise.resolve('item')
    renderHook(() => useResourceList<string>('projects', loadList))
    renderHook(() => useResourceItemQuery<string>('projects', 'p-1', loadItem))
    await flush()
    const client = getToolkitQueryClient()
    expect(client.getQueryData(resourceListQueryKey('t1', 'projects'))).toEqual(['a'])
    expect(client.getQueryData(resourceItemQueryKey('t1', 'projects', 'p-1'))).toBe('item')
  })
})

describe('prefetchResourceList', () => {
  it('resource-data-093 fills the key the hook reads, so the mounting hook does not fetch again', async () => {
    signInAs('t1')
    const client = getToolkitQueryClient()
    const warm = vi.fn(() => Promise.resolve(['warmed']))
    await prefetchResourceList(client, 't1', 'projects', warm)
    expect(warm).toHaveBeenCalledTimes(1)

    const load = vi.fn(() => Promise.resolve(['fetched']))
    const { result } = renderHook(() => useResourceList<string>('projects', load))
    await flush()
    expect(load).not.toHaveBeenCalled()
    expect(result.current.items).toEqual(['warmed'])
  })

  it('resource-data-095 skips a key that already holds fresh data', async () => {
    const client = getToolkitQueryClient()
    client.setQueryData(resourceListQueryKey('t1', 'projects'), ['seeded'])
    const load = vi.fn(() => Promise.resolve(['warmed']))
    await prefetchResourceList(client, 't1', 'projects', load)
    expect(load).not.toHaveBeenCalled()
    expect(client.getQueryData(resourceListQueryKey('t1', 'projects'))).toEqual(['seeded'])
  })

  it('resource-data-096 re-reads a key whose data is past the hooks’ five-minute staleTime', async () => {
    const client = getToolkitQueryClient()
    client.setQueryData(resourceListQueryKey('t1', 'projects'), ['old'], {
      updatedAt: Date.now() - SIX_MINUTES,
    })
    const load = vi.fn(() => Promise.resolve(['new']))
    await prefetchResourceList(client, 't1', 'projects', load)
    expect(load).toHaveBeenCalledTimes(1)
    expect(client.getQueryData(resourceListQueryKey('t1', 'projects'))).toEqual(['new'])
  })

  it('resource-data-097 joins a read already in flight rather than doubling it', async () => {
    const client = getToolkitQueryClient()
    let resolve!: (rows: string[]) => void
    const load = vi.fn(() => new Promise<string[]>((r) => (resolve = r)))
    const first = prefetchResourceList(client, 't1', 'projects', load)
    const second = prefetchResourceList(client, 't1', 'projects', load)
    resolve(['once'])
    await Promise.all([first, second])
    expect(load).toHaveBeenCalledTimes(1)
  })

  it('resource-data-098 uses the hooks’ options: no retry, RESOURCE_GC_TIME', async () => {
    const client = getToolkitQueryClient()
    const load = vi.fn(() => Promise.resolve(['a']))
    await prefetchResourceList(client, 't1', 'projects', load)
    const query = client.getQueryCache().find({ queryKey: resourceListQueryKey('t1', 'projects') })
    expect(query?.gcTime).toBe(RESOURCE_GC_TIME)

    const failing = vi.fn(() => Promise.reject(new Error('nope')))
    await prefetchResourceList(client, 't1', 'other', failing)
    expect(failing).toHaveBeenCalledTimes(1)
  })

  it('resource-data-099 never rejects, and leaves no failed entry for the pane to paint', async () => {
    const client = getToolkitQueryClient()
    await expect(
      prefetchResourceList(client, 't1', 'projects', () => Promise.reject(new Error('boom'))),
    ).resolves.toBeUndefined()
    expect(client.getQueryState(resourceListQueryKey('t1', 'projects'))).toBeUndefined()
  })

  it('keeps the tenant a key segment', async () => {
    const client = getToolkitQueryClient()
    await prefetchResourceList(client, 'A', 'projects', () => Promise.resolve(['a']))
    expect(client.getQueryData(resourceListQueryKey('B', 'projects'))).toBeUndefined()
  })
})

describe('prefetchResourceItem', () => {
  it('resource-data-094 fills the key the hook reads, loading the given id', async () => {
    signInAs('t1')
    const client = getToolkitQueryClient()
    const warm = vi.fn((id: string) => Promise.resolve({ id }))
    await prefetchResourceItem(client, 't1', 'projects', 'p-1', warm)
    expect(warm).toHaveBeenCalledWith('p-1')

    const load = vi.fn((id: string) => Promise.resolve({ id: `${id}-fetched` }))
    const { result } = renderHook(() => useResourceItemQuery('projects', 'p-1', load))
    await flush()
    expect(load).not.toHaveBeenCalled()
    expect(result.current.item).toEqual({ id: 'p-1' })
  })

  it('resource-data-100 skips a key that already holds fresh data', async () => {
    const client = getToolkitQueryClient()
    client.setQueryData(resourceItemQueryKey('t1', 'projects', 'p-1'), { id: 'seeded' })
    const load = vi.fn((id: string) => Promise.resolve({ id }))
    await prefetchResourceItem(client, 't1', 'projects', 'p-1', load)
    expect(load).not.toHaveBeenCalled()
  })

  it('resource-data-101 uses RESOURCE_GC_TIME and never rejects, leaving no failed entry', async () => {
    const client = getToolkitQueryClient()
    await prefetchResourceItem(client, 't1', 'projects', 'p-1', (id) => Promise.resolve({ id }))
    const query = client
      .getQueryCache()
      .find({ queryKey: resourceItemQueryKey('t1', 'projects', 'p-1') })
    expect(query?.gcTime).toBe(RESOURCE_GC_TIME)

    const failing = vi.fn(() => Promise.reject(new Error('boom')))
    await expect(
      prefetchResourceItem(client, 't1', 'projects', 'p-2', failing),
    ).resolves.toBeUndefined()
    expect(failing).toHaveBeenCalledTimes(1)
    expect(client.getQueryState(resourceItemQueryKey('t1', 'projects', 'p-2'))).toBeUndefined()
  })
})

describe('prefetchQueryQuietly', () => {
  const key = ['pane', 'x'] as const

  it('fills the key with the options given and forces no gcTime', async () => {
    const client = getToolkitQueryClient()
    await prefetchQueryQuietly(client, {
      queryKey: key,
      queryFn: () => Promise.resolve(['a']),
      gcTime: 1234,
    })
    expect(client.getQueryData(key)).toEqual(['a'])
    expect(client.getQueryCache().find({ queryKey: key })?.gcTime).toBe(1234)
  })

  it('never rejects, tries once, and leaves no failed entry behind', async () => {
    const client = getToolkitQueryClient()
    const failing = vi.fn(() => Promise.reject(new Error('boom')))
    await expect(
      prefetchQueryQuietly(client, { queryKey: key, queryFn: failing }),
    ).resolves.toBeUndefined()
    expect(failing).toHaveBeenCalledTimes(1)
    expect(client.getQueryState(key)).toBeUndefined()
  })

  it('resource-data-104 keeps a failed entry a mounted read state observes', async () => {
    signInAs('t1')
    const client = getToolkitQueryClient()
    let reject!: (err: Error) => void
    const load = vi.fn(() => new Promise<string[]>((_, r) => (reject = r)))
    const warming = prefetchResourceList(client, 't1', 'projects', load)
    const { result } = renderHook(() => useResourceList<string>('projects', load))
    reject(new Error('boom'))
    await warming
    await flush()
    expect(load).toHaveBeenCalledTimes(1)
    expect(client.getQueryState(resourceListQueryKey('t1', 'projects'))?.status).toBe('error')
    expect(result.current.error).toBe('boom')
  })

  it('leaves fresh data alone', async () => {
    const client = getToolkitQueryClient()
    client.setQueryData(key, ['seed'])
    const load = vi.fn(() => Promise.resolve(['new']))
    await prefetchQueryQuietly(client, { queryKey: key, queryFn: load, staleTime: 60_000 })
    expect(load).not.toHaveBeenCalled()
    expect(client.getQueryData(key)).toEqual(['seed'])
  })
})

describe('workspaceFeaturePath', () => {
  it('resource-data-105 builds the hub route by default, and the host route root when one is named', () => {
    expect(workspaceFeaturePath({ slug: 'acme' }, 'teams')).toBe('/acme/teams')
    expect(workspaceFeaturePath({ slug: 'acme', basePath: '/admin/acme' }, 'teams')).toBe(
      '/admin/acme/teams',
    )
  })
})
