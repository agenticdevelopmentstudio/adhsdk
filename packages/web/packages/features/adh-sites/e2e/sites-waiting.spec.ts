/**
 * The waiting states of a live site (adh-sites-ui phase 6) in a real browser over the real data
 * tier and the real feed: the page a manager sees before anything is pushed (a block per part with
 * its commands and Copy), the part still empty once some data has arrived, and the page a visitor
 * sees (never a command), each at a phone, a tablet and a desktop width.
 *
 * The fixture host draws the Page topic (`?pane=page`, a manager) or the visitor's site
 * (`?pane=visitor`, signed out) and a small in-memory backend answers its reads (`page.route`). The
 * fixture has no access token, so the manager's feed opens no stream and polls; the visitor's
 * stream is refused, so it polls too. A window focus is a poll, which is how a spec makes the feed
 * read the data it has just pushed.
 */
import { expect, test, type Locator, type Page, type Route } from "@playwright/test";

const SITE = "/api/ecosystem/sites/eco-1/narratives-run";
const PUBLIC = "/api/public/sites/acme";

/** A page with a Markdown body bound to `content` and a list of links bound to `links`. */
const DOCUMENT = {
  schemaVersion: 1,
  root: ["body", "links"],
  elements: {
    body: { type: "markdown", props: { content: { $data: "/content" } } },
    links: { type: "link-list", props: { links: { $data: "/links" } } },
  },
};

const SITE_ROW = {
  id: "narratives-run",
  ecosystemId: "eco-1",
  owner: { kind: "customer", id: "c1" },
  address: { ecosystem: "acme", site: "narratives-run", path: "/acme/sites/narratives-run" },
  slug: "narratives-run",
  title: "Narratives run",
  description: "Where the run stands",
  templateKey: "run-monitor",
  themeKey: null,
  colorMode: "system",
  visibility: "public",
  state: "active",
  revision: 1,
  lifespan: { inactiveAfterMinutes: 1440, restartOnPush: true, archiveAfterMinutes: 1440 },
  lastActivityAt: null,
  stateChangedAt: null,
  schedule: { inactivatesAt: null, archivesAt: null, deletesAt: null },
  createdBy: "u1",
  createdAt: null,
  updatedAt: null,
  document: DOCUMENT,
};

/** The site's backend, for its manager and its visitors alike: one site, its data, no logs or files. */
class FakeBackend {
  data: Record<string, unknown> = {};

  async install(page: Page) {
    await page.route(/\/api\//, (route) => this.handle(route));
  }

  private json(route: Route, body: unknown, status = 200) {
    return route.fulfill({ status, contentType: "application/json", body: JSON.stringify(body) });
  }

  private handle(route: Route) {
    const url = new URL(route.request().url());
    const path = decodeURIComponent(url.pathname);
    // The owner's card: none, so the page names the owner `@acme`.
    if (path.startsWith("/api/v1/")) return this.json(route, { error: "not_found" }, 404);
    // The lists: the ecosystem's (a manager's frame) and the owner's (a visitor's).
    if (path === "/api/ecosystem/sites/eco-1" || path === PUBLIC)
      return this.json(route, { sites: [SITE_ROW], nextCursor: null });
    if (path === "/api/ecosystem/sites/eco-1/address") return this.json(route, { address: { handle: "acme" } });
    const base = path.startsWith(SITE) ? SITE : path.startsWith(`${PUBLIC}/narratives-run`) ? `${PUBLIC}/narratives-run` : null;
    if (!base) return this.json(route, { error: "not_found" }, 404);
    const rest = path.slice(base.length);
    if (rest === "") return this.json(route, { site: SITE_ROW });
    if (rest === "/data") {
      const documents = Object.keys(this.data).map((key) => ({
        key,
        format: "json",
        revision: 1,
        bytes: JSON.stringify(this.data[key]).length,
        updatedAt: null,
      }));
      return this.json(route, { data: this.data, documents });
    }
    if (rest === "/logs") return this.json(route, { streams: [] });
    if (rest === "/files") return this.json(route, { files: [] });
    // The stream: refused, so the feed polls.
    if (rest === "/stream") return route.fulfill({ status: 503, body: "" });
    return this.json(route, { error: "not_found" }, 404);
  }
}

async function open(page: Page, pane: "page" | "visitor", backend = new FakeBackend()) {
  await backend.install(page);
  await page.goto(`/?pane=${pane}`);
  return backend;
}

/** Push to the site, then poll until the page has read it (a window focus is the feed's poll). */
async function pushAndPoll(page: Page, backend: FakeBackend, key: string, value: unknown, shows: string) {
  backend.data[key] = value;
  await expect(async () => {
    await page.evaluate(() => window.dispatchEvent(new Event("focus")));
    await expect(page.getByText(shows)).toBeVisible({ timeout: 1000 });
  }).toPass({ timeout: 15_000 });
}

/**
 * Nothing in the waiting state is wider than the window, and nothing in it scrolls sideways, at
 * this width: `root` is the waiting state's own container (the whole page for a visitor).
 */
async function expectFitsTheWidth(root: Locator) {
  const overflow = await root.evaluate((container) => {
    const width = document.documentElement.clientWidth;
    const all = [container, ...container.querySelectorAll("*")];
    const wide = all.filter((el) => {
      const box = el.getBoundingClientRect();
      return box.width > 0 && box.right > width + 1;
    });
    const scrollers = all.filter(
      (el) => getComputedStyle(el).overflowX !== "visible" && el.scrollWidth > el.clientWidth + 1,
    );
    return {
      wide: wide.map((el) => el.outerHTML.slice(0, 80)),
      // A code block wraps its commands, so nothing on the page scrolls sideways either.
      scrollers: scrollers.map((el) => el.outerHTML.slice(0, 80)),
    };
  });
  expect(overflow).toEqual({ wide: [], scrollers: [] });
}

const WIDTHS = [
  { name: "phone", width: 375, height: 812 },
  { name: "tablet", width: 768, height: 1024 },
  { name: "desktop", width: 1440, height: 900 },
];

for (const size of WIDTHS) {
  test.describe(`at ${size.width} (${size.name})`, () => {
    test.beforeEach(async ({ page }) => {
      await page.setViewportSize({ width: size.width, height: size.height });
    });

    test("a manager's unfed page names each part with its commands, and fits the width", async ({ page }) => {
      await open(page, "page");
      await expect(page.getByRole("heading", { level: 1, name: "Narratives run" })).toBeVisible();
      await expect(page.getByText("Where the run stands")).toBeVisible();
      const panel = page.getByRole("region", { name: "This site has no data yet" });
      await expect(panel).toBeVisible();
      await expect(panel.getByText(/It has two parts\./)).toBeVisible();
      await expect(panel.getByText("Page text", { exact: true })).toBeVisible();
      await expect(panel.getByText("Links", { exact: true })).toBeVisible();
      await expect(panel.getByText("no data yet", { exact: true })).toHaveCount(2);
      await expect(panel.getByText(/adh sites data put -E eco-1 narratives-run content/)).toBeVisible();
      await expect(panel.getByText(/adh sites data put -E eco-1 narratives-run links/)).toBeVisible();
      await expect(panel.getByRole("button", { name: "Copy code" })).toHaveCount(2);
      await expect(panel.getByText(/^Listening\./)).toBeVisible();
      await expectFitsTheWidth(panel);
      await expectFitsTheWidth(page.getByRole("heading", { level: 1, name: "Narratives run" }));
      // The site's button bar keeps every labelled action on screen: it wraps rather than run off.
      const bar = page.getByRole("toolbar", { name: "Site actions" });
      for (const name of ["Deactivate", "Extend", "Open in new tab", "Settings…"]) {
        await expect(bar.getByRole("button", { name })).toBeVisible();
      }
      await expectFitsTheWidth(bar);
    });

    test("a visitor's unfed page says nothing has been published, with no command or key", async ({ page }) => {
      await open(page, "visitor");
      await expect(page.getByRole("navigation", { name: "Site" })).toContainText("Narratives run");
      await expect(page.getByText("Nothing has been published here yet")).toBeVisible();
      await expect(page.getByText(/adh sites/)).toHaveCount(0);
      await expect(page.getByText("This site has no data yet")).toHaveCount(0);
      await expect(page.getByRole("button", { name: "Copy code" })).toHaveCount(0);
      await expect(page.locator("html")).toHaveJSProperty("scrollWidth", size.width);
      await expectFitsTheWidth(page.locator("body"));
    });
  });
}

// Settings… stays at the right however the bar wraps: at 320 it shares the second line with
// "Open in new tab"; at 420 the first three actions fill the first line and Settings… wraps alone,
// which is where a spacer left it at the left.
for (const width of [320, 420]) {
  test(`at ${width}, the site's button bar wraps and keeps Settings… at the right`, async ({ page }) => {
    await page.setViewportSize({ width, height: 640 });
    await open(page, "page");
    const bar = page.getByRole("toolbar", { name: "Site actions" });
    await expect(bar.getByRole("button", { name: "Settings…" })).toBeVisible();
    await expectFitsTheWidth(bar);
    // Settings… ends at the bar's content edge (inside its right padding) on whichever line it
    // lands, rather than starting at the left of a line of its own.
    const gap = await bar.evaluate((el) => {
      const contentRight = el.getBoundingClientRect().right - parseFloat(getComputedStyle(el).paddingRight);
      const button = [...el.querySelectorAll("button")].find((b) => b.textContent?.includes("Settings…"))!;
      return contentRight - button.getBoundingClientRect().right;
    });
    expect(Math.abs(gap), "Settings… is not at the right end of the bar").toBeLessThanOrEqual(2);
  });
}

test.describe("Copy", () => {
  test("copies a part's commands exactly as they are shown", async ({ page, context }) => {
    await context.grantPermissions(["clipboard-read", "clipboard-write"]);
    await open(page, "page");
    const panel = page.getByRole("region", { name: "This site has no data yet" });
    const block = panel.locator("li").filter({ hasText: "Page text" });
    const shown = await block.locator("pre code").textContent();
    expect(shown).toMatch(/^adh sites data put -E eco-1 narratives-run content /);

    const copy = block.getByRole("button", { name: "Copy code" });
    await copy.click();
    await expect(copy).toHaveAttribute("title", "Copied!");
    expect(await page.evaluate(() => navigator.clipboard.readText())).toBe(shown);
  });
});

test.describe("Fed", () => {
  test("a manager's page redraws once data arrives, and the part still empty shows its own commands", async ({
    page,
  }) => {
    const backend = await open(page, "page");
    await expect(page.getByRole("region", { name: "This site has no data yet" })).toBeVisible();

    await pushAndPoll(page, backend, "content", "The run is on step three.", "The run is on step three.");
    await expect(page.getByRole("region", { name: "This site has no data yet" })).toHaveCount(0);
    await expect(page.getByText(/has no data yet\./)).toContainText("Links has no data yet.");
    await expect(page.getByText(/adh sites data put -E eco-1 narratives-run links/)).toBeVisible();
    await expect(page.getByText(/adh sites data put -E eco-1 narratives-run content/)).toHaveCount(0);
  });

  test("a visitor's page redraws once data arrives, and the part still empty draws nothing", async ({ page }) => {
    const backend = await open(page, "visitor");
    await expect(page.getByText("Nothing has been published here yet")).toBeVisible();

    await pushAndPoll(page, backend, "content", "The run is on step three.", "The run is on step three.");
    await expect(page.getByText("Nothing has been published here yet")).toHaveCount(0);
    await expect(page.getByText(/has no data yet/)).toHaveCount(0);
    await expect(page.getByText(/adh sites/)).toHaveCount(0);
  });
});
