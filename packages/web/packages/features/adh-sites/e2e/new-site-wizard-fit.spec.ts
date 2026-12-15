/**
 * The New site wizard fits its panes (adh-sites-ux-fixes phase 2, cases 2.1.1-2.1.8, 2.1.11-2.1.13):
 * at 1440x900 and 1920x1080 (and 2560x1440), no pane's dialog body scrolls - Starting point with
 * every template, Name, Arrange with no elements and with eight, Access and lifespan, and Done with
 * its address and commands. With more elements than the Page column holds, that column scrolls
 * inside the pane and the body still does not. Below 1440x900 (1280x720) the body may scroll, and
 * Next stays reachable.
 *
 * The fixture host draws the wizard (`?pane=wizard`); a small in-memory backend answers the address
 * read, the layout check and the create (`page.route`).
 */
import { expect, test, type Locator, type Page, type Route } from "@playwright/test";

const SITES = "/api/ecosystem/sites/eco-1";

function createdSite(body: { slug?: string; title?: string; templateKey?: string; document?: unknown }) {
  const slug = body.slug ?? "my-page";
  return {
    id: slug,
    ecosystemId: "eco-1",
    owner: { kind: "customer", id: "c1" },
    address: { ecosystem: "acme", site: slug, path: `/acme/sites/${slug}` },
    slug,
    title: body.title ?? "My page",
    description: null,
    templateKey: body.templateKey ?? "custom",
    themeKey: null,
    colorMode: "system",
    visibility: "ecosystem",
    state: "active",
    revision: 1,
    lifespan: { inactiveAfterMinutes: 1440, restartOnPush: true, archiveAfterMinutes: 1440 },
    lastActivityAt: null,
    stateChangedAt: null,
    schedule: { inactivatesAt: null, archivesAt: null, deletesAt: null },
    createdBy: "u1",
    createdAt: null,
    updatedAt: null,
    document: body.document ?? { schemaVersion: 1, root: [], elements: {} },
  };
}

/** The backend the wizard talks to: an empty ecosystem whose handle is `acme`. */
async function installBackend(page: Page) {
  await page.route(/\/api\//, (route: Route) => {
    const request = route.request();
    const path = decodeURIComponent(new URL(request.url()).pathname);
    const json = (body: unknown, status = 200) =>
      route.fulfill({ status, contentType: "application/json", body: JSON.stringify(body) });
    if (path === `${SITES}/address`) return json({ address: { handle: "acme" } });
    if (path === `${SITES}/validate` && request.method() === "POST") return json({ valid: true });
    if (path === SITES && request.method() === "POST") return json({ site: createdSite(request.postDataJSON()) }, 201);
    if (path === SITES) return json({ sites: [], nextCursor: null });
    return json({ error: "not_found" }, 404);
  });
}

const dialog = (page: Page) => page.getByRole("dialog");
const body = (page: Page) => dialog(page).locator('[data-slot="dialog-body"]');
const next = (page: Page) => dialog(page).getByRole("button", { name: "Next", exact: true });

/** How far a box's content runs past its height, in pixels; 0 when it does not scroll. */
async function overflow(box: Locator): Promise<number> {
  return box.evaluate((el) => Math.max(0, el.scrollHeight - el.clientHeight));
}

async function expectBodyFits(page: Page) {
  await expect(body(page)).toBeVisible();
  // A pixel of rounding is not a scroll.
  expect(await overflow(body(page))).toBeLessThanOrEqual(1);
}

async function open(page: Page) {
  await installBackend(page);
  await page.goto("/?pane=wizard");
  await expect(dialog(page).getByRole("radiogroup", { name: "Starting point" })).toBeVisible();
}

async function toName(page: Page) {
  await dialog(page).getByText("Custom", { exact: true }).click();
  await next(page).click();
  await expect(dialog(page).getByLabel("Title")).toBeVisible();
}

async function toArrange(page: Page) {
  await toName(page);
  await dialog(page).getByLabel("Title").fill("My page");
  await next(page).click();
  await expect(dialog(page).getByRole("region", { name: "Elements" })).toBeVisible();
}

const pageRows = (page: Page) => dialog(page).locator('[data-slot="site-arranger-page"]');

async function addDescriptions(page: Page, count: number) {
  const palette = dialog(page).getByRole("region", { name: "Elements" });
  for (let i = 0; i < count; i++) await palette.getByRole("button", { name: "Description", exact: true }).click();
}

async function toAccess(page: Page) {
  await toArrange(page);
  // A custom page goes on from Arrange only once it holds an element.
  await addDescriptions(page, 1);
  await next(page).click();
  await expect(dialog(page).getByRole("button", { name: "Create site" })).toBeVisible();
}

const FITTING = [
  { width: 1440, height: 900 },
  { width: 1920, height: 1080 },
  { width: 2560, height: 1440 },
];

for (const viewport of FITTING) {
  test.describe(`the wizard at ${viewport.width}x${viewport.height} (2.1.1-2.1.8, 2.1.11)`, () => {
    test.use({ viewport });

    test("Starting point shows every template with no body scroll", async ({ page }) => {
      await open(page);
      await expect(dialog(page).getByRole("radio")).toHaveCount(9);
      await expectBodyFits(page);
    });

    test("Name has no body scroll", async ({ page }) => {
      await open(page);
      await toName(page);
      await expectBodyFits(page);
    });

    test("Arrange has no body scroll with no elements and with eight", async ({ page }) => {
      await open(page);
      await toArrange(page);
      await expectBodyFits(page);
      await addDescriptions(page, 8);
      // Each element on the page is one selectable row.
      await expect(pageRows(page).locator("button[aria-pressed]")).toHaveCount(8);
      await expectBodyFits(page);
    });

    test("Arrange with nine or more elements scrolls the Page column inside the pane, never the body", async ({ page }) => {
      await open(page);
      await toArrange(page);
      await addDescriptions(page, 9);
      // Keep adding until the Page column holds more than it shows (a tall screen holds more).
      for (let added = 9; (await overflow(pageRows(page))) === 0 && added < 60; added++) await addDescriptions(page, 1);
      expect(await overflow(pageRows(page))).toBeGreaterThan(0);
      expect(await pageRows(page).evaluate((el) => getComputedStyle(el).overflowY)).toBe("auto");
      await expectBodyFits(page);
      // The column scrolls: its last row comes into view inside it.
      await pageRows(page).evaluate((el) => el.scrollTo({ top: el.scrollHeight }));
      expect(await pageRows(page).evaluate((el) => el.scrollTop)).toBeGreaterThan(0);
    });

    test("Access and lifespan has no body scroll", async ({ page }) => {
      await open(page);
      await toAccess(page);
      await expectBodyFits(page);
    });

    test("Done, with the address and its copy link, has no body scroll", async ({ page }) => {
      await open(page);
      await toAccess(page);
      await dialog(page).getByRole("button", { name: "Create site" }).click();
      await expect(dialog(page).getByText("My page is live.")).toBeVisible();
      await expect(dialog(page).getByRole("link", { name: /\/acme\/sites\/my-page/ })).toBeVisible();
      await expectBodyFits(page);
    });

    test("walking back from Arrange keeps the fit (2.1.13)", async ({ page }) => {
      await open(page);
      await toArrange(page);
      await addDescriptions(page, 3);
      await dialog(page).getByRole("button", { name: "Back" }).click();
      await expect(dialog(page).getByLabel("Title")).toBeVisible();
      await expectBodyFits(page);
      await dialog(page).getByRole("button", { name: "Back" }).click();
      await expect(dialog(page).getByRole("radiogroup", { name: "Starting point" })).toBeVisible();
      await expectBodyFits(page);
    });
  });
}

test.describe("the wizard below 1440x900 (2.1.12)", () => {
  test.use({ viewport: { width: 1280, height: 720 } });

  test("may scroll its body but keeps Next reachable on every pane", async ({ page }) => {
    await open(page);
    await expect(dialog(page)).toBeInViewport();
    await dialog(page).getByText("Custom", { exact: true }).click();
    await expect(next(page)).toBeInViewport();
    await next(page).click();
    await dialog(page).getByLabel("Title").fill("My page");
    await expect(next(page)).toBeInViewport();
    await next(page).click();
    await addDescriptions(page, 12);
    await expect(next(page)).toBeInViewport();
  });
});
