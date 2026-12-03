// @vitest-environment jsdom
// SiteSettingsPane: Save sends only the changed fields, a slug_taken refusal shows under the slug
// field, Clear is off on an inactive site, and a member is told they cannot change settings.
// Mocks the data hooks and the reads; the reads run on a fresh query client per test.
import { act, cleanup, fireEvent, render, screen } from "@testing-library/react";
import { QueryClient } from "@tanstack/react-query";
import { afterEach, beforeEach, describe, expect, it, vi } from "vitest";
import type { AdhManagedSite } from "@adh-sdk/data/adh-sites";

const hooks = vi.hoisted(() => {
  const mutation = () => ({
    mutate: vi.fn(),
    reset: vi.fn(),
    isPending: false,
    error: null as Error | null,
    variables: undefined,
  });
  return {
    mutations: {
      setState: mutation(),
      remove: mutation(),
      saveSettings: mutation(),
      update: mutation(),
      extend: mutation(),
      clearData: mutation(),
      uploadFile: mutation(),
      deleteFile: mutation(),
    },
    site: null as AdhManagedSite | null,
  };
});

const queries = vi.hoisted(() => ({ client: null as QueryClient | null }));

vi.mock("@adh-sdk/data/adh-sites", async (importOriginal) => {
  const actual = await importOriginal<typeof import("@adh-sdk/data/adh-sites")>();
  return {
    ...actual,
    useAdhSiteMutations: () => hooks.mutations,
    useSitesSettings: () => ({ data: { archivedDeleteAfterDays: 7 } }),
    useManagedSite: () => ({ data: hooks.site, isPending: false, error: null }),
    useManagedSiteFiles: () => ({ data: [], isPending: false, isError: false, error: null }),
    fetchSiteData: vi.fn(async () => ({
      data: { "/progress": { done: 3, total: 5 } },
      documents: [
        { key: "/progress", format: "object", revision: 2, bytes: 34, updatedAt: "2026-12-01T11:59:48Z" },
      ],
    })),
    fetchSiteLogStreams: vi.fn(async () => [{ stream: "main", lastSeq: 417, updatedAt: "2026-12-01T11:59:48Z" }]),
  };
});

vi.mock("@adh-sdk/data/query", async (importOriginal) => {
  const actual = await importOriginal<typeof import("@adh-sdk/data/query")>();
  return { ...actual, useToolkitQueryClient: () => queries.client! };
});

import { SiteSettingsPane } from "../SiteSettingsPane";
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
    ...over,
  };
}

function paneTree(canManage = true) {
  const value: SitesScopeValue = {
    ecosystemId: "eco-1",
    canManage,
    owner: "mikefullerton",
    siteHandle: "mikefullerton",
    workspaceSlug: "mikefullerton",
    navigate,
    now: NOW,
  };
  return (
    <SitesScopeContext.Provider value={value}>
      <SiteSettingsPane slug="narratives-run" />
    </SitesScopeContext.Provider>
  );
}

function renderPane(canManage = true) {
  return render(paneTree(canManage));
}

beforeEach(() => {
  navigate.mockReset();
  queries.client = new QueryClient({ defaultOptions: { queries: { retry: false } } });
  hooks.site = managed();
  for (const m of Object.values(hooks.mutations)) {
    m.mutate.mockReset();
    m.reset.mockReset();
    m.error = null;
  }
});
afterEach(cleanup);

describe("SiteSettingsPane", () => {
  it("shows the address prefix from the site's own address, which names its ecosystem", () => {
    hooks.site = managed({
      address: { ecosystem: "narratives", site: "narratives-run", path: "/narratives/sites/narratives-run" },
    });
    renderPane();
    expect(screen.getByText("agenticdeveloperhub.com/narratives/sites/")).toBeInTheDocument();
  });

  it("sends only the changed fields on Save", () => {
    renderPane();
    const save = screen.getByRole("button", { name: "Save changes" }) as HTMLButtonElement;
    expect(save.disabled).toBe(true);

    fireEvent.change(screen.getByLabelText("Title"), { target: { value: "Narratives run, December" } });
    fireEvent.click(screen.getByRole("radio", { name: /^Public/ }));
    expect(save.disabled).toBe(false);
    fireEvent.click(save);

    expect(hooks.mutations.update.mutate).toHaveBeenCalledTimes(1);
    expect(hooks.mutations.update.mutate.mock.calls[0]![0]).toEqual({
      slug: "narratives-run",
      patch: { title: "Narratives run, December", visibility: "public" },
    });
  });

  it("shows a slug_taken refusal under the slug field", () => {
    hooks.mutations.update.error = Object.assign(new Error("Slug already in use"), {
      status: 409,
      code: "slug_taken",
    });
    renderPane();
    const slug = screen.getByLabelText("Slug");
    expect(slug.getAttribute("aria-invalid")).toBe("true");
    const message = screen.getByText("Another site already uses this slug. Choose another.");
    // Under the slug field, in the same field group, not above the form.
    expect(slug.closest("div.flex.flex-col")?.contains(message)).toBe(true);
    expect(screen.queryByText("Slug already in use")).toBeNull();
  });

  it("turns Clear off on an inactive site", async () => {
    hooks.site = managed({ state: "inactive", schedule: { inactivatesAt: null, archivesAt: null, deletesAt: null } });
    renderPane();
    const clear = (await screen.findByRole("button", { name: "Clear /progress" })) as HTMLButtonElement;
    expect(clear.disabled).toBe(true);
    expect(clear.parentElement?.getAttribute("title")).toBe("Activate the site to clear its data");
    expect(screen.getByText("417 lines")).toBeTruthy();
  });

  it("lets an active site's data be cleared after a confirm", async () => {
    renderPane();
    const clear = (await screen.findByRole("button", { name: "Clear /progress" })) as HTMLButtonElement;
    expect(clear.disabled).toBe(false);
    fireEvent.click(clear);
    fireEvent.click(await screen.findByRole("button", { name: "Clear" }));
    expect(hooks.mutations.clearData.mutate).toHaveBeenCalledWith(
      { slug: "narratives-run", key: "/progress" },
      expect.anything(),
    );
  });

  // adh-sites-033 (review fix f5): the form diffs against the site it was seeded from.
  it("stays clean when a refetch brings another manager's change, and Discard re-seeds from it", () => {
    const { rerender } = renderPane();
    const save = () => screen.getByRole("button", { name: "Save changes" }) as HTMLButtonElement;
    const title = () => screen.getByLabelText("Title") as HTMLInputElement;

    hooks.site = managed({ title: "Renamed by Ana", revision: 2 });
    rerender(paneTree());
    // The untouched field keeps its seed and is not an edit that would revert Ana's title.
    expect(title().value).toBe("Narratives run");
    expect(save().disabled).toBe(true);

    fireEvent.change(screen.getByLabelText("Description"), { target: { value: "Scratch" } });
    expect(save().disabled).toBe(false);
    fireEvent.click(screen.getByRole("button", { name: "Discard" }));

    expect(hooks.mutations.update.reset).toHaveBeenCalled();
    expect(title().value).toBe("Renamed by Ana");
    expect((screen.getByLabelText("Description") as HTMLTextAreaElement).value).toBe("Extracting facts");
    expect(save().disabled).toBe(true);
  });

  it("sends only the edited field after a refetch changed another one", () => {
    const { rerender } = renderPane();
    hooks.site = managed({ title: "Renamed by Ana", revision: 2 });
    rerender(paneTree());

    fireEvent.change(screen.getByLabelText("Description"), { target: { value: "Scratch" } });
    fireEvent.click(screen.getByRole("button", { name: "Save changes" }));
    expect(hooks.mutations.update.mutate.mock.calls[0]![0]).toEqual({
      slug: "narratives-run",
      patch: { description: "Scratch" },
    });
  });

  // Review fix f5: a value the backend normalised used to keep the form dirty for good.
  it("re-seeds from the saved site, so a normalised value leaves the form clean", () => {
    renderPane();
    fireEvent.change(screen.getByLabelText("Description"), { target: { value: "New notes " } });
    fireEvent.click(screen.getByRole("button", { name: "Save changes" }));
    expect(hooks.mutations.update.mutate).toHaveBeenCalledTimes(1);

    const [, opts] = hooks.mutations.update.mutate.mock.calls[0]! as unknown as [
      unknown,
      { onSuccess: (saved: AdhManagedSite) => void },
    ];
    act(() => opts.onSuccess(managed({ description: "New notes", revision: 2 })));

    expect((screen.getByLabelText("Description") as HTMLTextAreaElement).value).toBe("New notes");
    expect((screen.getByRole("button", { name: "Save changes" }) as HTMLButtonElement).disabled).toBe(true);
    expect(navigate).not.toHaveBeenCalled();
  });

  it("re-seeds and follows a saved slug rename to the new settings path", () => {
    renderPane();
    fireEvent.change(screen.getByLabelText("Slug"), { target: { value: "narratives-board" } });
    fireEvent.click(screen.getByRole("button", { name: "Save changes" }));

    const [vars, opts] = hooks.mutations.update.mutate.mock.calls[0]! as unknown as [
      unknown,
      { onSuccess: (saved: AdhManagedSite) => void },
    ];
    expect(vars).toEqual({ slug: "narratives-run", patch: { slug: "narratives-board" } });
    act(() => opts.onSuccess(managed({ slug: "narratives-board", revision: 2 })));

    expect(navigate).toHaveBeenCalledWith({ kind: "settings", slug: "narratives-board" });
    expect((screen.getByLabelText("Slug") as HTMLInputElement).value).toBe("narratives-board");
    expect((screen.getByRole("button", { name: "Save changes" }) as HTMLButtonElement).disabled).toBe(true);
  });

  // adh-sites-029 (review fix f7): a reserved slug is refused before the save, against the
  // backend's whole RESERVED_SITE_SLUG_SET, not only the path grammar's `archived` and `new`.
  it.each(["archived", "new", "settings", "catalog", "validate"])("refuses the reserved slug %s under the slug field and keeps Save off", (reserved) => {
    renderPane();
    const slug = screen.getByLabelText("Slug");
    fireEvent.change(slug, { target: { value: reserved } });

    const message = screen.getByText("This slug is reserved. Choose another.");
    expect(slug.getAttribute("aria-invalid")).toBe("true");
    expect(slug.closest("div.flex.flex-col")?.contains(message)).toBe(true);
    const save = screen.getByRole("button", { name: "Save changes" }) as HTMLButtonElement;
    expect(save.disabled).toBe(true);
    fireEvent.click(save);
    expect(hooks.mutations.update.mutate).not.toHaveBeenCalled();
  });

  it("clears the reserved-slug error once the slug is changed again", () => {
    renderPane();
    const slug = screen.getByLabelText("Slug");
    fireEvent.change(slug, { target: { value: "archived" } });
    expect(screen.getByText("This slug is reserved. Choose another.")).toBeTruthy();

    fireEvent.change(slug, { target: { value: "archived-runs" } });
    expect(screen.queryByText("This slug is reserved. Choose another.")).toBeNull();
    expect(slug.getAttribute("aria-invalid")).toBeNull();
    expect((screen.getByRole("button", { name: "Save changes" }) as HTMLButtonElement).disabled).toBe(false);
  });

  // Review fix f9: the Lifespan sentence branches on site-time's nextSweepStep.
  it("words the Lifespan card's next sweep step", () => {
    const { rerender } = renderPane();
    expect(screen.getByText(/It now goes inactive in 21 h\./)).toBeTruthy();

    hooks.site = managed({
      state: "archived",
      schedule: { inactivatesAt: null, archivesAt: null, deletesAt: "2026-12-06T12:00:00Z" },
    });
    rerender(paneTree());
    expect(screen.getByText(/It will be deleted in 5 days\./)).toBeTruthy();

    hooks.site = managed({
      state: "inactive",
      schedule: { inactivatesAt: null, archivesAt: "2026-12-02T11:00:00Z", deletesAt: null },
    });
    rerender(paneTree());
    expect(screen.getByText(/It will be archived in 23 h\./)).toBeTruthy();

    hooks.site = managed({ schedule: { inactivatesAt: null, archivesAt: null, deletesAt: null } });
    rerender(paneTree());
    expect(screen.getByText(/No timer is running\./)).toBeTruthy();
  });

  it("tells a member they cannot change settings", () => {
    renderPane(false);
    expect(screen.getByText("Only people who manage this workspace can change a site's settings.")).toBeTruthy();
    expect(screen.queryByRole("button", { name: "Save changes" })).toBeNull();
  });
});
