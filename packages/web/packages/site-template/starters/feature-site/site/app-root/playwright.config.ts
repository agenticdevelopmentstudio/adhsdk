import { defineConfig, devices } from "@playwright/test";

const PORT = __SITE_PORT__;
const baseURL = `http://localhost:${PORT}`;
// The authorization server the dev server is built against. Nothing listens there: the smoke
// spec intercepts it, so `/home`'s sign-in redirect is checked against a known AS host instead
// of the same-origin `/api` fallback an unset NEXT_PUBLIC_AUTH_API_URL would give.
export const AUTH_API_URL = "http://auth.smoke.localhost";

export default defineConfig({
  testDir: "./tests",
  fullyParallel: true,
  forbidOnly: !!process.env.CI,
  retries: process.env.CI ? 1 : 0,
  reporter: "list",
  use: { baseURL, trace: "on-first-retry" },
  projects: [
    // Compiles every route once before the specs run (see tests/warm-routes.setup.ts).
    { name: "warm-routes", testMatch: /warm-routes\.setup\.ts/ },
    {
      name: "mobile-375",
      dependencies: ["warm-routes"],
      use: { ...devices["Desktop Chrome"], viewport: { width: 375, height: 812 } },
    },
    {
      name: "tablet-768",
      dependencies: ["warm-routes"],
      use: { ...devices["Desktop Chrome"], viewport: { width: 768, height: 1024 } },
    },
    {
      name: "desktop-1440",
      dependencies: ["warm-routes"],
      use: { ...devices["Desktop Chrome"], viewport: { width: 1440, height: 900 } },
    },
  ],
  webServer: {
    command: "npm run dev",
    env: { NEXT_PUBLIC_AUTH_API_URL: AUTH_API_URL },
    url: baseURL,
    reuseExistingServer: !process.env.CI,
    timeout: 120_000,
  },
});
