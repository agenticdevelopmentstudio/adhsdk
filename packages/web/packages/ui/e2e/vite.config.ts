import tailwindcss from "@tailwindcss/postcss"
import { fileURLToPath } from "node:url"
import { defineConfig } from "vite"

// Serves the button-bar fixture (e2e/fixture) for the Playwright spec. Kept apart from the
// package's vitest config (`dir: 'src'`) and from tsup, so neither picks it up.
export default defineConfig({
  root: fileURLToPath(new URL("./fixture", import.meta.url)),
  oxc: { jsx: { runtime: "automatic" } },
  css: { postcss: { plugins: [tailwindcss()] } },
  server: { strictPort: true },
})
