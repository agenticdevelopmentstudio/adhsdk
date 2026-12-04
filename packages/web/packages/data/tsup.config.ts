import { defineConfig } from 'tsup'
import { preserveDirectivesPlugin } from 'esbuild-plugin-preserve-directives'

export default defineConfig({
  entry: [
    'src/index.ts',
    'src/query/index.tsx',
    // No "use client": the persistence API and constants, importable from server code. Shares
    // `src/query/persist.ts` with the entry above through a split chunk, so both reach ONE state.
    'src/query-persist/index.ts',
    // Server only, published as `./server`: the workspace bootstrap read for a server component.
    // Imports nothing but types, so no "use client" chunk reaches it (tools/check_boundaries.py).
    'src/server/index.ts',
    'src/projects/index.ts',
    'src/reactions/index.ts',
    'src/teams/index.ts',
    'src/ecosystems/index.ts',
    'src/monitored-sites/index.ts',
    'src/markdown/index.ts',
    'src/notes/index.ts',
    'src/docs/index.ts',
    'src/personas/index.ts',
    'src/security/index.ts',
    'src/integrations/index.ts',
    'src/gamification/index.ts',
    'src/games/index.ts',
    'src/invitations/index.ts',
    'src/access/index.ts',
    'src/ownership/index.ts',
    'src/stream/index.ts',
    'src/organizations/index.ts',
    'src/ecosystem-config/index.ts',
    'src/profile/index.ts',
    'src/sets/index.ts',
    'src/jobs/index.ts',
    'src/product-admin/index.ts',
    'src/product-sites/index.ts',
    'src/adh-sites/index.ts',
    // Server only (`fetchPublicSiteMeta`), published as `./adh-sites/server`: its own entry, never
    // re-exported from the client barrel above, so a client bundle cannot reach it.
    'src/adh-sites/public-site-meta.ts',
    'src/support/index.ts',
  ],
  outDir: 'dist',
  format: ['esm'],
  target: 'es2022',
  platform: 'browser',
  sourcemap: true,
  clean: true,
  dts: false,
  bundle: true,
  splitting: true,
  outExtension: () => ({ js: '.js' }),
  external: [/^react/, /^@adh-sdk\//],
  esbuildPlugins: [
    preserveDirectivesPlugin({
      directives: ['use client', 'use server'],
      include: /\.(js|ts|jsx|tsx)$/,
      exclude: /node_modules/,
    }),
  ],
})
