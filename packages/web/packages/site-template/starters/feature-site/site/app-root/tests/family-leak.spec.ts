import { test, expect, type Page } from "@playwright/test";

// `/` reached by a client navigation from a family page must render exactly as `/` loaded
// directly. The App Router keeps a layout's stylesheet in the document after the reader leaves
// its routes, so the `(__SITE_ID__)` group's sheet (Tailwind and the family sheet) is still there when
// `/` renders; __SITE_ID__.css confines itself to documents that carry the `.adh-__SITE_ID__` wrapper, and
// this test is what holds it to that. It compares the full computed style
// of every element and of every drawn ::before/::after, custom properties included, with the
// frame's drawer closed and then open, and the attributes of <html> and <body>: the group's
// `<AdhThemeStyle/>` runs an appearance pre-paint that writes to <html>, and an attribute left
// there would outlive the family page the way a stylesheet does.
//
// One thing a stylesheet cannot confine is an `@property` registration: it is global by
// definition, so after the family sheet has loaded, every element reports Tailwind's registered
// `--tw-*` names at their initial values. A registration declares a name and a default and draws
// nothing, so a custom property that is absent on the direct load and, via the client, holds
// exactly the initial value a live `@property` rule gives it is not counted. Any other value of a
// registered name still is, and so is every unregistered name.
//
// The chat dock is left out of the comparison. It lives in the template's root layout, so it
// survives the navigation, and its elements and states (a greeting being typed, the avatar's
// idle motion, an input that is enabled once the greeting ends) follow its conversation clock,
// not the page's sheets; the two paths catch it at different moments. The test still requires
// it on `/` both ways.

type Snapshot = Record<string, Record<string, string>>;

function snapshot(): Snapshot {
  const sig = (e: Element): string =>
    e.tagName.toLowerCase() + (e.classList.length ? "." + [...e.classList].sort().join(".") : "");
  // Keyed by tag and classes, indexed among same-signature siblings only, so an extra node the
  // router leaves behind (a script, an announcer) does not shift every key after it.
  const path = (el: Element): string => {
    const parts: string[] = [];
    for (let e: Element | null = el; e; e = e.parentElement) {
      const same = e.parentElement ? [...e.parentElement.children].filter((x) => sig(x) === sig(e!)) : [e];
      parts.unshift(`${sig(e)}[${same.indexOf(e)}]`);
    }
    return parts.join(">");
  };
  const read = (cs: CSSStyleDeclaration): Record<string, string> => {
    const out: Record<string, string> = {};
    for (let i = 0; i < cs.length; i++) out[cs.item(i)] = cs.getPropertyValue(cs.item(i));
    return out;
  };
  const res: Snapshot = {};
  for (const el of document.querySelectorAll("*")) {
    if (el.closest("head,script,style,link,meta,noscript,template,next-route-announcer,.bb-dock")) continue;
    const key = path(el);
    res[key] = read(getComputedStyle(el));
    for (const pe of ["::before", "::after"]) {
      const cs = getComputedStyle(el, pe);
      if (cs.content && cs.content !== "none" && cs.content !== "normal") res[key + pe] = read(cs);
    }
  }
  return res;
}

/**
 * Each `@property` rule live in the document: its name and its initial value in computed form
 * (a registered `<length>` whose initial value is written `0` computes to `0px`), read off a
 * probe element that sets the name to `initial`.
 */
function registrations(): Record<string, string> {
  const names: string[] = [];
  for (const sheet of document.styleSheets) {
    let rules: CSSRuleList;
    try {
      rules = sheet.cssRules;
    } catch {
      continue;
    }
    for (const rule of rules) {
      if (rule instanceof CSSPropertyRule && rule.initialValue !== null) names.push(rule.name);
    }
  }
  const probe = document.createElement("div");
  for (const name of names) probe.style.setProperty(name, "initial");
  document.body.append(probe);
  const cs = getComputedStyle(probe);
  const out: Record<string, string> = {};
  for (const name of names) out[name] = cs.getPropertyValue(name);
  probe.remove();
  return out;
}

/** The attributes of <html> and <body>, keyed `html@name` / `body@name`. */
function rootAttributes(): Record<string, string> {
  const out: Record<string, string> = {};
  for (const el of [document.documentElement, document.body]) {
    for (const attr of el.attributes) out[`${el.tagName.toLowerCase()}@${attr.name}`] = attr.value;
  }
  return out;
}

const squash = (v: string): string => v.replace(/\s+/g, " ").trim();

function differences(direct: Snapshot, viaClient: Snapshot, registered: Record<string, string>): string[] {
  const out: string[] = [];
  for (const key of new Set([...Object.keys(direct), ...Object.keys(viaClient)])) {
    const a = direct[key];
    const b = viaClient[key];
    if (!a || !b) {
      out.push(`${key}: only ${a ? "directly" : "via the client"}`);
      continue;
    }
    for (const prop of new Set([...Object.keys(a), ...Object.keys(b)])) {
      if (a[prop] === b[prop]) continue;
      const initial = registered[prop];
      if (a[prop] === undefined && initial !== undefined && b[prop] !== undefined && squash(b[prop]) === squash(initial)) continue;
      out.push(`${key} ${prop}: ${a[prop]} -> ${b[prop]}`);
    }
  }
  return out;
}

/**
 * Waits until two snapshots in a row agree: fonts are in, and nothing is still moving. A fixed
 * sleep was too short whenever `next dev` was compiling for other workers, and a snapshot taken
 * mid-transition differs from one taken after it for reasons that have nothing to do with a leak.
 */
async function steady(page: Page): Promise<void> {
  await page.evaluate(() => document.fonts.ready.then(() => undefined));
  let last = "";
  await expect
    .poll(
      async () => {
        const now = JSON.stringify([await page.evaluate(snapshot), await page.evaluate(rootAttributes)]);
        const same = now === last;
        last = now;
        return same;
      },
      { intervals: [100, 200, 400], timeout: 30_000 },
    )
    .toBe(true);
}

async function settle(page: Page): Promise<void> {
  await page.waitForLoadState("networkidle");
  await steady(page);
}

async function openDrawer(page: Page): Promise<void> {
  // The frame's burger: the one button that says whether the drawer is open.
  const burger = page.locator("button[aria-expanded]").first();
  await burger.click();
  await expect(burger).toHaveAttribute("aria-expanded", "true");
  await steady(page);
}

/** Two animation frames: long enough for a media-query `change` listener to have run. */
async function nextFrames(page: Page): Promise<void> {
  await page.evaluate(() => new Promise<void>((r) => requestAnimationFrame(() => requestAnimationFrame(() => r()))));
}

/** Client navigation to `/`, the way the shell's own links make it: the document stays the old one. */
async function clientNavigateHome(page: Page): Promise<void> {
  await page.evaluate(() => (window as unknown as { next: { router: { push(u: string): void } } }).next.router.push("/"));
  await page.waitForURL((url) => url.pathname === "/");
  await expect(page.locator(".adh-__SITE_ID__")).toHaveCount(0);
  await expect(page.locator("main.lp-flow")).toHaveCount(1);
}

test.use({ contextOptions: { reducedMotion: "reduce" } });
// Each case walks several full-page computed-style snapshots; running this file's cases one at a
// time keeps them off each other's dev-server compiles.
test.describe.configure({ mode: "serial", timeout: 120_000 });

test("the family routes' styles do not follow the reader back to /", async ({ page }) => {
  await page.goto("/");
  await settle(page);
  await expect(page.locator(".bb-dock")).toHaveCount(1);
  const directAttributes = await page.evaluate(rootAttributes);
  const direct = await page.evaluate(snapshot);
  await openDrawer(page);
  const directOpen = await page.evaluate(snapshot);

  await page.goto("/privacy");
  await expect(page.locator(".adh-__SITE_ID__")).toHaveCount(1);
  await settle(page);
  // The client navigation the shell's own links make: the document stays /privacy's.
  await clientNavigateHome(page);
  await settle(page);
  await expect(page.locator(".bb-dock")).toHaveCount(1);
  expect(await page.evaluate(() => new URL(performance.getEntriesByType("navigation")[0]?.name ?? "").pathname)).toBe("/privacy");

  expect(await page.evaluate(rootAttributes)).toEqual(directAttributes);
  const viaClient = await page.evaluate(snapshot);
  await openDrawer(page);
  const viaClientOpen = await page.evaluate(snapshot);

  const registered = await page.evaluate(registrations);
  const closed = differences(direct, viaClient, registered);
  const open = differences(directOpen, viaClientOpen, registered);
  expect(closed.length, `drawer closed:\n${closed.slice(0, 40).join("\n")}`).toBe(0);
  expect(open.length, `drawer open:\n${open.slice(0, 40).join("\n")}`).toBe(0);
});

// The appearance store outlives the family routes: it listens for the OS colour scheme for the
// app's lifetime. At Playwright's default light scheme a leaked `dark` class could never show,
// so this case starts dark on a family page, where the store does paint `dark` onto <html>, comes
// back to `/` by the client, and holds <html> and <body> to what a direct load of `/` gives under
// the same scheme. Then the OS flips while the reader is on `/`, and <html> must follow what a
// direct load under the new scheme gives, not what the store would paint.
test("an OS colour-scheme flip does not carry the family's appearance onto /", async ({ page }) => {
  const direct: Partial<Record<"dark" | "light", Record<string, string>>> = {};
  for (const colorScheme of ["dark", "light"] as const) {
    await page.emulateMedia({ colorScheme });
    await page.goto("/");
    await settle(page);
    direct[colorScheme] = await page.evaluate(rootAttributes);
  }

  await page.emulateMedia({ colorScheme: "dark" });
  await page.goto("/privacy");
  await expect(page.locator(".adh-__SITE_ID__")).toHaveCount(1);
  // The precondition: on a family page the store wears the OS's dark scheme.
  await expect(page.locator("html")).toHaveClass(/(^|\s)dark(\s|$)/);
  await settle(page);

  await clientNavigateHome(page);
  await settle(page);
  await expect(page.locator("html")).not.toHaveClass(/(^|\s)dark(\s|$)/);
  expect(await page.evaluate(rootAttributes), "back on / by the client, OS dark").toEqual(direct.dark);

  for (const colorScheme of ["light", "dark"] as const) {
    await page.emulateMedia({ colorScheme });
    await expect.poll(() => page.evaluate(() => matchMedia("(prefers-color-scheme: dark)").matches)).toBe(colorScheme === "dark");
    await nextFrames(page);
    await steady(page);
    // Polled, not read once: `steady` proves the page stopped changing, not that the store's
    // OS-change listener has already run, so a single read could race it.
    await expect
      .poll(() => page.evaluate(rootAttributes), {
        message: `after the OS turned ${colorScheme} on /`,
        intervals: [100, 200, 400],
        timeout: 30_000,
      })
      .toEqual(direct[colorScheme]);
  }
});
