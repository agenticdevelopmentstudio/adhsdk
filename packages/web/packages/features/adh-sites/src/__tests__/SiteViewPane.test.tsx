// @vitest-environment jsdom
// SiteViewPane: the Page topic. A manager gets "Page (<name>)", SiteButtonBar (Deactivate or
// Activate, Extend only while active, Open Site; no Settings…, 3.1(b)), SiteSummaryLine, the inactive
// notice and the live page; a member gets the name, a bar with Open Site alone, and the visitor
// page. Mocks the data hooks and LiveSite.
import { cleanup, fireEvent, render, screen, waitFor, within } from "@testing-library/react";
import { afterEach, beforeEach, describe, expect, it, vi } from "vitest";
import type { AdhManagedSite, AdhOwnerSite } from "@adh-sdk/data/adh-sites";

const hooks = vi.hoisted(() => {
  const mutation = () => ({
    mutate: vi.fn(),
    reset: vi.fn(),
    isPending: false,
    error: null as Error | null,
    variables: undefined,
    submittedAt: 0,
  });
  return {
    mutations: {
      setState: mutation(),
      remove: mutation(),
      saveSettings: mutation(),
      update: mutation(),
      extend: mutation(),
      clearData: mutation(),
    },
    site: { current: null as AdhManagedSite | null },
    siteError: { current: null as Error | null },
    owned: { current: [] as AdhOwnerSite[] },
    /** False while a member's list is still loading. */
    ownedLoaded: { current: true },
    refetch: vi.fn(),
    /** Each target the panel's own feed read was given, in render order. */
    feedTargets: [] as unknown[],
  };
});

vi.mock("@adh-sdk/data/adh-sites", async (importOriginal) => {
  const actual = await importOriginal<typeof import("@adh-sdk/data/adh-sites")>();
  return {
    ...actual,
    useAdhSiteMutations: () => hooks.mutations,
    useSitesSettings: () => ({ data: { archivedDeleteAfterDays: 7 } }),
    useManagedSite: () => ({
      data: hooks.site.current ?? undefined,
      isError: hooks.siteError.current !== null,
      error: hooks.siteError.current,
      isPending: hooks.site.current === null && hooks.siteError.current === null,
      refetch: hooks.refetch,
    }),
    useOwnerSites: () => ({
      data: hooks.ownedLoaded.current ? hooks.owned.current : undefined,
      isSuccess: hooks.ownedLoaded.current,
      isError: false,
      error: null,
    }),
    // The waiting states read the site's parts from the shared feed; LiveSite is mocked here.
    useSiteFeed: (target: unknown) => {
      hooks.feedTargets.push(target);
      return { status: "loading", site: null, data: {}, logs: {}, files: {} };
    },
  };
});

vi.mock("@adh-sdk/site-renderer/live", () => ({
  LiveSite: ({ target }: { target: { kind: string; owner?: string } }) => (
    <div data-testid="live-site" data-owner={target.owner}>
      {target.kind}
    </div>
  ),
}));

import { SiteViewPane } from "../SiteViewPane";
import { SitesScopeContext, type SitesScopeValue } from "../sites-scope";

const NOW = Date.parse("2026-12-01T12:00:00Z");
const navigate = vi.fn();

function managed(over: Partial<AdhManagedSite> = {}): AdhManagedSite {
  return {
    id: "s1",
    ecosystemId: "eco-1",
    owner: { kind: "customer", id: "c1" },
    address: { ecosystem: "mikefullerton", site: "narratives-run", path: "/mikefullerton/sites/narratives-run" },
    slug: "narratives-run",
    title: "Narratives run",
    description: "",
    templateKey: "run-monitor",
    themeKey: null,
    colorMode: "system",
    visibility: "ecosystem",
    state: "active",
    revision: 1,
    lifespan: { inactiveAfterMinutes: 1440, restartOnPush: true, archiveAfterMinutes: 1440 },
    lastActivityAt: "2026-12-01T11:59:48Z",
    stateChangedAt: null,
    schedule: { inactivatesAt: "2026-12-02T09:00:00Z", archivesAt: null, deletesAt: null },
    createdBy: "u1",
    createdAt: null,
    updatedAt: null,
    ...over,
  };
}

const inactiveSite = managed({
  state: "inactive",
  schedule: { inactivatesAt: null, archivesAt: "2026-12-02T11:00:00Z", deletesAt: null },
});

function renderPane(canManage: boolean, siteHandle: string | null = "mikefullerton") {
  const value: SitesScopeValue = {
    ecosystemId: "eco-1",
    canManage,
    owner: "mikefullerton",
    siteHandle: siteHandle ?? undefined,
    workspaceSlug: "mikefullerton",
    navigate,
    now: NOW,
  };
  return render(
    <SitesScopeContext.Provider value={value}>
      <SiteViewPane slug="narratives-run" />
    </SitesScopeContext.Provider>,
  );
}

beforeEach(() => {
  navigate.mockReset();
  hooks.refetch.mockReset();
  hooks.site.current = managed();
  hooks.siteError.current = null;
  hooks.owned.current = [];
  hooks.ownedLoaded.current = true;
  for (const m of Object.values(hooks.mutations)) {
    m.mutate.mockReset();
    m.reset.mockReset();
    m.error = null;
    m.isPending = false;
    m.submittedAt = 0;
  }
});
afterEach(() => {
  cleanup();
  vi.restoreAllMocks();
});

/** A member's list row for the site. */
function ownerRow(over: Partial<AdhOwnerSite> = {}): AdhOwnerSite {
  return {
    id: "s1",
    owner: { kind: "customer", handle: "mikefullerton" },
    address: { ecosystem: "mikefullerton", site: "narratives-run", path: "/mikefullerton/sites/narratives-run" },
    slug: "narratives-run",
    title: "Narratives run",
    description: null,
    templateKey: "run-monitor",
    themeKey: null,
    colorMode: "system",
    visibility: "hub",
    state: "active",
    revision: 1,
    updatedAt: null,
    canManage: false,
    ...over,
  };
}

describe("SiteViewPane", () => {
  const bar = () => screen.getByRole("toolbar", { name: "Site actions" });

  it("titles the Page topic with the site's name, over the bar, the summary and the live page", () => {
    renderPane(true);
    expect(screen.getByRole("heading", { name: "Page (Narratives run)" })).toBeTruthy();
    expect(within(bar()).getAllByRole("button").map((b) => b.textContent?.trim())).toEqual([
      "Deactivate",
      "Extend",
      "Open Site",
    ]);
    expect(screen.getByRole("group", { name: "Summary" })).toBeTruthy();
    expect(screen.getByText("Goes inactive in 21 h")).toBeTruthy();
    expect(screen.getByTestId("live-site").textContent).toBe("manager");
    // The parts for the empty-part blocks read the same feed the page does.
    expect(hooks.feedTargets).toContainEqual({ kind: "manager", ecosystemId: "eco-1", slug: "narratives-run" });
  });

  it("Deactivate calls setState('inactive')", () => {
    renderPane(true);
    fireEvent.click(screen.getByRole("button", { name: "Deactivate" }));
    expect(hooks.mutations.setState.mutate).toHaveBeenCalledWith({ slug: "narratives-run", state: "inactive" });
  });

  it("holds the bar's writes while one is pending", () => {
    hooks.mutations.setState.isPending = true;
    renderPane(true);
    expect((screen.getByRole("button", { name: "Deactivate" }) as HTMLButtonElement).disabled).toBe(true);
  });

  it("shows Extend on an active site, with its two choices", async () => {
    renderPane(true);
    fireEvent.click(screen.getByRole("button", { name: "Extend" }));
    fireEvent.click(await screen.findByRole("menuitem", { name: "Restart the 24 hour timer" }));
    await waitFor(() => expect(hooks.mutations.extend.mutate).toHaveBeenCalledWith({ slug: "narratives-run" }));

    fireEvent.click(screen.getByRole("button", { name: "Extend" }));
    fireEvent.click(await screen.findByRole("menuitem", { name: "Never go inactive" }));
    await waitFor(() =>
      expect(hooks.mutations.update.mutate).toHaveBeenCalledWith({
        slug: "narratives-run",
        patch: { lifespan: { inactiveAfterMinutes: null } },
      }),
    );
  });

  it("offers only Restart the timer to a site that never goes inactive", async () => {
    hooks.site.current = managed({
      lifespan: { inactiveAfterMinutes: null, restartOnPush: true, archiveAfterMinutes: 1440 },
      schedule: { inactivatesAt: null, archivesAt: null, deletesAt: null },
    });
    renderPane(true);
    expect(screen.getByText("Never goes inactive")).toBeTruthy();
    fireEvent.click(screen.getByRole("button", { name: "Extend" }));
    expect(await screen.findByRole("menuitem", { name: "Restart the timer" })).toBeTruthy();
    expect(screen.queryByRole("menuitem", { name: "Never go inactive" })).toBeNull();
  });

  it("gives an inactive site Activate and no Extend, and Activate calls setState('active')", () => {
    hooks.site.current = inactiveSite;
    renderPane(true);
    expect(screen.queryByRole("button", { name: "Deactivate" })).toBeNull();
    expect(screen.queryByRole("button", { name: "Extend" })).toBeNull();
    fireEvent.click(screen.getByRole("button", { name: "Activate" }));
    expect(hooks.mutations.setState.mutate).toHaveBeenCalledWith({ slug: "narratives-run", state: "active" });
  });

  it("shows the inactive notice on an inactive site, with no button of its own", () => {
    hooks.site.current = inactiveSite;
    renderPane(true);
    expect(
      screen.getByText(
        'This site is inactive. Visitors see "not available" and data pushes are refused until it is activated.',
      ),
    ).toBeTruthy();
    // The one Activate is the bar's.
    expect(screen.getAllByRole("button", { name: "Activate" })).toHaveLength(1);
    expect(within(bar()).getByRole("button", { name: "Activate" })).toBeTruthy();
    expect(screen.getByText("Archived in 23 h")).toBeTruthy();
  });

  it("draws no notice on an active site", () => {
    renderPane(true);
    expect(screen.queryByText(/This site is inactive/)).toBeNull();
    expect(screen.queryByRole("button", { name: "Activate" })).toBeNull();
  });

  it("1.4.1 1.4.13 Open Site opens the site's address in a new tab", () => {
    const open = vi.spyOn(window, "open").mockReturnValue(null);
    renderPane(true);
    fireEvent.click(within(bar()).getByRole("button", { name: "Open Site" }));
    expect(open).toHaveBeenCalledWith(
      `${window.location.origin}/mikefullerton/sites/narratives-run`,
      "_blank",
      "noopener",
    );
    open.mockRestore();
  });

  it("1.4.2 the manager's bar no longer says Open in new tab", () => {
    renderPane(true);
    expect(screen.queryByText("Open in new tab")).toBeNull();
    expect(screen.queryByRole("button", { name: "Open in new tab" })).toBeNull();
  });

  it("1.4.11 1.4.14 the manager's Open Site is disabled while the address is not known, and opens nothing", () => {
    hooks.site.current = managed({ address: null });
    const open = vi.spyOn(window, "open").mockReturnValue(null);
    renderPane(true, null);
    const button = within(bar()).getByRole("button", { name: "Open Site" });
    expect(button).toBeDisabled();
    fireEvent.click(button);
    expect(open).not.toHaveBeenCalled();
  });

  it("1.4.12 the manager's Open Site is enabled once the address is known", () => {
    renderPane(true);
    expect(within(bar()).getByRole("button", { name: "Open Site" })).toBeEnabled();
  });

  it("1.3.3 the Page summary line's address is a link: full href, target=_blank, and a copy button", () => {
    renderPane(true);
    const line = screen.getByRole("group", { name: "Summary" });
    const url = `${window.location.origin}/mikefullerton/sites/narratives-run`;
    const link = within(line).getByRole("link", { name: url });
    expect(link).toHaveAttribute("href", url);
    expect(link).toHaveAttribute("target", "_blank");
    expect(within(line).getByRole("button", { name: "Copy address" })).toBeTruthy();
  });

  it("1.4.8 1.4.13 a member's Open Site opens the site's address in a new tab", () => {
    hooks.owned.current = [ownerRow()];
    const open = vi.spyOn(window, "open").mockReturnValue(null);
    renderPane(false);
    fireEvent.click(within(bar()).getByRole("button", { name: "Open Site" }));
    expect(open).toHaveBeenCalledWith(
      `${window.location.origin}/mikefullerton/sites/narratives-run`,
      "_blank",
      "noopener",
    );
  });

  it("1.4.8 a member's Open Site opens the address the site answers, under its own ecosystem", () => {
    hooks.owned.current = [
      ownerRow({ address: { ecosystem: "narratives", site: "narratives-run", path: "/narratives/sites/narratives-run" } }),
    ];
    const open = vi.spyOn(window, "open").mockReturnValue(null);
    renderPane(false);
    fireEvent.click(screen.getByRole("button", { name: "Open Site" }));
    expect(open).toHaveBeenCalledWith(`${window.location.origin}/narratives/sites/narratives-run`, "_blank", "noopener");
  });

  it("1.4.11 a member's Open Site is disabled while the list has not named the site", () => {
    hooks.ownedLoaded.current = false;
    renderPane(false);
    expect(within(bar()).getByRole("button", { name: "Open Site" })).toBeDisabled();
  });

  it("gives a member who opens a missing site no Open Site", () => {
    hooks.owned.current = [];
    renderPane(false);
    expect(screen.getByText("This site doesn't exist")).toBeTruthy();
    expect(screen.queryByRole("button", { name: "Open Site" })).toBeNull();
  });

  it("3.1(b) has no Settings… button in the Page topic's header", () => {
    renderPane(true);
    expect(screen.queryByRole("button", { name: "Settings…" })).toBeNull();
    expect(within(bar()).queryByText(/Settings/)).toBeNull();
  });

  it("3.5 the Page topic names neither the command line nor MCP", () => {
    const { container } = renderPane(true);
    const text = container.textContent ?? "";
    expect(text).not.toContain("adh ");
    expect(text).not.toContain("CLI");
    expect(text).not.toContain("MCP");
  });

  it("shows a failed call's message under the bar", () => {
    hooks.mutations.update.error = new Error("Visibility not allowed");
    renderPane(true);
    expect(screen.getByRole("alert").textContent).toBe("Visibility not allowed");
  });

  it("shows the newest of several failed calls", () => {
    hooks.mutations.update.error = new Error("Older");
    hooks.mutations.update.submittedAt = 1;
    hooks.mutations.setState.error = new Error("Newer");
    hooks.mutations.setState.submittedAt = 2;
    renderPane(true);
    expect(screen.getByRole("alert").textContent).toBe("Newer");
  });

  // adh-sites-031: a failed background refetch keeps the cached site on screen.
  it("keeps the notice, the bar and the live site when a refetch fails with the site cached", () => {
    hooks.site.current = inactiveSite;
    hooks.siteError.current = Object.assign(new Error("Internal server error"), { status: 500 });
    renderPane(true);
    expect(screen.getByTestId("live-site").textContent).toBe("manager");
    expect(screen.getByText(/This site is inactive\./)).toBeTruthy();
    expect(screen.getByRole("button", { name: "Activate" })).toBeTruthy();
    const alerts = screen.getAllByRole("alert").map((a) => a.textContent);
    expect(alerts).toEqual(["Internal server error"]);
  });

  it("shows only the read error, with Try again, when a read fails with nothing cached", () => {
    hooks.feedTargets.length = 0;
    hooks.site.current = null;
    hooks.siteError.current = Object.assign(new Error("Internal server error"), { status: 500 });
    renderPane(true);
    expect(screen.getByText("Couldn't load this site")).toBeTruthy();
    expect(screen.getByText("Internal server error")).toBeTruthy();
    expect(screen.queryByTestId("live-site")).toBeNull();
    expect(screen.queryByRole("toolbar", { name: "Site actions" })).toBeNull();
    // No page is drawn, so no feed is opened for it.
    expect(hooks.feedTargets.length).toBeGreaterThan(0);
    expect(hooks.feedTargets.every((target) => target === null)).toBe(true);
    fireEvent.click(screen.getByRole("button", { name: "Try again" }));
    expect(hooks.refetch).toHaveBeenCalled();
  });

  // adh-sites-123
  it("shows the missing-site page when the read is a 404, with the way back", () => {
    hooks.feedTargets.length = 0;
    hooks.site.current = null;
    hooks.siteError.current = Object.assign(new Error("Not found"), { status: 404 });
    renderPane(true);
    expect(screen.getByText("This site doesn't exist")).toBeTruthy();
    expect(screen.getByText("It may have been deleted or renamed.")).toBeTruthy();
    expect(screen.queryByTestId("live-site")).toBeNull();
    // A missing site opens no feed: no stream, no reads, no retries behind the page.
    expect(hooks.feedTargets.length).toBeGreaterThan(0);
    expect(hooks.feedTargets.every((target) => target === null)).toBe(true);
    fireEvent.click(screen.getByRole("button", { name: "Back to Sites" }));
    expect(navigate).toHaveBeenCalledWith({ kind: "list" });
  });

  it("shows a member the title and the visitor site, with Open Site its one control", () => {
    hooks.owned.current = [
      {
        id: "s1",
        owner: { kind: "customer", handle: "mikefullerton" },
        address: { ecosystem: "mikefullerton", site: "narratives-run", path: "/mikefullerton/sites/narratives-run" },
        slug: "narratives-run",
        title: "Narratives run",
        description: null,
        templateKey: "run-monitor",
        themeKey: null,
        colorMode: "system",
        visibility: "hub",
        state: "active",
        revision: 1,
        updatedAt: null,
        canManage: false,
      },
    ];
    renderPane(false);
    expect(screen.getByRole("heading", { name: "Narratives run" })).toBeTruthy();
    expect(screen.getByTestId("live-site").textContent).toBe("visitor");
    for (const name of ["Deactivate", "Activate", "Extend", "Settings…"]) {
      expect(screen.queryByRole("button", { name })).toBeNull();
    }
    expect(within(bar()).getAllByRole("button").map((b) => b.textContent?.trim())).toEqual(["Open Site"]);
    expect(screen.queryByRole("group", { name: "Summary" })).toBeNull();
  });

  // A member's list is the workspace's, across its ecosystems, and can hold one slug twice.
  it("shows a member the workspace's own site when another ecosystem's has the same slug", () => {
    const row = (id: string, title: string, ecosystem: string): AdhOwnerSite => ({
      id,
      owner: { kind: "customer", handle: "mikefullerton" },
      address: { ecosystem, site: "narratives-run", path: `/${ecosystem}/sites/narratives-run` },
      slug: "narratives-run",
      title,
      description: null,
      templateKey: "run-monitor",
      themeKey: null,
      colorMode: "system",
      visibility: "hub",
      state: "active",
      revision: 1,
      updatedAt: null,
      canManage: false,
    });
    hooks.owned.current = [row("elsewhere", "The other run", "narratives"), row("here", "Narratives run", "mikefullerton")];
    renderPane(false);
    expect(screen.getByRole("heading", { name: "Narratives run" })).toBeTruthy();
    expect(screen.getByTestId("live-site").getAttribute("data-owner")).toBe("mikefullerton");
  });

  it("reads a member's site by the handle its address names", () => {
    hooks.owned.current = [
      {
        id: "s1",
        owner: { kind: "customer", handle: "mikefullerton" },
        address: { ecosystem: "narratives", site: "narratives-run", path: "/narratives/sites/narratives-run" },
        slug: "narratives-run",
        title: "Narratives run",
        description: null,
        templateKey: "run-monitor",
        themeKey: null,
        colorMode: "system",
        visibility: "hub",
        state: "active",
        revision: 1,
        updatedAt: null,
        canManage: false,
      },
    ];
    renderPane(false);
    expect(screen.getByTestId("live-site").getAttribute("data-owner")).toBe("narratives");
  });
});
