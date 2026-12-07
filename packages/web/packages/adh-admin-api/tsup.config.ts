import { defineConfig } from 'tsup'
import { preserveDirectivesPlugin } from 'esbuild-plugin-preserve-directives'

// Built the way @adh-sdk/data is (this package sits beside it, not under features/, so it
// does not reach up into features/tsup.preset.ts): ESM, browser, code splitting, directives
// preserved, react and the sibling toolkit packages external. One entry per published
// subpath in package.json's `exports`; `http.ts` is internal and has no entry.
export default defineConfig({
  entry: [
    'src/index.ts',
    'src/admin.ts',
    'src/auth-config.ts',
    'src/ecosystem-ids.ts',
    'src/hub-settings.ts',
    'src/insight.ts',
    'src/invitations.ts',
    'src/llm-providers.ts',
    'src/memberships.ts',
    'src/processing.ts',
    'src/reserved-identifiers.ts',
    'src/usage.ts',
    'src/windowed.ts',
    'src/support.ts',
    'src/move.ts',
    'src/client-slug.ts',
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
