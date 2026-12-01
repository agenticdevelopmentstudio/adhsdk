import { test, expect } from "@playwright/test";
import { PRIVACY_POLICY_URL, TERMS_OF_USE_URL } from "@adh-sdk/adh-registry";
import { AUTH_API_URL } from "../playwright.config";

import landing from "../src/landing.json" with { type: "json" };

// `/` is the site template's frame: content-buildr writes the hero from adhcontent's
// content/__SITE_ID__website/landing/sites/__SITE_ID__.md, and `content.py check` fails
// on drift. The frame's own machinery is tested in @adh-sdk/site-template, the kit's in
// @adh-sdk/landing. What is left here is that each page renders, wears the chrome it should, and
// is this site's page and not another site's: the hero's headline is the one its landing content
// words, read from that content rather than spelled here.

test("home page is the frame: its drawer, footer and hero", async ({ page }) => {
  await page.goto("/");

  // The frame's chrome, not the family's: its footer and its site drawer.
  await expect(page.getByRole("contentinfo")).toBeVisible();
  await expect(page.getByRole("navigation", { name: "Site", includeHidden: true })).toHaveCount(1);

  await expect(page.getByRole("heading", { level: 1 })).toHaveText(landing.hero.headline);
  await expect(page.locator("main.lp-flow")).toHaveCount(1);

  // No family band: the site is not a member of the shared family copy.
  await expect(page.locator("#family")).toHaveCount(0);

  // The footer reaches the family's legal pages, which live on the hub at permanent URLs
  // (adh-registry's sites/legal.ts), not this site's own /privacy and /terms.
  await expect(page.getByRole("contentinfo").locator(`a[href="${PRIVACY_POLICY_URL}"]`)).toHaveCount(1);
  await expect(page.getByRole("contentinfo").locator(`a[href="${TERMS_OF_USE_URL}"]`)).toHaveCount(1);
});

test("the legal pages keep the family shell", async ({ page }) => {
  for (const path of ["/privacy", "/terms"]) {
    await page.goto(path);
    await expect(page.getByRole("banner")).toBeVisible();
    await expect(page.locator(".adh-__SITE_ID__")).toHaveCount(1);
  }
});

test("/home without a session leaves for hub sign-in", async ({ page }) => {
  // HomeGate starts the SSO round trip: the browser leaves this origin for the authorization
  // server's authorize URL, as the hub's `adh` client. The AS is stubbed (nothing listens at
  // AUTH_API_URL); its answer to the silent-SSO preflight is not `allowed`, so the only way off
  // `/home` is HomeGate's own redirect.
  await page.route(`${AUTH_API_URL}/**`, (route) =>
    route.fulfill({ status: 200, contentType: "text/html", body: "<title>AS stub</title>" }),
  );
  await page.goto("/home");
  await page.waitForURL((url) => url.origin === AUTH_API_URL, { timeout: 30_000 });
  const authorize = new URL(page.url());
  expect(authorize.pathname).toBe("/oauth/signin/authorize");
  expect(authorize.searchParams.get("clientId")).toBe("adh");
});
