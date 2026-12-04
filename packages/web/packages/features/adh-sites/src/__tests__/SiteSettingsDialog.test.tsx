// @vitest-environment jsdom
// SiteSettingsDialog: it opens at once from the list row with Layout waiting for the read; Save
// sends one update with only the changed fields and goes to the saved slug; a reserved slug and a
// slug_taken refusal show under the slug field and mark General; a dirty Cancel asks Discard or
// Stay; Archive… confirms and goes to the list, or stays open on unsaved edits; Escape in the delete
// confirm closes that confirm alone; and a member gets no dialog. Mocks the data hooks; the arranger is a stand-in.
import { cleanup, fireEvent, render, screen, waitFor } from "@testing-library/react";
import { afterEach, beforeEach, describe, expect, it, vi } from "vitest";
import type { AdhManagedSite } from "@adh-sdk/data/adh-sites";

const hooks = vi.hoisted(() => {
  const mutation = () => ({
    mutate: vi.fn(),
    mutateAsync: vi.fn(async () => undefined),
    reset: vi.fn(),
    isPending: false,
    error: null as Error | null,
    variables: undefined,
  });
  return {
    mutations: {
      setState: mutation(),
      remove: mutation(),
      update: mutation(),
      extend: mutation(),
      create: mutation(),
    },
    site: null as AdhManagedSite | null,
    placeholder: false,
    readError: null as Error | null,
  };
});

vi.mock("@adh-sdk/data/adh-sites", async (importOriginal) => {
  const actual = await importOriginal<typeof import("@adh-sdk/data/adh-sites")>();
  return {
    ...actual,
    useAdhSiteMutations: () => hooks.mutations,
    useSitesSettings: () => ({ data: { archivedDeleteAfterDays: 7 } }),
    useManagedSite: () => ({
      data: hooks.site ?? undefined,
      isPlaceholderData: hooks.placeholder,
      isPending: hooks.site === null,
      isError: hooks.readError !== null,
      error: hooks.readError,
    }),
    validateManagedSiteDocument: vi.fn(async () => ({ valid: true, errors: [], truncated: false })),
  };
});

vi.mock("../SiteArranger", () => ({
  SiteArranger: () => <div data-testid="arranger" />,
}));

import { SiteSettingsDialog } from "../SiteSettingsDialog";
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
    description: "Extracting facts",
    templateKey: "run-monitor",
    themeKey: "fishlamp",
    colorMode: "dark",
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
    document: { version: 1, root: [], elements: {} },
    ...over,
  };
}

function renderDialog(canManage = true, initialSection?: "general" | "layout") {
  const value: SitesScopeValue = {
    ecosystemId: "eco-1",
    canManage,
    owner: "mikefullerton",
    siteHandle: "mikefullerton",
    workspaceSlug: "mikefullerton",
    navigate,
    now: NOW,
  };
  // A fresh element each time, so a rerender reads the mocked hooks again.
  const ui = () => (
    <SitesScopeContext.Provider value={{ ...value }}>
      <SiteSettingsDialog slug="narratives-run" initialSection={initialSection} />
    </SitesScopeContext.Provider>
  );
  const view = render(ui());
  return { ...view, refresh: () => view.rerender(ui()) };
}

const save = () => screen.getByRole("button", { name: "Save" });
/** A row of the section list, found by its label (the marker's name is not in its text). */
const section = (name: string): HTMLButtonElement =>
  [...screen.getByRole("navigation", { name: "Sections" }).querySelectorAll("button")].find(
    (b) => b.textContent === name,
  )!;

beforeEach(() => {
  navigate.mockReset();
  hooks.site = managed();
  hooks.placeholder = false;
  hooks.readError = null;
  for (const m of Object.values(hooks.mutations)) {
    m.mutate.mockReset();
    m.reset.mockReset();
    m.error = null;
  }
});
afterEach(cleanup);

describe("SiteSettingsDialog", () => {
  it("is titled Site settings with the site name and the five sections, on General", () => {
    renderDialog();
    expect(screen.getByRole("dialog", { name: "Site settings" })).toBeInTheDocument();
    expect(screen.getByText("How the site is named and how it looks.")).toBeInTheDocument();
    for (const name of ["General", "Access", "Lifespan", "Layout", "Danger zone"]) {
      expect(section(name)).toBeDefined();
    }
    expect(section("General")).toHaveAttribute("aria-current", "true");
    expect(save()).toBeDisabled();
  });

  it("opens on Layout for the layout view", () => {
    renderDialog(true, "layout");
    expect(screen.getByTestId("arranger")).toBeInTheDocument();
  });

  it("draws from the list row at once and shows Layout loading until the read lands", () => {
    hooks.site = managed({ document: undefined });
    hooks.placeholder = true;
    renderDialog(true, "layout");
    expect(screen.getByRole("dialog", { name: "Site settings" })).toBeInTheDocument();
    expect(screen.queryByTestId("arranger")).toBeNull();
  });

  it("takes the layout from the site's own read once it lands, keeping the row's other edits", () => {
    hooks.site = managed({ document: undefined });
    hooks.placeholder = true;
    const view = renderDialog(true, "general");
    fireEvent.change(screen.getByLabelText("Title"), { target: { value: "Renamed" } });

    hooks.site = managed();
    hooks.placeholder = false;
    view.refresh();
    fireEvent.click(section("Layout"));
    expect(screen.getByTestId("arranger")).toBeInTheDocument();
    // Taking the document is not an edit of the layout.
    expect(section("Layout").querySelector('[aria-label="unsaved changes"]')).toBeNull();
    expect(section("General").querySelector('[aria-label="unsaved changes"]')).not.toBeNull();
  });

  it("stays open on the row with the draft when the site's first read fails, and says so", () => {
    hooks.site = managed({ document: undefined });
    hooks.placeholder = true;
    const view = renderDialog(true, "general");
    fireEvent.change(screen.getByLabelText("Title"), { target: { value: "Renamed" } });

    // TanStack drops the placeholder when the first read fails: no data, an error.
    hooks.site = null;
    hooks.placeholder = false;
    hooks.readError = new Error("Server error");
    view.refresh();
    expect(screen.getByRole("dialog", { name: "Site settings" })).toBeInTheDocument();
    expect(screen.getByLabelText("Title")).toHaveValue("Renamed");
    expect(screen.getByText("Couldn't read the site: Server error")).toBeInTheDocument();
    fireEvent.click(section("Layout"));
    expect(screen.getByText("The layout shows once the site can be read.")).toBeInTheDocument();
  });

  it("sends one update with only the changed fields and goes to the saved slug", () => {
    hooks.mutations.update.mutate.mockImplementation((_vars, opts) =>
      opts?.onSuccess?.(managed({ title: "Renamed" }), _vars, undefined),
    );
    renderDialog();
    fireEvent.change(screen.getByLabelText("Title"), { target: { value: "Renamed" } });
    expect(section("General").querySelector('[aria-label="unsaved changes"]')).not.toBeNull();
    fireEvent.click(save());
    expect(hooks.mutations.update.mutate).toHaveBeenCalledTimes(1);
    expect(hooks.mutations.update.mutate.mock.calls[0]![0]).toEqual({
      slug: "narratives-run",
      patch: { title: "Renamed" },
    });
    expect(navigate).toHaveBeenCalledWith({ kind: "site", slug: "narratives-run" });
  });

  it("refuses a reserved slug before saving and marks General", () => {
    renderDialog();
    fireEvent.change(screen.getByLabelText("Slug"), { target: { value: "catalog" } });
    expect(screen.getByText("This slug is reserved. Choose another.")).toBeInTheDocument();
    expect(section("General").querySelector('[aria-label="has an error"]')).not.toBeNull();
    fireEvent.click(save());
    expect(hooks.mutations.update.mutate).not.toHaveBeenCalled();
  });

  it("shows a slug_taken refusal under the slug field", () => {
    hooks.mutations.update.error = Object.assign(new Error("taken"), { code: "slug_taken" });
    renderDialog();
    expect(screen.getByText("Another site already uses this slug. Choose another.")).toBeInTheDocument();
    expect(screen.queryByText("taken")).toBeNull();
  });

  it("asks Discard or Stay on a dirty Cancel, and Discard returns to the site", async () => {
    renderDialog();
    fireEvent.change(screen.getByLabelText("Title"), { target: { value: "Renamed" } });
    fireEvent.click(screen.getByRole("button", { name: "Cancel" }));
    expect(await screen.findByText("Discard unsaved changes?")).toBeInTheDocument();
    fireEvent.click(screen.getByRole("button", { name: "Discard" }));
    expect(navigate).toHaveBeenCalledWith({ kind: "site", slug: "narratives-run" });
  });

  it("closes a pristine dialog at once", () => {
    renderDialog();
    fireEvent.click(screen.getByRole("button", { name: "Cancel" }));
    expect(navigate).toHaveBeenCalledWith({ kind: "site", slug: "narratives-run" });
  });

  it("archives from the Danger zone after a confirmation, then goes to the list", async () => {
    hooks.mutations.setState.mutate.mockImplementation((_vars, opts) => opts?.onSuccess?.());
    renderDialog();
    fireEvent.click(section("Danger zone"));
    expect(screen.getByText("These act at once, after a confirmation. They are not part of Save.")).toBeInTheDocument();
    fireEvent.click(screen.getByRole("button", { name: "Archive…" }));
    fireEvent.click(await screen.findByRole("button", { name: "Archive" }));
    expect(hooks.mutations.setState.mutate.mock.calls[0]![0]).toEqual({ slug: "narratives-run", state: "archived" });
    await waitFor(() => expect(navigate).toHaveBeenCalledWith({ kind: "list" }));
  });

  it("keeps the dialog open after archiving when the draft holds unsaved edits", async () => {
    hooks.mutations.setState.mutate.mockImplementation((_vars, opts) => opts?.onSuccess?.());
    renderDialog();
    fireEvent.change(screen.getByLabelText("Title"), { target: { value: "Renamed" } });
    fireEvent.click(section("Danger zone"));
    fireEvent.click(screen.getByRole("button", { name: "Archive…" }));
    fireEvent.click(await screen.findByRole("button", { name: "Archive" }));
    expect(hooks.mutations.setState.mutate.mock.calls[0]![0]).toEqual({ slug: "narratives-run", state: "archived" });
    await waitFor(() => expect(screen.queryByRole("button", { name: "Archive" })).toBeNull());
    expect(navigate).not.toHaveBeenCalled();
    fireEvent.click(section("General"));
    expect(screen.getByLabelText("Title")).toHaveValue("Renamed");
    fireEvent.click(screen.getByRole("button", { name: "Cancel" }));
    expect(await screen.findByText("Discard unsaved changes?")).toBeInTheDocument();
  });

  it("closes only the delete confirm on Escape: the settings dialog stays, unguarded", async () => {
    renderDialog();
    fireEvent.change(screen.getByLabelText("Title"), { target: { value: "Renamed" } });
    fireEvent.click(section("Danger zone"));
    fireEvent.click(screen.getByRole("button", { name: "Delete…" }));
    const typed = await screen.findByLabelText("Type narratives-run to confirm");
    fireEvent.keyDown(typed, { key: "Escape" });
    await waitFor(() => expect(screen.queryByLabelText("Type narratives-run to confirm")).toBeNull());
    expect(navigate).not.toHaveBeenCalled();
    expect(screen.queryByText("Discard unsaved changes?")).toBeNull();
    expect(screen.getByRole("dialog", { name: "Site settings" })).toBeInTheDocument();
  });

  it("draws nothing for a member", () => {
    renderDialog(false);
    expect(screen.queryByRole("dialog")).toBeNull();
  });
});
