// @vitest-environment jsdom
// SiteLayoutPane: Save sends `{ document }` only, and only after the validator passes it; a failed
// check lists its errors and sends nothing; Discard leaves without a request. SiteHeaderControls:
// Edit layout opens the layout view. The data hooks and the validator are mocked.
import { act, cleanup, fireEvent, render, screen, waitFor, within } from "@testing-library/react";
import type { ReactNode } from "react";
import { afterEach, beforeEach, describe, expect, it, vi } from "vitest";
import type { AdhManagedSite, AdhSiteMutations } from "@adh-sdk/data/adh-sites";
import type { SiteDocument } from "@adh-sdk/site-renderer";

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
      uploadFile: mutation(),
      deleteFile: mutation(),
    },
    site: null as AdhManagedSite | null,
    validate: vi.fn(),
  };
});

vi.mock("@adh-sdk/data/adh-sites", async (importOriginal) => {
  const actual = await importOriginal<typeof import("@adh-sdk/data/adh-sites")>();
  return {
    ...actual,
    useAdhSiteMutations: () => hooks.mutations,
    useSitesSettings: () => ({ data: { archivedDeleteAfterDays: 7 } }),
    useManagedSite: () => ({ data: hooks.site, isPending: false, error: null }),
    validateManagedSiteDocument: hooks.validate,
  };
});

import { SiteHeaderControls } from "../SiteHeaderControls";
import { SiteLayoutPane } from "../SiteLayoutPane";
import { SitesScopeContext, type SitesScopeValue } from "../sites-scope";

const NOW = Date.parse("2026-12-01T12:00:00Z");
const navigate = vi.fn();

const TWO: SiteDocument = {
  schemaVersion: 1,
  root: ["title-1", "subtitle-1"],
  elements: {
    "title-1": { type: "title", props: { text: "Narratives run" } },
    "subtitle-1": { type: "subtitle", props: { text: "Extracting facts" } },
  },
};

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
    document: TWO,
    ...over,
  };
}

function withScope(children: ReactNode, canManage = true) {
  const value: SitesScopeValue = {
    ecosystemId: "eco-1",
    canManage,
    owner: "mikefullerton",
    siteHandle: "mikefullerton",
    workspaceSlug: "mikefullerton",
    navigate,
    now: NOW,
  };
  return <SitesScopeContext.Provider value={value}>{children}</SitesScopeContext.Provider>;
}

/** Removes the first element on the page, so the draft differs from the stored document. */
function editDraft() {
  fireEvent.click(screen.getAllByRole("button", { name: /^Remove / })[0]!);
}

beforeEach(() => {
  navigate.mockReset();
  hooks.validate.mockReset();
  hooks.site = managed();
  for (const m of Object.values(hooks.mutations)) {
    m.mutate.mockReset();
    m.reset.mockReset();
    m.error = null;
  }
});
afterEach(cleanup);

describe("SiteLayoutPane", () => {
  it("saves { document } only, after the validator passes it", async () => {
    hooks.validate.mockResolvedValue({ valid: true });
    render(withScope(<SiteLayoutPane slug="narratives-run" />));
    const save = screen.getByRole("button", { name: "Save" }) as HTMLButtonElement;
    expect(save.disabled).toBe(true);

    editDraft();
    expect(save.disabled).toBe(false);
    fireEvent.click(save);

    await waitFor(() => expect(hooks.mutations.update.mutate).toHaveBeenCalledTimes(1));
    const expected = { schemaVersion: 1, root: ["subtitle-1"], elements: { "subtitle-1": TWO.elements["subtitle-1"] } };
    expect(hooks.validate).toHaveBeenCalledWith("eco-1", expected);
    const [variables, options] = hooks.mutations.update.mutate.mock.calls[0]!;
    expect(variables).toEqual({ slug: "narratives-run", patch: { document: expected } });

    // On success it returns to the site.
    (options as { onSuccess: () => void }).onSuccess();
    expect(navigate).toHaveBeenCalledWith({ kind: "site", slug: "narratives-run" });
  });

  // Review fix f2: the arranger is read-only while the layout is checked, so the PATCH carries the
  // document as it was at Save, not an edit made while the validator was out.
  it("holds the arranger read-only while checking and saves the document as it was at Save", async () => {
    let finishCheck: (result: { valid: boolean }) => void = () => {};
    hooks.validate.mockReturnValue(
      new Promise<{ valid: boolean }>((resolve) => {
        finishCheck = resolve;
      }),
    );
    const { container } = render(withScope(<SiteLayoutPane slug="narratives-run" />));
    editDraft();
    fireEvent.click(screen.getByRole("button", { name: "Save" }));

    expect(await screen.findByRole("button", { name: "Checking…" })).toBeDisabled();
    expect(container.querySelector("fieldset")?.getAttribute("aria-busy")).toBe("true");
    const removes = screen.getAllByRole("button", { name: /^Remove / });
    expect(removes).toHaveLength(1);
    for (const remove of removes) expect(remove).toBeDisabled();
    const palette = within(screen.getByRole("region", { name: "Elements" }));
    expect(palette.getByRole("button", { name: "Card" })).toBeDisabled();

    // Edits attempted while the check is out change nothing.
    fireEvent.click(removes[0]!);
    fireEvent.click(palette.getByRole("button", { name: "Card" }));
    expect(screen.getAllByRole("button", { name: /^Remove / })).toHaveLength(1);

    await act(async () => {
      finishCheck({ valid: true });
    });

    await waitFor(() => expect(hooks.mutations.update.mutate).toHaveBeenCalledTimes(1));
    const expected = { schemaVersion: 1, root: ["subtitle-1"], elements: { "subtitle-1": TWO.elements["subtitle-1"] } };
    expect(hooks.validate).toHaveBeenCalledWith("eco-1", expected);
    const [variables] = hooks.mutations.update.mutate.mock.calls[0]!;
    expect(variables).toEqual({ slug: "narratives-run", patch: { document: expected } });
  });

  it("lists the validator's errors and sends nothing when the check fails", async () => {
    hooks.validate.mockResolvedValue({
      valid: false,
      errors: [{ pointer: "/elements/subtitle-1/props/text", code: "invalid_prop", message: "text is too long" }],
    });
    render(withScope(<SiteLayoutPane slug="narratives-run" />));
    editDraft();
    fireEvent.click(screen.getByRole("button", { name: "Save" }));

    expect(await screen.findByText(/subtitle-1\): text is too long/)).toBeTruthy();
    expect(hooks.mutations.update.mutate).not.toHaveBeenCalled();
  });

  it("leaves without a request on Discard", () => {
    render(withScope(<SiteLayoutPane slug="narratives-run" />));
    editDraft();
    fireEvent.click(screen.getByRole("button", { name: "Discard" }));

    expect(navigate).toHaveBeenCalledWith({ kind: "site", slug: "narratives-run" });
    expect(hooks.validate).not.toHaveBeenCalled();
    expect(hooks.mutations.update.mutate).not.toHaveBeenCalled();
  });

  it("tells a member they cannot change the layout", () => {
    render(withScope(<SiteLayoutPane slug="narratives-run" />, false));
    expect(screen.getByText("Only people who manage this workspace can change a site's layout.")).toBeTruthy();
    expect(screen.queryByRole("button", { name: "Save" })).toBeNull();
  });
});

describe("SiteHeaderControls", () => {
  it("opens the layout view from Edit layout", () => {
    const site = managed();
    render(withScope(<SiteHeaderControls site={site} mutations={hooks.mutations as unknown as AdhSiteMutations} />));
    fireEvent.click(screen.getByRole("button", { name: "Edit layout" }));
    expect(navigate).toHaveBeenCalledWith({ kind: "layout", slug: "narratives-run" });
  });
});
