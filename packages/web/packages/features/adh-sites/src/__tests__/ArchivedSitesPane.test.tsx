// @vitest-environment jsdom
// ArchivedSitesPane: Activate and Delete… act on the selected rows and hold each other while one is
// in flight; Delete… confirms first; the retention dialog saves the ecosystem's setting. Mocks the
// data hooks.
import { act, cleanup, fireEvent, render, screen, waitFor, within } from "@testing-library/react";
import { afterEach, beforeEach, describe, expect, it, vi } from "vitest";
import type { AdhManagedSite } from "@adh-sdk/data/adh-sites";

const hooks = vi.hoisted(() => {
  const mutation = () => ({
    mutate: vi.fn(),
    mutateAsync: vi.fn(),
    reset: vi.fn(),
    isPending: false,
    error: null as Error | null,
  });
  return {
    mutations: {
      setState: mutation(),
      remove: mutation(),
      saveSettings: mutation(),
    },
    sites: { current: [] as AdhManagedSite[] },
    days: { current: 7 as number | undefined },
  };
});

vi.mock("@adh-sdk/data/adh-sites", async (importOriginal) => {
  const actual = await importOriginal<typeof import("@adh-sdk/data/adh-sites")>();
  return {
    ...actual,
    useAdhSiteMutations: () => hooks.mutations,
    useManagedSites: () => ({
      data: hooks.sites.current,
      isPending: false,
      isError: false,
      error: null,
      refetch: vi.fn(),
    }),
    useSitesSettings: () => ({
      data: hooks.days.current === undefined ? undefined : { archivedDeleteAfterDays: hooks.days.current },
    }),
  };
});

import { ArchivedSitesPane } from "../ArchivedSitesPane";
import { SitesScopeContext, type SitesScopeValue } from "../sites-scope";

const NOW = Date.parse("2026-12-01T12:00:00Z");

function archived(slug: string, title: string): AdhManagedSite {
  return {
    id: slug,
    ecosystemId: "eco-1",
    owner: { kind: "customer", id: "c1" },
    address: null,
    slug,
    title,
    description: "",
    templateKey: "run-monitor",
    themeKey: null,
    colorMode: "system",
    visibility: "ecosystem",
    state: "archived",
    revision: 1,
    lifespan: { inactiveAfterMinutes: 1440, restartOnPush: true, archiveAfterMinutes: 1440 },
    lastActivityAt: null,
    stateChangedAt: "2026-11-30T12:00:00Z",
    schedule: { inactivatesAt: null, archivesAt: null, deletesAt: "2026-12-07T12:00:00Z" },
    createdBy: "u1",
    createdAt: null,
    updatedAt: null,
  };
}

function renderPane() {
  const value: SitesScopeValue = {
    ecosystemId: "eco-1",
    canManage: true,
    owner: "acme",
    siteHandle: "acme",
    workspaceSlug: "acme",
    navigate: vi.fn(),
    now: NOW,
  };
  return render(
    <SitesScopeContext.Provider value={value}>
      <ArchivedSitesPane />
    </SitesScopeContext.Provider>,
  );
}

/** A promise the test settles by hand. */
function deferred<T>() {
  let resolve!: (value: T) => void;
  let reject!: (error: Error) => void;
  const promise = new Promise<T>((res, rej) => {
    resolve = res;
    reject = rej;
  });
  return { promise, resolve, reject };
}

const button = (name: string) => screen.getByRole("button", { name }) as HTMLButtonElement;
const select = (title: string) => fireEvent.click(screen.getByRole("checkbox", { name: `Select ${title}` }));

beforeEach(() => {
  hooks.sites.current = [archived("docs-run", "Docs run"), archived("old-run", "Old run")];
  hooks.days.current = 7;
  for (const m of Object.values(hooks.mutations)) {
    m.mutate.mockReset();
    m.mutateAsync.mockReset();
    m.reset.mockReset();
    m.isPending = false;
    m.error = null;
  }
});
afterEach(cleanup);

describe("ArchivedSitesPane", () => {
  it("lists each archived site with its countdown and a foot naming the retention", () => {
    renderPane();
    expect(screen.getByText("Docs run")).toBeTruthy();
    expect(screen.getAllByText("deletes in 6 days")).toHaveLength(2);
    expect(screen.getByText(/2 archived sites/)).toBeTruthy();
    expect(screen.getByText(/Each is deleted 7 days after it was archived/)).toBeTruthy();
  });

  it("disables Activate and Delete… while no row is selected", () => {
    renderPane();
    expect(button("Activate").disabled).toBe(true);
    expect(button("Delete…").disabled).toBe(true);
    select("Docs run");
    expect(button("Activate").disabled).toBe(false);
    expect(button("Delete…").disabled).toBe(false);
  });

  it("says so when there are no archived sites", () => {
    hooks.sites.current = [];
    renderPane();
    expect(screen.getByText("No archived sites")).toBeTruthy();
  });

  // adh-sites-129: Activate calls setState(active) for each selected site, then clears the selection.
  it("activates the selected sites", async () => {
    hooks.mutations.setState.mutateAsync.mockResolvedValue({});
    renderPane();
    select("Docs run");
    select("Old run");
    fireEvent.click(button("Activate"));
    await waitFor(() => expect(hooks.mutations.setState.mutateAsync).toHaveBeenCalledTimes(2));
    expect(hooks.mutations.setState.mutateAsync).toHaveBeenCalledWith({ slug: "docs-run", state: "active" });
    expect(hooks.mutations.setState.mutateAsync).toHaveBeenCalledWith({ slug: "old-run", state: "active" });
    await waitFor(() => expect(button("Activate").disabled).toBe(true));
  });

  // adh-sites-129, review f5: an Activate in flight holds Delete…, so the two never race.
  it("holds Delete… while an Activate is in flight", async () => {
    const pending = deferred<unknown>();
    hooks.mutations.setState.mutateAsync.mockReturnValue(pending.promise);
    renderPane();
    select("Docs run");
    fireEvent.click(button("Activate"));
    expect(button("Activate").disabled).toBe(true);
    expect(button("Delete…").disabled).toBe(true);
    await act(async () => pending.resolve({}));
  });

  it("shows an Activate that failed", async () => {
    hooks.mutations.setState.mutateAsync.mockRejectedValue(new Error("Site is being deleted"));
    renderPane();
    select("Docs run");
    fireEvent.click(button("Activate"));
    expect(await screen.findByText("Site is being deleted")).toBeTruthy();
  });

  it("confirms before deleting, then deletes the selected sites", async () => {
    hooks.mutations.remove.mutateAsync.mockResolvedValue(undefined);
    renderPane();
    select("Docs run");
    fireEvent.click(button("Delete…"));
    const dialog = screen.getByRole("dialog");
    expect(within(dialog).getByText("Permanently delete Docs run?")).toBeTruthy();
    expect(hooks.mutations.remove.mutateAsync).not.toHaveBeenCalled();
    fireEvent.click(within(dialog).getByRole("button", { name: "Permanently delete" }));
    await waitFor(() => expect(hooks.mutations.remove.mutateAsync).toHaveBeenCalledWith({ slug: "docs-run" }));
    await waitFor(() => expect(screen.queryByRole("dialog")).toBeNull());
  });

  it("cancelling the confirm deletes nothing", () => {
    renderPane();
    select("Docs run");
    fireEvent.click(button("Delete…"));
    fireEvent.click(within(screen.getByRole("dialog")).getByRole("button", { name: "Cancel" }));
    expect(hooks.mutations.remove.mutateAsync).not.toHaveBeenCalled();
    expect(screen.queryByRole("dialog")).toBeNull();
  });

  // review f5: a delete in flight holds Activate.
  it("holds Activate while a delete is in flight", async () => {
    const pending = deferred<undefined>();
    hooks.mutations.remove.mutateAsync.mockReturnValue(pending.promise);
    renderPane();
    select("Docs run");
    fireEvent.click(button("Delete…"));
    fireEvent.click(within(screen.getByRole("dialog")).getByRole("button", { name: "Permanently delete" }));
    await waitFor(() => expect(hooks.mutations.remove.mutateAsync).toHaveBeenCalled());
    // The open confirm hides the page from the accessibility tree, so look past it.
    expect((screen.getByRole("button", { name: "Activate", hidden: true }) as HTMLButtonElement).disabled).toBe(true);
    await act(async () => pending.resolve(undefined));
  });

  it("keeps a failed delete in the confirm with its message", async () => {
    hooks.mutations.remove.mutateAsync.mockRejectedValue(new Error("Delete failed"));
    renderPane();
    select("Docs run");
    fireEvent.click(button("Delete…"));
    fireEvent.click(within(screen.getByRole("dialog")).getByRole("button", { name: "Permanently delete" }));
    expect(await within(screen.getByRole("dialog")).findByText("Delete failed")).toBeTruthy();
  });

  it("saves a new retention from the Delete after dialog", () => {
    renderPane();
    fireEvent.click(button("Delete after: 7 days…"));
    const dialog = screen.getByRole("dialog");
    // review f6: the setting is the ecosystem's, and the dialog says so.
    expect(within(dialog).getByText("Applies to every archived site in this ecosystem.")).toBeTruthy();
    const days = within(dialog).getByLabelText("Days");
    const save = within(dialog).getByRole("button", { name: "Save" }) as HTMLButtonElement;
    expect(save.disabled).toBe(true);
    fireEvent.change(days, { target: { value: "91" } });
    expect(save.disabled).toBe(true);
    fireEvent.change(days, { target: { value: "14" } });
    fireEvent.click(save);
    expect(hooks.mutations.saveSettings.mutate).toHaveBeenCalledWith(
      { archivedDeleteAfterDays: 14 },
      expect.anything(),
    );
  });

  it("holds Delete after until the settings load", () => {
    hooks.days.current = undefined;
    renderPane();
    expect(button("Delete after: ……").disabled).toBe(true);
  });
});
