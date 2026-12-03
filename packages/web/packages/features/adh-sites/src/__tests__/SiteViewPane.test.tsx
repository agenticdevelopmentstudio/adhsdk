// @vitest-environment jsdom
// SiteViewPane: the state menu calls setState, Extend shows only on an active site, the inactive
// banner's Activate calls setState('active'), and a member sees no controls. Mocks the data hooks
// and LiveSite.
import { cleanup, fireEvent, render, screen, waitFor } from "@testing-library/react";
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
    }),
    useOwnerSites: () => ({ data: hooks.owned.current, isSuccess: true, isError: false, error: null }),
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

function renderPane(canManage: boolean) {
  const value: SitesScopeValue = {
    ecosystemId: "eco-1",
    canManage,
    owner: "mikefullerton",
    siteHandle: "mikefullerton",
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
  hooks.site.current = managed();
  hooks.siteError.current = null;
  hooks.owned.current = [];
  for (const m of Object.values(hooks.mutations)) {
    m.mutate.mockReset();
    m.reset.mockReset();
    m.error = null;
  }
});
afterEach(cleanup);

describe("SiteViewPane", () => {
  it("calls setState from the state menu", async () => {
    renderPane(true);
    fireEvent.click(screen.getByRole("button", { name: "State: Active" }));
    fireEvent.click(await screen.findByRole("menuitem", { name: /^Inactive/ }));
    await waitFor(() =>
      expect(hooks.mutations.setState.mutate).toHaveBeenCalledWith(
        { slug: "narratives-run", state: "inactive" },
        undefined,
      ),
    );
  });

  it("navigates to the list once Archive succeeds", async () => {
    renderPane(true);
    fireEvent.click(screen.getByRole("button", { name: "State: Active" }));
    const archive = await screen.findByRole("menuitem", { name: /^Archive/ });
    expect(archive.textContent).toContain("deleted after 7 days");
    fireEvent.click(archive);
    await waitFor(() => expect(hooks.mutations.setState.mutate).toHaveBeenCalled());
    const [vars, opts] = hooks.mutations.setState.mutate.mock.calls[0]!;
    expect(vars).toEqual({ slug: "narratives-run", state: "archived" });
    (opts as { onSuccess: () => void }).onSuccess();
    expect(navigate).toHaveBeenCalledWith({ kind: "list" });
  });

  it("shows Extend on an active site, with its two choices", async () => {
    renderPane(true);
    expect(screen.getByText("inactive in 21 h")).toBeTruthy();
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
    expect(screen.queryByRole("menuitem", { name: /Add 7 days/ })).toBeNull();
  });

  it("leaves Extend off an inactive site", () => {
    hooks.site.current = inactiveSite;
    renderPane(true);
    expect(screen.getByRole("button", { name: "State: Inactive" })).toBeTruthy();
    expect(screen.queryByRole("button", { name: "Extend" })).toBeNull();
  });

  it("shows the banner on an inactive site, and its Activate calls setState('active')", () => {
    hooks.site.current = inactiveSite;
    renderPane(true);
    expect(
      screen.getByText("This site is inactive. Data pushes are refused. It will be archived in 23 h."),
    ).toBeTruthy();
    fireEvent.click(screen.getByRole("button", { name: "Activate" }));
    expect(hooks.mutations.setState.mutate).toHaveBeenCalledWith({ slug: "narratives-run", state: "active" });
  });

  it("draws no banner on an active site", () => {
    renderPane(true);
    expect(screen.queryByText(/This site is inactive/)).toBeNull();
    expect(screen.queryByRole("button", { name: "Activate" })).toBeNull();
    expect(screen.getByTestId("live-site").textContent).toBe("manager");
  });

  it("shows a failed call's message under the header", () => {
    hooks.mutations.update.error = new Error("Visibility not allowed");
    renderPane(true);
    expect(screen.getByRole("alert").textContent).toBe("Visibility not allowed");
  });

  // adh-sites-031 (review fix f4): a failed background refetch used to unmount the live page.
  it("keeps the banner and the live site when a refetch fails with the site cached", () => {
    hooks.site.current = inactiveSite;
    hooks.siteError.current = Object.assign(new Error("Internal server error"), { status: 500 });
    renderPane(true);
    expect(screen.getByTestId("live-site").textContent).toBe("manager");
    expect(screen.getByText(/This site is inactive\./)).toBeTruthy();
    expect(screen.getByRole("button", { name: "Activate" })).toBeTruthy();
    expect(screen.getByRole("button", { name: "State: Inactive" })).toBeTruthy();
    const alerts = screen.getAllByRole("alert").map((a) => a.textContent);
    expect(alerts).toEqual(["Internal server error"]);
  });

  it("shows only the error when a read fails with nothing cached", () => {
    hooks.site.current = null;
    hooks.siteError.current = Object.assign(new Error("Internal server error"), { status: 500 });
    renderPane(true);
    expect(screen.getByRole("alert").textContent).toBe("Internal server error");
    expect(screen.queryByTestId("live-site")).toBeNull();
    expect(screen.queryByText(/This site is inactive/)).toBeNull();
  });

  it("shows the missing-site page when the read is a 404", () => {
    hooks.site.current = null;
    hooks.siteError.current = Object.assign(new Error("Not found"), { status: 404 });
    renderPane(true);
    expect(screen.getByText("This site doesn't exist")).toBeTruthy();
    expect(screen.queryByTestId("live-site")).toBeNull();
  });

  // Review fix f9: the header's lifespan line takes its colour from LIFESPAN_TONE_CLASS.
  it("draws the header's lifespan line in its tone's colour", () => {
    renderPane(true);
    expect(screen.getByText("inactive in 21 h").className).toContain("text-apt-text-muted");
  });

  it("shows a member the title and the visitor site, and no controls", () => {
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
    expect(screen.queryByRole("button", { name: /^State:/ })).toBeNull();
    expect(screen.queryByRole("button", { name: /^Visibility:/ })).toBeNull();
    expect(screen.queryByRole("button", { name: "Extend" })).toBeNull();
    expect(screen.queryByRole("button", { name: "Site settings" })).toBeNull();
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
