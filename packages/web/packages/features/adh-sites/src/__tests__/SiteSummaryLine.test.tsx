// @vitest-environment jsdom
// SiteSummaryLine: the facts it reads out, and the address it shows, a live link to the full URL,
// being the one "Copy address" copies (adh-sites-016, adh-sites-115, adh-sites-128,
// adh-sites-ux-fixes 1.3.3).
import { cleanup, fireEvent, render, screen, waitFor, within } from "@testing-library/react";
import { afterEach, beforeEach, describe, expect, it, vi } from "vitest";
import type { AdhManagedSite } from "@adh-sdk/data/adh-sites";

const page = vi.hoisted(() => ({ origin: "https://staging.example" }));
vi.mock("../site-address", async (importOriginal) => {
  const actual = await importOriginal<typeof import("../site-address")>();
  return { ...actual, usePageOrigin: () => page.origin };
});

import { SiteSummaryLine } from "../SiteSummaryLine";
import { SitesScopeContext, type SitesScopeValue } from "../sites-scope";

const NOW = Date.parse("2026-12-01T12:00:00Z");

function managed(over: Partial<AdhManagedSite> = {}): AdhManagedSite {
  return {
    id: "s1",
    ecosystemId: "eco-1",
    owner: { kind: "customer", id: "c1" },
    address: null,
    slug: "run",
    title: "Run",
    description: "",
    templateKey: "run-monitor",
    themeKey: null,
    colorMode: "system",
    visibility: "ecosystem",
    state: "active",
    revision: 1,
    lifespan: { inactiveAfterMinutes: 4320, restartOnPush: true, archiveAfterMinutes: 1440 },
    lastActivityAt: "2026-12-01T11:58:00Z",
    stateChangedAt: null,
    schedule: { inactivatesAt: "2026-12-04T12:00:00Z", archivesAt: null, deletesAt: null },
    createdBy: "u1",
    createdAt: null,
    updatedAt: null,
    ...over,
  };
}

/** `null`: the ecosystem's handle is not read yet. */
function renderLine(site: AdhManagedSite, handle: string | null = "acme") {
  const value: SitesScopeValue = {
    ecosystemId: "eco-1",
    canManage: true,
    owner: "acme",
    siteHandle: handle ?? undefined,
    workspaceSlug: "acme",
    navigate: vi.fn(),
    now: NOW,
  };
  return render(
    <SitesScopeContext.Provider value={value}>
      <SiteSummaryLine site={site} />
    </SitesScopeContext.Provider>,
  );
}

const writeText = vi.fn(() => Promise.resolve());

beforeEach(() => {
  page.origin = "https://staging.example";
  writeText.mockClear();
  Object.defineProperty(navigator, "clipboard", { value: { writeText }, configurable: true });
});
afterEach(cleanup);

describe("SiteSummaryLine", () => {
  // adh-sites-016
  it("reads out state, visibility, lifespan, template and last data, with no control but Copy", () => {
    renderLine(managed());
    const line = screen.getByRole("group", { name: "Summary" });
    for (const fact of ["Active", "Ecosystem", "Goes inactive in 3 days", "Run monitor", "Last data 2 min ago"]) {
      expect(within(line).getByText(fact)).toBeTruthy();
    }
    expect(within(line).getAllByRole("button").map((b) => b.getAttribute("aria-label"))).toEqual(["Copy address"]);
  });

  it("says No data yet for a site never pushed to", () => {
    renderLine(managed({ lastActivityAt: null }));
    expect(screen.getByText("No data yet")).toBeTruthy();
  });

  // adh-sites-115, review f2: the no-timer wording follows the badge beside it.
  it("names the step the state would take next when no timer runs", () => {
    renderLine(managed({ state: "inactive", schedule: { inactivatesAt: null, archivesAt: null, deletesAt: null } }));
    expect(screen.getByText("Never archived")).toBeTruthy();
    expect(screen.queryByText("Never goes inactive")).toBeNull();
  });

  // adh-sites-128, review f4: the address shown is the one copied, on the page's own host.
  it("shows the page origin's address and copies that same address", async () => {
    renderLine(managed());
    expect(screen.getByText("https://staging.example/acme/sites/run")).toBeTruthy();
    expect(screen.queryByText(/agenticdeveloperhub\.com/)).toBeNull();
    fireEvent.click(screen.getByRole("button", { name: "Copy address" }));
    await waitFor(() => expect(writeText).toHaveBeenCalledWith("https://staging.example/acme/sites/run"));
  });

  it("prefers the address the backend answered", () => {
    renderLine(managed({ address: { ecosystem: "acme-docs", site: "run", path: "/acme-docs/sites/run" } }));
    expect(screen.getByText("https://staging.example/acme-docs/sites/run")).toBeTruthy();
  });

  it("1.3.3 1.3.8 shows the address as a live link: full href, target=_blank, and a copy button", () => {
    renderLine(managed());
    const line = screen.getByRole("group", { name: "Summary" });
    const link = within(line).getByRole("link", { name: "https://staging.example/acme/sites/run" });
    expect(link).toHaveAttribute("href", "https://staging.example/acme/sites/run");
    expect(link).toHaveAttribute("target", "_blank");
    expect(link.getAttribute("href")).toMatch(/^https:\/\//);
    expect(within(line).getByRole("button", { name: "Copy address" })).toBeTruthy();
  });

  it("offers no Copy address while no address can be built", () => {
    renderLine(managed(), null);
    expect(screen.getByText("…/sites/run")).toBeTruthy();
    expect(screen.queryByRole("button", { name: "Copy address" })).toBeNull();
    // 1.3.10: no half-built link either.
    expect(screen.queryByRole("link")).toBeNull();
  });
});
