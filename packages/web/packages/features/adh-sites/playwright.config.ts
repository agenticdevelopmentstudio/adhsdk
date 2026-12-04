import { defineConfig, devices } from "@playwright/test";

// Browser checks for the Sites panes' primary flows (Data, Files, Archived and settings) and a
// live site's waiting states, run with
// `pnpm run test:e2e`. The fixture host is served by Vite from e2e/fixture and draws one REAL pane
// over the real data tier; each spec answers the pane's `/api/...` calls itself. The waiting
// states spec sets its own widths (375, 768 and 1440) inside this one project.
const port = 5318;

export default defineConfig({
  testDir: "e2e",
  fullyParallel: true,
  forbidOnly: !!process.env.CI,
  reporter: "list",
  use: { baseURL: `http://localhost:${port}` },
  projects: [
    { name: "desktop-1440", use: { ...devices["Desktop Chrome"], viewport: { width: 1440, height: 900 } } },
  ],
  webServer: {
    command: `vite --config e2e/vite.config.ts --port ${port}`,
    url: `http://localhost:${port}`,
    reuseExistingServer: !process.env.CI,
  },
});
