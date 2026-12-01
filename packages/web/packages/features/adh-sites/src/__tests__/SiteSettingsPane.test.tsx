// @vitest-environment jsdom
// SiteSettingsPane: Save sends only the changed fields, a slug_taken refusal shows under the slug
// field, Clear is off on an inactive site, and a member is told they cannot change settings.
// Mocks the data hooks and the reads; the reads run on a fresh query client per test.
import { cleanup, fireEvent, render, screen } from "@testing-library/react";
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

function renderPane(canManage = true) {
  const value: SitesScopeValue = {
    ecosystemId: "eco-1",
    canManage,
    owner: "mikefullerton",
    workspaceSlug: "mikefullerton",
    navigate,
    now: NOW,
  };
  return render(
    <SitesScopeContext.Provider value={value}>
      <SiteSettingsPane slug="narratives-run" />
    </SitesScopeContext.Provider>,
  );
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

  it("tells a member they cannot change settings", () => {
    renderPane(false);
    expect(screen.getByText("Only people who manage this workspace can change a site's settings.")).toBeTruthy();
    expect(screen.queryByRole("button", { name: "Save changes" })).toBeNull();
  });
});
