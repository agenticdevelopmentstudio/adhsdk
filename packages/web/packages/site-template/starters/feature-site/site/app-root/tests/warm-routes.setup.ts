import { test as setup, expect } from "@playwright/test";

// `next dev` compiles each route on its first request. Under a full, fully parallel run those
// first compiles contend with each other and with family-leak's serial suite, and whichever test
// happens to load a cold route first pays for it against its own budget. Load every route the
// specs visit once, here, before any of them runs, so no test's budget includes a compile.
const ROUTES = ["/", "/privacy", "/terms", "/home"];

setup("warm every route the specs load", async ({ request }) => {
  setup.setTimeout(240_000);
  for (const path of ROUTES) {
    const response = await request.get(path, { timeout: 120_000, maxRedirects: 0 });
    expect(response.status(), `GET ${path}`).toBeLessThan(500);
  }
});
