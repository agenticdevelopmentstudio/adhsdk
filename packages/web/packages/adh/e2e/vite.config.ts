import tailwindcss from "@tailwindcss/postcss"
import { fileURLToPath } from "node:url"
import { defineConfig } from "vite"

const src = fileURLToPath(new URL("../src/", import.meta.url))

// Serves the header fixture (e2e/fixture) for the Playwright specs. Kept apart from the package's
// vitest config (`dir: 'src'`) and from tsup, so neither picks it up. The workspace packages
// resolve to their sources through the `development` export condition, as they do under
// `next dev` (the same setup as features/adh-sites/e2e/vite.config.ts).
export default defineConfig({
  root: fileURLToPath(new URL("./fixture", import.meta.url)),
  oxc: { jsx: { runtime: "automatic" } },
  css: { postcss: { plugins: [tailwindcss()] } },
  resolve: {
    conditions: ["development", "browser", "module", "import", "default"],
    // This package imports ITSELF by package path (AvatarMenu reaches
    // `@adh-sdk/adh/layout/SlideNavigation`). Mapped straight at source, as tsconfig.json's
    // `paths` maps them for tsc; `header-auth` first, the one subpath whose name does not mirror
    // its directory.
    alias: [
      { find: /^@adh-sdk\/adh\/header-auth$/, replacement: `${src}header/header-auth.ts` },
      { find: /^@adh-sdk\/adh\/(.*)$/, replacement: `${src}$1` },
    ],
  },
  // Next inlines `process.env.*` at build time, and next/link reads some; the fixture answers an
  // empty env, as when they are unset.
  define: { "process.env": "{}" },
  server: { strictPort: true },
})
