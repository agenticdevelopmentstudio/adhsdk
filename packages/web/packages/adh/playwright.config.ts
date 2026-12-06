import { defineConfig, devices } from "@playwright/test"

// Browser checks for the adh package's chrome, run with `pnpm run test:e2e`. The fixture host is
// served by Vite from e2e/fixture; each project is one of the widths the hub is laid out for. Same
// shape as the ui package's harness (packages/ui/playwright.config.ts).
const port = 5319

export default defineConfig({
  testDir: "e2e",
  fullyParallel: true,
  forbidOnly: !!process.env.CI,
  reporter: "list",
  use: { baseURL: `http://localhost:${port}` },
  projects: [
    { name: "mobile-375", use: { ...devices["Desktop Chrome"], viewport: { width: 375, height: 667 } } },
    { name: "tablet-768", use: { ...devices["Desktop Chrome"], viewport: { width: 768, height: 1024 } } },
    { name: "desktop-1440", use: { ...devices["Desktop Chrome"], viewport: { width: 1440, height: 900 } } },
  ],
  webServer: {
    command: `vite --config e2e/vite.config.ts --port ${port}`,
    url: `http://localhost:${port}`,
    reuseExistingServer: !process.env.CI,
  },
})
