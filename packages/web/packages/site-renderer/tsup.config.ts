import { defineConfig } from 'tsup';

// The JSON catalog snapshot is bundled: only React and the other @adh-sdk packages stay external.
export default defineConfig({
  entry: ['src/index.ts', 'src/live-site.tsx'],
  format: ['esm'],
  dts: false,
  sourcemap: true,
  clean: true,
  external: ['react', 'react-dom', /^@adh-sdk\//],
});
