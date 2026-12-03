import { test, expect, type Page } from "@playwright/test";
import { AUTH_API_URL } from "../playwright.config";

// The header's workspace menu, which `site.config.ts` opts this site into by mounting adh's
// `SiteWorkspacesMenuProvider` (preference mode). Signed in, the switcher on every route (`/`'s
// frame header and the family shell's) is the workspace menu: personal and organization
// workspaces, the current one the stored preference, else the personal one; a pick records the
// preference and stays on the page. Signed out, the site menu, and no workspace request.
//
// Sign-in is seeded, not performed (nothing listens for a real sign-in here): an init script
// writes the AuthProvider's optimistic restore (`auth_tokens` and `auth_tokens:user`), as
// personaregistry's persona-profile.spec.ts does, and `page.route` answers every call the restore
// and the feed make. The access token is an unsigned JWT whose payload carries `sub`, because the
// feed gates on `useTokenSubject`, which decodes that payload. playwright.config.ts runs every
// case at 375, 768 and 1440 px.

const SUB = "usr_e2e";

/** `<header>.<payload>.<signature>`, base64url, with only the claim the feed reads. */
function unsignedJwt(claims: Record<string, unknown>): string {
  const part = (value: unknown): string => Buffer.from(JSON.stringify(value)).toString("base64url");
  return `${part({ alg: "none", typ: "JWT" })}.${part(claims)}.sig`;
}

const ACCESS_TOKEN = unsignedJwt({ sub: SUB });

/** The cached `AuthUser` the optimistic restore reads (`id` a string, `capabilities` an array). */
const CACHED_USER = {
  id: SUB,
  email: "e2e@example.com",
  name: "E2E Person",
  avatarUrl: "",
  slug: null,
  capabilities: [],
  authMethods: [],
  attributes: [],
};

/** The same person as `GET /api/v1/account` returns them (a `V1User`). */
const V1_USER = { id: SUB, email: CACHED_USER.email, name: CACHED_USER.name, avatar_url: null, slug: null, capabilities: [] };

/** `/v1/workspaces` rows: a nameless personal workspace (labelled "My Workspace"), an
 *  organization, and a team, which a preference menu never lists. */
const WORKSPACE_ROWS = [
  { object: "workspace", slug: "mf", name: "", type: "individual" },
  { object: "workspace", slug: "acme", name: "Acme", type: "organization" },
  { object: "workspace", slug: "acme-platform", name: "Platform", type: "team" },
];

const ROUTES = ["/", "/privacy", "/terms"];

const workspaceTrigger = (page: Page) => page.getByRole("button", { name: /— switch workspace$/ });
const siteTrigger = (page: Page) => page.getByRole("button", { name: /— switch site$/ });

const isWorkspacesCall = (url: URL): boolean => url.pathname === "/api/v1/workspaces";
/** The preference read: `GET /api/v1/account?include[]=workspace_prefs`. */
const isPreferenceRead = (url: URL): boolean =>
  url.pathname === "/api/v1/account" && url.searchParams.getAll("include[]").includes("workspace_prefs");

/** Routes every call the pages make. Playwright matches the LAST registered route first, so the
 *  `/api` 404 fallback goes first and the specific mocks after it. */
async function mockBackend(page: Page): Promise<void> {
  await page.route("**/api/**", (route) =>
    route.fulfill({ status: 404, contentType: "application/json", body: "{}" }),
  );
  // Nothing listens at the authorization server (as in smoke.spec.ts).
  await page.route(`${AUTH_API_URL}/**`, (route) =>
    route.fulfill({ status: 200, contentType: "text/html", body: "<title>AS stub</title>" }),
  );
}

type SignedIn = {
  /** The JSON bodies of every `POST /api/v1/account` (a pick writes the preference there). */
  posts: unknown[];
};

/** Seeds a signed-in session and answers the account, preference and workspace calls. `prefs` is
 *  what the server holds as the caller's workspace preference. */
async function signIn(page: Page, prefs: { slug?: string } = {}): Promise<SignedIn> {
  const posts: unknown[] = [];
  await mockBackend(page);

  await page.addInitScript(
    ({ token, user }) => {
      window.localStorage.setItem("auth_tokens", JSON.stringify({ accessToken: token, refreshToken: "" }));
      window.localStorage.setItem("auth_tokens:user", JSON.stringify(user));
    },
    { token: ACCESS_TOKEN, user: CACHED_USER },
  );

  await page.route(
    (url) => url.pathname === "/api/v1/account",
    async (route) => {
      const request = route.request();
      if (request.method() === "POST") {
        posts.push(request.postDataJSON());
        return route.fulfill({ status: 200, contentType: "application/json", body: "{}" });
      }
      const url = new URL(request.url());
      const withPrefs = url.searchParams.getAll("include[]").includes("workspace_prefs");
      const body = withPrefs ? { ...V1_USER, workspace_prefs: { prefs } } : V1_USER;
      return route.fulfill({ status: 200, contentType: "application/json", body: JSON.stringify(body) });
    },
  );

  await page.route(isWorkspacesCall, (route) =>
    route.fulfill({
      status: 200,
      contentType: "application/json",
      body: JSON.stringify({ object: "list", data: WORKSPACE_ROWS, has_more: false }),
    }),
  );

  return { posts };
}

test.describe("signed out", () => {
  test("every route shows the site menu and asks for no workspaces", async ({ page }) => {
    await mockBackend(page);
    const workspaceCalls: string[] = [];
    page.on("request", (request) => {
      if (isWorkspacesCall(new URL(request.url()))) workspaceCalls.push(request.url());
    });

    for (const path of ROUTES) {
      await page.goto(path);
      // The trigger is server-rendered, so it shows before any client code runs. Wait for the page
      // to hydrate and go quiet, so a request a client effect would send has been sent.
      await page.waitForLoadState("networkidle");
      await expect(siteTrigger(page)).toBeVisible();
      await expect(workspaceTrigger(page)).toHaveCount(0);
    }
    expect(workspaceCalls).toEqual([]);
  });
});

test.describe("signed in", () => {
  test("every route shows the workspace menu, with the personal workspace current", async ({ page }) => {
    await signIn(page);

    for (const path of [...ROUTES, "/home"]) {
      await page.goto(path);
      await expect(workspaceTrigger(page)).toHaveAccessibleName("My Workspace — switch workspace");
      await expect(siteTrigger(page)).toHaveCount(0);
    }
  });

  test("the menu lists the personal workspace and organizations, not teams", async ({ page }) => {
    await signIn(page);
    await page.goto("/privacy");

    await workspaceTrigger(page).click();
    // By name, not by count: at 375 the header's nav links collapse into this same menu.
    const personal = page.getByRole("menuitem", { name: "My Workspace" });
    await expect(personal).toBeVisible();
    // A satellite row carries no href, so it is current as "true", never "page".
    await expect(personal).toHaveAttribute("aria-current", "true");
    await expect(page.getByRole("menuitem", { name: "Acme" })).toBeVisible();
    await expect(page.getByRole("menuitem", { name: "Platform" })).toHaveCount(0);
  });

  test("a stored preference is the current workspace", async ({ page }) => {
    await signIn(page, { slug: "acme" });
    await page.goto("/");

    await expect(workspaceTrigger(page)).toHaveAccessibleName("Acme Workspace — switch workspace");
  });

  test("with no cached preference, the trigger names no workspace until the server's preference is in", async ({
    page,
  }) => {
    await signIn(page, { slug: "acme" });
    // Hold the preference read (registered last, so it is matched first) until the trigger has
    // been checked: the personal workspace must not stand in while the server's answer is out.
    let release!: () => void;
    const held = new Promise<void>((resolve) => {
      release = resolve;
    });
    await page.route(
      isPreferenceRead,
      async (route) => {
        if (route.request().method() !== "GET") return route.fallback();
        await held;
        return route.fallback();
      },
    );
    await page.goto("/privacy");

    await expect(workspaceTrigger(page)).toHaveAccessibleName("Loading… — switch workspace");
    release();
    await expect(workspaceTrigger(page)).toHaveAccessibleName("Acme Workspace — switch workspace");
  });

  test("a preference that is not one of the caller's workspaces falls back to the personal one", async ({
    page,
  }) => {
    await signIn(page, { slug: "gone" });
    // Assert only after the preference `"gone"` has been read: before it, an unread preference
    // could show the personal workspace too, and a broken fallback would pass unnoticed.
    const preferenceRead = page.waitForResponse(
      (response) => response.request().method() === "GET" && isPreferenceRead(new URL(response.url())),
    );
    await page.goto("/terms");
    await preferenceRead;

    await expect(workspaceTrigger(page)).toHaveAccessibleName("My Workspace — switch workspace");
  });

  test("a pick records the preference and stays on the page", async ({ page }) => {
    const { posts } = await signIn(page);
    let dialogs = 0;
    page.on("dialog", (dialog) => {
      dialogs += 1;
      void dialog.dismiss();
    });

    await page.goto("/privacy");
    await expect(workspaceTrigger(page)).toHaveAccessibleName("My Workspace — switch workspace");
    // A document reload would drop this marker; a pick must not navigate at all.
    await page.evaluate(() => {
      (window as unknown as { __stayed?: boolean }).__stayed = true;
    });

    await workspaceTrigger(page).click();
    await page.getByRole("menuitem", { name: "Acme" }).click();

    await expect(workspaceTrigger(page)).toHaveAccessibleName("Acme Workspace — switch workspace");
    await expect.poll(() => posts).toEqual([{ workspace_prefs: { slug: "acme" } }]);
    expect(new URL(page.url()).pathname).toBe("/privacy");
    expect(await page.evaluate(() => (window as unknown as { __stayed?: boolean }).__stayed)).toBe(true);
    expect(dialogs).toBe(0);
    // The entry records the signed-in user it was written for: `{ slug, sub }`.
    const cached = await page.evaluate(() => window.localStorage.getItem("adh:home:workspace"));
    expect((JSON.parse(cached ?? "null") as { slug?: string } | null)?.slug).toBe("acme");
  });
});
