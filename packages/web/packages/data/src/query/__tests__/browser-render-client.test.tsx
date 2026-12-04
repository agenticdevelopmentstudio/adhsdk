/// <reference types="@testing-library/jest-dom/vitest" />
import { render } from '@testing-library/react'
import { QueryClient, QueryClientProvider } from '@tanstack/react-query'
import { describe, expect, it } from 'vitest'
import { ToolkitQueryProvider, getToolkitQueryClient, useToolkitQueryClient } from '../index'

// The browser half of phase 7's per-render client: in the browser nothing changes. A hook gets
// the module singleton whatever provider (or none) is above it; context is consulted only on the
// server (server-render-client.test.tsx).
describe('useToolkitQueryClient in the browser', () => {
  it('is the singleton under a ToolkitQueryProvider, with none, and under a foreign provider', () => {
    const seen: unknown[] = []
    function Probe() {
      seen.push(useToolkitQueryClient())
      return null
    }
    render(
      <>
        <ToolkitQueryProvider>
          <Probe />
        </ToolkitQueryProvider>
        <Probe />
        <QueryClientProvider client={new QueryClient()}>
          <Probe />
        </QueryClientProvider>
      </>,
    )
    expect(seen).toHaveLength(3)
    for (const client of seen) expect(client).toBe(getToolkitQueryClient())
  })
})
