import { defineConfig } from 'tsup';
import { preserveDirectivesPlugin } from 'esbuild-plugin-preserve-directives';

// The JSON catalog snapshot is bundled: only React and the other @adh-sdk packages stay external.
export default defineConfig({
  // `live-skeleton.tsx` is its own entry (`./skeleton`): a host's loading fallback, ui only.
  entry: ['src/index.ts', 'src/live-site.tsx', 'src/live-skeleton.tsx'],
  format: ['esm'],
  dts: false,
  sourcemap: true,
  clean: true,
  external: ['react', 'react-dom', /^@adh-sdk\//],
  // `renderer.tsx` and `live-site.tsx` open with 'use client' (hooks, an error boundary); esbuild
  // drops directives when it bundles, so this puts them back on every output that includes them.
  // The plugin reads only a file's first five lines, so the directive goes above the doc comment.
  esbuildPlugins: [
    preserveDirectivesPlugin({
      directives: ['use client', 'use server'],
      include: /\.(js|ts|jsx|tsx)$/,
      exclude: /node_modules/,
    }),
  ],
});
