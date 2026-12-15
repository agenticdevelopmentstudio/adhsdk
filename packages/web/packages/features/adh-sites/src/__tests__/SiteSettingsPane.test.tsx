// @vitest-environment jsdom
// SiteSettingsPane, the Settings topic: one scrolling pane of cards General, Access, Lifespan and
// Danger zone, in that order (3.2(a)); General, Access and Lifespan saved together as one update
// (3.2(b)); Archive and Delete acting only after a confirm (3.2(c)); no dialog (3.2(d)); no `adh `,
// `CLI` or `MCP` text (3.5); and Open Site in its bar (1.4.3). The General card keeps the URL
// field's origin prefix (1.2.4, 1.2.5) and the address as a live link with a copy button (1.3.4,
// 1.3.10). Mocks the data hooks and the page origin.
import { cleanup, fireEvent, render, screen, waitFor, within } from "@testing-library/react";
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
    origin: null as string | null,
  };
});

vi.mock("../site-address", async (importOriginal) => {
  const actual = await importOriginal<typeof import("../site-address")>();
  return { ...actual, usePageOrigin: () => hooks.origin ?? window.location.origin };
});

vi.mock("@adh-sdk/data/adh-sites", async (importOriginal) => {
  const actual = await importOriginal<typeof import("@adh-sdk/data/adh-sites")>();
  return {
    ...actual,
    useAdhSiteMutations: () => hooks.mutations,
    useSitesSettings: () => ({ data: { archivedDeleteAfterDays: 7 } }),
    useManagedSite: () => ({
      data: hooks.site ?? undefined,
      isPlaceholderData: false,
      isPending: hooks.site === null,
      isError: false,
      error: null,
      refetch: vi.fn(),
    }),
  };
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
    document: { version: 1, root: [], elements: {} },
    ...over,
  };
}

function renderPane(siteHandle: string | null = "mikefullerton") {
  const value: SitesScopeValue = {
    ecosystemId: "eco-1",
    canManage: true,
    owner: "mikefullerton",
    siteHandle: siteHandle ?? undefined,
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

const save = () => screen.getByRole("button", { name: "Save" });
const card = (name: string) => screen.getByRole("region", { name });

beforeEach(() => {
  hooks.site = managed();
  hooks.origin = null;
  navigate.mockReset();
  for (const m of Object.values(hooks.mutations)) {
    m.mutate.mockReset();
    m.mutateAsync.mockReset();
    m.reset.mockReset();
    m.error = null;
  }
});

afterEach(cleanup);

describe("SiteSettingsPane", () => {
  it("3.2(a) draws the cards General, Access, Lifespan and Danger zone in that order, Danger zone last", () => {
    const { container } = renderPane();
    const cards = [...container.querySelectorAll("[data-settings-card]")].map((el) =>
      el.getAttribute("data-settings-card"),
    );
    expect(cards).toEqual(["General", "Access", "Lifespan", "Danger zone"]);
    expect(screen.getByText("Settings (Narratives run)")).toBeInTheDocument();
  });

  it("3.2(a) is one pane: every card is drawn at once, with no section list to switch between", () => {
    renderPane();
    expect(within(card("General")).getByLabelText("Title")).toBeInTheDocument();
    expect(within(card("Access")).getByText("Who can open the site.")).toBeInTheDocument();
    expect(within(card("Lifespan")).getByText(/When the site goes inactive/)).toBeInTheDocument();
    expect(within(card("Danger zone")).getByRole("button", { name: "Archive…" })).toBeInTheDocument();
    expect(screen.queryByRole("navigation", { name: "Sections" })).toBeNull();
  });

  it("3.2(b) saves General, Access and Lifespan together as one update from the pane", () => {
    renderPane();
    expect(save()).toBeDisabled();
    fireEvent.change(screen.getByLabelText("Title"), { target: { value: "Renamed" } });
    fireEvent.click(within(card("Access")).getByRole("radio", { name: /Public/ }));
    fireEvent.click(within(card("Lifespan")).getByRole("switch", { name: "Make inactive after a time" }));
    fireEvent.click(save());
    expect(hooks.mutations.update.mutate).toHaveBeenCalledTimes(1);
    const { slug, patch } = hooks.mutations.update.mutate.mock.calls[0]![0] as {
      slug: string;
      patch: Record<string, unknown>;
    };
    expect(slug).toBe("narratives-run");
    expect(patch.title).toBe("Renamed");
    expect(patch.visibility).toBe("public");
    expect(patch.lifespan).toEqual({ inactiveAfterMinutes: null });
    // The layout is the Design topic's: Settings never sends it.
    expect(patch.document).toBeUndefined();
  });

  it("3.2(b) Cancel drops the draft without saving", () => {
    renderPane();
    fireEvent.change(screen.getByLabelText("Title"), { target: { value: "Renamed" } });
    fireEvent.click(screen.getByRole("button", { name: "Cancel" }));
    expect(screen.getByLabelText("Title")).toHaveValue("Narratives run");
    expect(hooks.mutations.update.mutate).not.toHaveBeenCalled();
  });

  it("3.2(b) goes to the renamed site's Settings when the slug is saved", () => {
    hooks.mutations.update.mutate.mockImplementation((_vars, opts) =>
      opts?.onSuccess?.(managed({ slug: "renamed-run" }), _vars, undefined),
    );
    renderPane();
    fireEvent.change(screen.getByLabelText("URL"), { target: { value: "renamed-run" } });
    fireEvent.click(save());
    expect(navigate).toHaveBeenCalledWith({ kind: "settings", slug: "renamed-run" });
  });

  it("refuses a reserved slug before saving", () => {
    renderPane();
    fireEvent.change(screen.getByLabelText("URL"), { target: { value: "catalog" } });
    expect(screen.getByText("This slug is reserved. Choose another.")).toBeInTheDocument();
    expect(save()).toBeDisabled();
  });

  it("3.2(c) archives only after the confirm, then goes to the list", async () => {
    hooks.mutations.setState.mutate.mockImplementation((_vars, opts) => opts?.onSuccess?.());
    renderPane();
    fireEvent.click(screen.getByRole("button", { name: "Archive…" }));
    expect(hooks.mutations.setState.mutate).not.toHaveBeenCalled();
    fireEvent.click(await screen.findByRole("button", { name: "Archive" }));
    expect(hooks.mutations.setState.mutate.mock.calls[0]![0]).toEqual({ slug: "narratives-run", state: "archived" });
    await waitFor(() => expect(navigate).toHaveBeenCalledWith({ kind: "list" }));
  });

  it("3.2(c) a cancelled archive confirm changes nothing", async () => {
    renderPane();
    fireEvent.click(screen.getByRole("button", { name: "Archive…" }));
    await screen.findByRole("button", { name: "Archive" });
    // The confirm's Cancel, not the bar's (which is off with nothing to drop).
    fireEvent.click(screen.getAllByRole("button", { name: "Cancel" }).at(-1)!);
    expect(hooks.mutations.setState.mutate).not.toHaveBeenCalled();
    expect(navigate).not.toHaveBeenCalled();
  });

  it("3.2(c) deletes only once the slug is typed and confirmed, then goes to the list", async () => {
    hooks.mutations.remove.mutateAsync.mockResolvedValue(undefined);
    renderPane();
    fireEvent.click(screen.getByRole("button", { name: "Delete…" }));
    const typed = await screen.findByLabelText("Type narratives-run to confirm");
    const confirm = screen.getByRole("button", { name: "Permanently delete" });
    expect(confirm).toBeDisabled();
    fireEvent.change(typed, { target: { value: "narratives-run" } });
    fireEvent.click(confirm);
    await waitFor(() => expect(hooks.mutations.remove.mutateAsync).toHaveBeenCalledWith({ slug: "narratives-run" }));
    await waitFor(() => expect(navigate).toHaveBeenCalledWith({ kind: "list" }));
  });

  it("3.2(d) opens as a pane, not a dialog", () => {
    renderPane();
    expect(screen.queryByRole("dialog")).toBeNull();
    expect(screen.queryByText("Site settings")).toBeNull();
  });

  it("3.5 names neither the command line nor MCP", () => {
    const { container } = renderPane();
    const text = container.textContent ?? "";
    expect(text).not.toContain("adh ");
    expect(text).not.toContain("CLI");
    expect(text).not.toContain("MCP");
  });

  it("1.4.3 has an Open Site button in its bar", () => {
    hooks.origin = "https://hub.example.test";
    const open = vi.spyOn(window, "open").mockImplementation(() => null);
    renderPane();
    const bar = screen.getByRole("toolbar", { name: "Settings actions" });
    fireEvent.click(within(bar).getByRole("button", { name: "Open Site" }));
    expect(open).toHaveBeenCalledWith("https://hub.example.test/mikefullerton/sites/narratives-run", "_blank", "noopener");
    open.mockRestore();
  });

  it("1.2.4 labels the General card's slug field URL, with the full <origin>/<handle>/sites/ prefix", () => {
    hooks.origin = "https://hub.example.test";
    renderPane();
    const field = screen.getByLabelText("URL");
    expect(field).toHaveValue("narratives-run");
    expect(field.parentElement!.textContent).toBe("https://hub.example.test/mikefullerton/sites/");
  });

  it("1.2.5 shows the page origin it runs on, never a hard-coded host", () => {
    hooks.origin = "http://localhost:5173";
    renderPane();
    expect(screen.getByText("http://localhost:5173/mikefullerton/sites/")).toBeInTheDocument();
    expect(screen.queryByText(/agenticdeveloperhub\.com/)).toBeNull();
  });

  it("1.3.4 shows the site's address on the General card as a live link with a copy button", async () => {
    hooks.origin = "https://hub.example.test";
    const writeText = vi.fn(async () => undefined);
    Object.defineProperty(navigator, "clipboard", { value: { writeText }, configurable: true });
    renderPane();
    const url = "https://hub.example.test/mikefullerton/sites/narratives-run";
    const link = within(card("General")).getByRole("link", { name: url });
    expect(link).toHaveAttribute("href", url);
    expect(link).toHaveAttribute("target", "_blank");
    fireEvent.click(within(link.parentElement!).getByRole("button", { name: "Copy address" }));
    await waitFor(() => expect(writeText).toHaveBeenCalledWith(url));
  });

  it("1.3.10 shows no broken link on the General card while the address is not known", () => {
    hooks.site = managed({ address: null });
    renderPane(null);
    expect(within(card("General")).queryByRole("link")).toBeNull();
    expect(screen.getByText("…/sites/narratives-run")).toBeInTheDocument();
  });
});
