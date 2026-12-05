import { afterEach, describe, expect, it, vi } from 'vitest'
import { render } from '@testing-library/react'
import { AppShell } from '../AppShell'

// Same stand-ins as appShellSettings.test.tsx: no app router under vitest, and the footer
// barrel reaches an unbuilt sibling package that this test has nothing to do with.
vi.mock('next/navigation', () => ({ usePathname: () => '/', useRouter: () => ({ push: () => {} }) }))
vi.mock('@adh-sdk/adh/footer', () => ({ SiteFooter: () => null }))

function flagRequests(fetchMock: ReturnType<typeof vi.fn>) {
  return fetchMock.mock.calls.filter(([url]) => String(url).includes('/api/v1/feature_flags'))
}

// The admin site's /api proxy reaches the admin API host, which refuses the anonymous public
// flag read with 401 on every page load. AppShell's backendFlags option is how it opts out.
describe('AppShell backendFlags', () => {
  afterEach(() => {
    vi.unstubAllGlobals()
  })

  function stubFetch() {
    const fetchMock = vi.fn(async () => new Response(JSON.stringify({ data: [] }), { status: 200 }))
    vi.stubGlobal('fetch', fetchMock)
    return fetchMock
  }

  it('reads the backend flags by default', async () => {
    const fetchMock = stubFetch()
    render(<AppShell header={null}>{null}</AppShell>)
    await vi.waitFor(() => expect(flagRequests(fetchMock)).toHaveLength(1))
  })

  it('makes no flag request when backendFlags is false', async () => {
    const fetchMock = stubFetch()
    render(
      <AppShell header={null} backendFlags={false}>
        {null}
      </AppShell>,
    )
    // Let the provider's effect run before asserting nothing was sent.
    await new Promise((resolve) => setTimeout(resolve, 20))
    expect(flagRequests(fetchMock)).toHaveLength(0)
  })
})
