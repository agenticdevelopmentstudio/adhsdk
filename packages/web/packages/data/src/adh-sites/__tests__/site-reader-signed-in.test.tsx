// @vitest-environment jsdom
// useSiteReaderSignedIn (phase 10 review f1): markup that depends on the token must render as the
// server did while hydrating, so a signed-in browser does not fail hydration on "not available"'s
// Sign in link. The server snapshot is false; after hydration it is the real state.
import { act } from 'react'
import { renderToString } from 'react-dom/server'
import { hydrateRoot } from 'react-dom/client'
import { afterEach, describe, expect, it, vi } from 'vitest'

const token = vi.hoisted(() => ({ read: vi.fn<() => string | null>(() => 'tok') }))
vi.mock('@adh-sdk/auth/client', async (importOriginal) => ({
  ...(await importOriginal<typeof import('@adh-sdk/auth/client')>()),
  readAccessToken: token.read,
}))

import { useSiteReaderSignedIn } from '../index'

function Probe() {
  return <span>{useSiteReaderSignedIn() ? 'in' : 'out'}</span>
}

afterEach(() => {
  token.read.mockReset()
  token.read.mockReturnValue('tok')
  document.body.innerHTML = ''
})

describe('useSiteReaderSignedIn', () => {
  it('renders signed out on the server even when this browser holds a token', () => {
    expect(renderToString(<Probe />)).toContain('out')
  })

  it('hydrates the server HTML without a mismatch, then shows the real state', async () => {
    const container = document.createElement('div')
    container.innerHTML = renderToString(<Probe />)
    document.body.appendChild(container)
    const recoverable = vi.fn()
    await act(async () => {
      hydrateRoot(container, <Probe />, { onRecoverableError: recoverable })
    })
    expect(recoverable).not.toHaveBeenCalled()
    expect(container.textContent).toBe('in')
  })

  it('is false in a browser with no token', async () => {
    token.read.mockReturnValue(null)
    const container = document.createElement('div')
    container.innerHTML = renderToString(<Probe />)
    document.body.appendChild(container)
    await act(async () => {
      hydrateRoot(container, <Probe />)
    })
    expect(container.textContent).toBe('out')
  })
})
