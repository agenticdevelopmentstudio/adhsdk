import { defineConfig } from 'vitest/config'

// Self-contained config so `pnpm --filter @adh-sdk/adh-admin-api run test` (cwd = this
// package) discovers src/**/__tests__/*. The workspace-root config excludes every package
// that owns a config, so this is the only one that runs these tests. It reuses the root
// setup file for its jsdom shims, and data's own setup, which clears the module-scope query
// client between tests (this package's hooks run on that client).
export default defineConfig({
  test: {
    environment: 'jsdom',
    globals: true,
    setupFiles: ['../../vitest.setup.ts', '../data/vitest-setup.ts'],
    dir: 'src',
  },
})
