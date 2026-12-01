import { defineConfig } from 'vitest/config'

// Self-contained config so `pnpm --filter @adh-sdk/site-renderer run test` (cwd = this package)
// discovers src/__tests__/*. Vitest walks up to the workspace-root config but keeps cwd as its
// root, so the root's `dir: './packages'` would resolve to a folder that does not exist here. We
// reuse the root setup file for its jest-dom/localStorage/ResizeObserver/matchMedia shims.
export default defineConfig({
  test: {
    environment: 'jsdom',
    globals: true,
    setupFiles: ['../../vitest.setup.ts'],
    dir: 'src',
  },
})
