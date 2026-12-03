// @vitest-environment jsdom
// SitesListPane: each row's actions follow its state and the caller's rights, the counts, the empty
// state, the Archived section (absent for a member, folded for a manager), and Delete asking first.
// Mocks the data hooks module.
import { cleanup, fireEvent, render, screen, waitFor, within } from "@testing-library/react";
import type { ReactElement } from "react";
import { afterEach, beforeEach, describe, expect, it, vi } from "vitest";
import type { AdhManagedSite, AdhOwnerSite } from "@adh-sdk/data/adh-sites";

const hooks = vi.hoisted(() => {
  const mutation = () => ({
    mutate: vi.fn(),
    reset: vi.fn(),
    isPending: false,
    error: null as Error | null,
    variables: undefined,
  });
  return {
    setState: mutation(),
    remove: mutation(),
    saveSettings: mutation(),
    update: mutation(),
    extend: mutation(),
    clearData: mutation(),
  };
});

vi.mock("@adh-sdk/data/adh-sites", async (importOriginal) => {
  const actual = await importOriginal<typeof import("@adh-sdk/data/adh-sites")>();
  return {
    ...actual,
    useAdhSiteMutations: () => hooks,
    useSitesSettings: () => ({ data: { archivedDeleteAfterDays: 7 } }),
  };
});

import { SitesListPane } from "../SitesListPane";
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

function ownerSite(over: Partial<AdhOwnerSite> = {}): AdhOwnerSite {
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

const archivedSite = managed({
  id: "s9",
  slug: "hybrid-facts-backfill",
  title: "Hybrid facts backfill",
  state: "archived",
  stateChangedAt: "2026-11-29T12:00:00Z",
  schedule: { inactivatesAt: null, archivesAt: null, deletesAt: "2026-12-06T12:00:00Z" },
});

function renderPane(ui: ReactElement, canManage: boolean) {
  const value: SitesScopeValue = {
    ecosystemId: "eco-1",
    canManage,
    owner: "mikefullerton",
    siteHandle: "mikefullerton",
    workspaceSlug: "mikefullerton",
    navigate,
    now: NOW,
  };
  return render(<SitesScopeContext.Provider value={value}>{ui}</SitesScopeContext.Provider>);
}

beforeEach(() => {
  navigate.mockReset();
  for (const m of Object.values(hooks)) {
    m.mutate.mockReset();
    m.reset.mockReset();
    m.error = null;
  }
});
afterEach(cleanup);

describe("SitesListPane", () => {
  it("gives an active row Deactivate and an inactive row Activate", () => {
    const sites = [
      managed(),
      // An inactive site as the server sends it: idle since 09:00 yesterday, its 24 h inactivity
      // timer ran at 09:00 today (stateChangedAt), so the next step is archiving 24 h after that.
      managed({
        id: "s2",
        slug: "personas-import",
        title: "Personas import",
        state: "inactive",
        lastActivityAt: "2026-11-30T09:00:00Z",
        stateChangedAt: "2026-12-01T09:00:00Z",
        schedule: { inactivatesAt: null, archivesAt: "2026-12-02T09:00:00Z", deletesAt: null },
      }),
    ];
    renderPane(<SitesListPane sites={sites} archived={[]} archivedOpen={false} canManage />, true);

    expect(screen.getByRole("button", { name: "Deactivate Narratives run" })).toBeTruthy();
    expect(screen.queryByRole("button", { name: "Activate Narratives run" })).toBeNull();
    expect(screen.getByRole("button", { name: "Activate Personas import" })).toBeTruthy();
    expect(screen.queryByRole("button", { name: "Deactivate Personas import" })).toBeNull();

    fireEvent.click(screen.getByRole("button", { name: "Activate Personas import" }));
    expect(hooks.setState.mutate).toHaveBeenCalledWith({ slug: "personas-import", state: "active" });
    fireEvent.click(screen.getByRole("button", { name: "Archive Narratives run" }));
    expect(hooks.setState.mutate).toHaveBeenCalledWith({ slug: "narratives-run", state: "archived" });
    fireEvent.click(screen.getByRole("button", { name: "Settings Narratives run" }));
    expect(navigate).toHaveBeenCalledWith({ kind: "settings", slug: "narratives-run" });
    fireEvent.click(screen.getByRole("button", { name: "Open Narratives run" }));
    expect(navigate).toHaveBeenCalledWith({ kind: "site", slug: "narratives-run" });

    expect(screen.getByText("inactive in 21 h")).toBeTruthy();
    expect(screen.getByText("12 s ago")).toBeTruthy();
    // The inactive row reads its own schedule and activity, not the active row's.
    expect(screen.getByText("archived in 21 h")).toBeTruthy();
    expect(screen.getByText("1 day ago")).toBeTruthy();
  });

  it("gives a member's rows only Open, and no Lifespan column", () => {
    renderPane(<SitesListPane sites={[ownerSite()]} archived={[]} archivedOpen={false} canManage={false} />, false);
    const row = screen.getAllByRole("row")[1]!;
    const actions = within(row).getAllByRole("button").map((b) => b.getAttribute("aria-label"));
    expect(actions).toEqual(["Open Narratives run"]);
    expect(screen.queryByText("Lifespan")).toBeNull();
  });

  it("counts the sites by state", () => {
    const sites = [
      managed(),
      managed({ id: "s2", slug: "b", state: "active" }),
      managed({ id: "s3", slug: "c", state: "inactive" }),
    ];
    renderPane(<SitesListPane sites={sites} archived={[]} archivedOpen={false} canManage />, true);
    expect(screen.getByText(/3 sites · 2 active · 1 inactive/)).toBeTruthy();
  });

  it("shows the empty state with the site address and a manager's starters, which open the wizard", () => {
    renderPane(<SitesListPane sites={[]} archived={[]} archivedOpen={false} canManage />, true);
    expect(screen.getByText("No sites yet")).toBeTruthy();
    expect(screen.getByText("agenticdeveloperhub.com/mikefullerton/sites/<name>")).toBeTruthy();
    for (const name of ["Progress", "Checklist", "Run monitor", "Status page"]) {
      expect((screen.getByRole("button", { name }) as HTMLButtonElement).disabled).toBe(false);
    }
    const newSite = screen.getByRole("button", { name: /New site/ }) as HTMLButtonElement;
    expect(newSite.disabled).toBe(false);
    fireEvent.click(newSite);
    expect(navigate).toHaveBeenCalledWith({ kind: "new" });
    fireEvent.click(screen.getByRole("button", { name: "Progress" }));
    expect(navigate).toHaveBeenCalledWith({ kind: "new", templateKey: "progress" });
  });

  it("keeps a member's starters disabled in the empty state", () => {
    renderPane(<SitesListPane sites={[]} archived={[]} archivedOpen={false} canManage={false} />, false);
    for (const name of ["Progress", "Checklist", "Run monitor", "Status page"]) {
      expect((screen.getByRole("button", { name }) as HTMLButtonElement).disabled).toBe(true);
    }
    expect((screen.getByRole("button", { name: /New site/ }) as HTMLButtonElement).disabled).toBe(true);
  });

  it("shows a failed mutation's error above the table", () => {
    hooks.setState.error = new Error("Site is busy");
    renderPane(<SitesListPane sites={[managed()]} archived={[]} archivedOpen={false} canManage />, true);
    expect(screen.getByRole("alert").textContent).toBe("Site is busy");
  });

  // adh-sites-032 (review fix f1): the error line used to sit only in the non-empty branch.
  it("shows a failed Archived Activate under the empty state when there are no live sites", () => {
    hooks.setState.error = new Error("Site limit reached");
    renderPane(<SitesListPane sites={[]} archived={[archivedSite]} archivedOpen canManage />, true);

    const alert = screen.getByRole("alert");
    expect(alert.textContent).toBe("Site limit reached");
    // Under the "No sites yet" empty state, above the Archived card.
    const empty = screen.getByText("No sites yet");
    const card = screen.getByRole("button", { name: "Archived (1)" });
    expect(empty.compareDocumentPosition(alert) & Node.DOCUMENT_POSITION_FOLLOWING).toBeTruthy();
    expect(alert.compareDocumentPosition(card) & Node.DOCUMENT_POSITION_FOLLOWING).toBeTruthy();
  });

  it("sends the Archived card's Activate through the pane's setState", () => {
    renderPane(<SitesListPane sites={[]} archived={[archivedSite]} archivedOpen canManage />, true);
    fireEvent.click(screen.getByRole("button", { name: "Activate Hybrid facts backfill" }));
    expect(hooks.setState.mutate).toHaveBeenCalledWith({ slug: "hybrid-facts-backfill", state: "active" });
  });

  it("shows no error line under the empty state when nothing failed", () => {
    renderPane(<SitesListPane sites={[]} archived={[archivedSite]} archivedOpen canManage />, true);
    expect(screen.queryByRole("alert")).toBeNull();
  });

  // Review fix f9: the tone colours come from site-time's LIFESPAN_TONE_CLASS.
  it("draws each lifespan line in its tone's colour", () => {
    const sites = [
      managed(),
      managed({
        id: "s2",
        slug: "personas-import",
        title: "Personas import",
        state: "inactive",
        schedule: { inactivatesAt: null, archivesAt: "2026-12-02T11:00:00Z", deletesAt: null },
      }),
      managed({
        id: "s3",
        slug: "forever",
        title: "Forever",
        schedule: { inactivatesAt: null, archivesAt: null, deletesAt: null },
      }),
    ];
    renderPane(<SitesListPane sites={sites} archived={[]} archivedOpen={false} canManage />, true);
    expect(screen.getByText("inactive in 21 h").className).toContain("text-apt-text-muted");
    expect(screen.getByText("archived in 23 h").className).toContain("text-apt-orange");
    expect(screen.getByText("no timer").className).toContain("text-apt-text-dim");
  });

  it("draws no Archived section for a member", () => {
    renderPane(
      <SitesListPane sites={[ownerSite()]} archived={[archivedSite]} archivedOpen canManage={false} />,
      false,
    );
    expect(screen.queryByText(/Archived \(/)).toBeNull();
  });

  it("folds the Archived section by default for a manager, and unfolds it on the archived path", () => {
    const { rerender } = renderPane(
      <SitesListPane sites={[managed()]} archived={[archivedSite]} archivedOpen={false} canManage />,
      true,
    );
    const header = screen.getByRole("button", { name: "Archived (1)" });
    expect(header.getAttribute("aria-expanded")).toBe("false");
    expect(screen.queryByText("Hybrid facts backfill")).toBeNull();

    rerender(
      <SitesScopeContext.Provider
        value={{ ecosystemId: "eco-1", canManage: true, owner: "mikefullerton", siteHandle: "mikefullerton", workspaceSlug: "mikefullerton", navigate, now: NOW }}
      >
        <SitesListPane sites={[managed()]} archived={[archivedSite]} archivedOpen canManage />
      </SitesScopeContext.Provider>,
    );
    expect(screen.getByRole("button", { name: "Archived (1)" }).getAttribute("aria-expanded")).toBe("true");
    expect(screen.getByText("Hybrid facts backfill")).toBeTruthy();
    expect(screen.getByText("archived 2 days ago")).toBeTruthy();
    expect(screen.getByText(/deletes in 5 days/)).toBeTruthy();
    expect(screen.getByText(/Archived sites are deleted after 7 days/)).toBeTruthy();
  });

  it("asks before Delete calls remove", async () => {
    renderPane(<SitesListPane sites={[managed()]} archived={[archivedSite]} archivedOpen canManage />, true);
    fireEvent.click(screen.getByRole("button", { name: "Delete Hybrid facts backfill" }));
    expect(hooks.remove.mutate).not.toHaveBeenCalled();

    const dialog = await screen.findByRole("dialog");
    expect(within(dialog).getByText(/Delete “Hybrid facts backfill”\?/)).toBeTruthy();
    expect(within(dialog).getByText(/This cannot be undone\./)).toBeTruthy();
    fireEvent.click(within(dialog).getByRole("button", { name: "Delete" }));
    await waitFor(() =>
      expect(hooks.remove.mutate).toHaveBeenCalledWith({ slug: "hybrid-facts-backfill" }, expect.anything()),
    );
  });
});
