import tailwindcss from "@tailwindcss/postcss";
import { fileURLToPath } from "node:url";
import { defineConfig } from "vite";

// Serves the Sites panes fixture (e2e/fixture) for the Playwright specs. Kept apart from the
// package's vitest config and from tsup, so neither picks it up. The workspace packages resolve to
// their sources through the `development` export condition, as they do under `next dev`.
export default defineConfig({
  root: fileURLToPath(new URL("./fixture", import.meta.url)),
  oxc: { jsx: { runtime: "automatic" } },
  css: { postcss: { plugins: [tailwindcss()] } },
  resolve: { conditions: ["development", "browser", "module", "import", "default"] },
  server: { strictPort: true },
});
