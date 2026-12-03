import { renderHook, waitFor, cleanup, act } from '@testing-library/react'
import { afterEach, beforeEach, describe, expect, it, vi } from 'vitest'
import { notifyManager } from '@tanstack/react-query'

// Synchronous notifications, as use-resource-item.test.tsx explains.
notifyManager.setScheduler((cb) => cb())

const get = vi.fn()
const put = vi.fn()
vi.mock('../workspace-prefs', async (importOriginal) => {
  const actual = await importOriginal<typeof import('../workspace-prefs')>()
  // The loader lives in the mocked module and calls the REAL `workspacePrefsApi` binding there,
  // out of reach of the stub above, so it is replaced too.
  return { ...actual, workspacePrefsApi: { get, put }, loadWorkspacePrefs: () => get() }
})

const { useWorkspacePreference } = await import('../use-workspace-preference')
const { readCachedWorkspace, writeCachedWorkspace } = await import('../workspace-prefs')
const { getToolkitQueryClient } = await import('../query')

const base64url = (json: string) =>
  btoa(json).replace(/\+/g, '-').replace(/\//g, '_').replace(/=+$/, '')
// The browser cache answers only the user it was written for, so every test runs signed in.
const signInAs = (sub: string) =>
  localStorage.setItem(
    'auth_tokens',
    JSON.stringify({ accessToken: `x.${base64url(JSON.stringify({ sub }))}.y` }),
  )

beforeEach(() => {
  signInAs('user-a')
  get.mockReset()
  put.mockReset()
  put.mockResolvedValue(undefined)
})
afterEach(() => {
  cleanup()
  getToolkitQueryClient().clear()
  localStorage.clear()
})

describe('useWorkspacePreference', () => {
  it('paints the browser cache first, then the server row', async () => {
    writeCachedWorkspace('cached')
    let resolve!: (v: { slug?: string }) => void
    get.mockReturnValue(new Promise((r) => (resolve = r)))
    const { result } = renderHook(() => useWorkspacePreference())
    expect(result.current.slug).toBe('cached')
    expect(result.current.settled).toBe(false)
    await act(async () => resolve({ slug: 'server' }))
    await waitFor(() => expect(result.current.slug).toBe('server'))
    expect(result.current.settled).toBe(true)
  })

  it('reads nothing and reports no slug while disabled (signed out)', () => {
    writeCachedWorkspace('cached')
    const { result } = renderHook(() => useWorkspacePreference({ enabled: false }))
    expect(get).not.toHaveBeenCalled()
    expect(result.current.slug).toBeNull()
  })

  it('seeds from the browser cache as it is when it turns on, not as it was at mount', () => {
    // Mounted signed out, then a sign-in writes a different user's cached slug: the hook must not
    // keep the one it saw at mount.
    get.mockReturnValue(new Promise(() => {}))
    signInAs('previous-user')
    writeCachedWorkspace('previous-user')
    const { result, rerender } = renderHook(({ enabled }) => useWorkspacePreference({ enabled }), {
      initialProps: { enabled: false },
    })
    signInAs('this-user')
    writeCachedWorkspace('this-user')
    rerender({ enabled: true })
    expect(result.current.slug).toBe('this-user')
  })

  it("never seeds from a previous user's cached slug", () => {
    get.mockReturnValue(new Promise(() => {}))
    signInAs('previous-user')
    writeCachedWorkspace('previous-users-workspace')
    signInAs('this-user')
    const { result } = renderHook(() => useWorkspacePreference())
    expect(result.current.slug).toBeNull()
  })

  it('a pick made while the first read is in flight is not overwritten when that read lands', async () => {
    let resolve!: (v: { slug?: string }) => void
    get.mockReturnValue(new Promise((r) => (resolve = r)))
    const { result } = renderHook(() => useWorkspacePreference())
    act(() => result.current.choose('acme'))
    await act(async () => resolve({ slug: 'me' }))
    await waitFor(() => expect(result.current.slug).toBe('acme'))
    await new Promise((r) => setTimeout(r, 0))
    expect(result.current.slug).toBe('acme')
  })

  it('choose() records the pick in the browser cache, the item cache and the server row', async () => {
    get.mockResolvedValue({ slug: 'me' })
    const { result } = renderHook(() => useWorkspacePreference())
    await waitFor(() => expect(result.current.slug).toBe('me'))
    act(() => result.current.choose('acme'))
    expect(result.current.slug).toBe('acme')
    expect(readCachedWorkspace()).toBe('acme')
    expect(put).toHaveBeenCalledWith({ slug: 'acme' })
  })
})
