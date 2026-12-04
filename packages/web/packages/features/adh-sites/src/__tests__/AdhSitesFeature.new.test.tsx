// @vitest-environment jsdom
// AdhSitesFeature's new views: `["new"]` draws the wizard over the list for a manager and the list
// only for a member; `["new", "progress"]` opens the wizard on Name; `[slug, "settings"]` and
// `[slug, "layout"]` draw the site's page with the settings dialog over it, on General or Layout,
// for a manager only. The rail stack is a pass-through that draws each row and the level's `+` as
// the rail does (named `<newLabel>`, or `<newLabel> (<reason>)` while disabled); the data hooks are
// mocked, the gallery's thumbnails are not drawn, and the settings dialog is a stand-in (its own
// test covers it).
import { cleanup, fireEvent, render, screen } from "@testing-library/react";
import type { ReactNode } from "react";
import { afterEach, beforeEach, describe, expect, it, vi } from "vitest";
import type { AdhManagedSite } from "@adh-sdk/data/adh-sites";
import type { TopicLevel } from "@adh-sdk/ui/blocks";

const hooks = vi.hoisted(() => ({
  canManage: true,
  sites: [] as unknown[],
  managedEcosystemIds: [] as (string | undefined)[],
  addressEcosystemIds: [] as (string | undefined)[],
  ownerReads: [] as string[],
  /** The owner list is re-reading (a cached answer is served meanwhile). */
  ownerFetching: false,
  /** A manager's archived list, once read; undefined leaves it loading. */
  archived: undefined as unknown[] | undefined,
  handle: "acme-product" as string | null,
  handleError: null as Error | null,
  error: null as unknown,
  /** The site list is still being read. */
  pending: false,
}));

vi.mock("@adh-sdk/data/ecosystems", async (importOriginal) => {
  const actual = await importOriginal<typeof import("@adh-sdk/data/ecosystems")>();
  return {
    ...actual,
    useWorkspaceDefaultEcosystemId: () => ({
      isPending: false,
      isLoadingError: false,
      ecosystemId: "eco-1",
      canManage: hooks.canManage,
    }),
  };
});

vi.mock("@adh-sdk/data/adh-sites", async (importOriginal) => {
  const actual = await importOriginal<typeof import("@adh-sdk/data/adh-sites")>();
  const mutation = () => ({ mutate: vi.fn(), reset: vi.fn(), isPending: false, error: null, variables: undefined });
  const query = (enabled: boolean) => ({
    data: enabled && !hooks.pending ? hooks.sites : undefined,
    error: enabled ? hooks.error : null,
    isPending: !enabled || hooks.pending,
    isError: false,
    isFetching: false,
  });
  return {
    ...actual,
    useManagedSites: (ecosystemId: string | undefined, state?: string) => {
      if (state === undefined) hooks.managedEcosystemIds.push(ecosystemId);
      if (state === "archived" && ecosystemId !== undefined && hooks.archived !== undefined)
        return { ...query(true), data: hooks.archived };
      return query(ecosystemId !== undefined && state === undefined);
    },
    useOwnerSites: (owner: string | undefined) => {
      if (owner !== undefined) hooks.ownerReads.push(owner);
      return { ...query(owner !== undefined), isFetching: owner !== undefined && hooks.ownerFetching };
    },
    useSiteEcosystemAddress: (ecosystemId: string | undefined) => {
      hooks.addressEcosystemIds.push(ecosystemId);
      return {
        data:
          ecosystemId === undefined || hooks.handle === null
            ? undefined
            : { handle: hooks.handle, fromWorkspace: false, path: `/${hooks.handle}/sites` },
        isError: ecosystemId !== undefined && hooks.handleError !== null,
        error: ecosystemId === undefined ? null : hooks.handleError,
      };
    },
    useAdhSiteMutations: () => ({
      setState: mutation(),
      remove: mutation(),
      saveSettings: mutation(),
      saveAddress: mutation(),
      update: mutation(),
      extend: mutation(),
      clearData: mutation(),
      create: mutation(),
      uploadFile: mutation(),
      deleteFile: mutation(),
    }),
    useSitesSettings: () => ({ data: { archivedDeleteAfterDays: 7 } }),
  };
});

vi.mock("@adh-sdk/resource", async (importOriginal) => ({
  ...(await importOriginal<typeof import("@adh-sdk/resource")>()),
  RailHostBoundary: ({ children }: { children: ReactNode }) => <>{children}</>,
  StackLevels: ({ levels, children }: { levels: TopicLevel[]; children: ReactNode }) => (
    <>
      <div data-testid="rail-selected">{levels[0]?.selectedId ?? ""}</div>
      {/* Each rail row, named by an aria-label alone so its label is not on the page twice. */}
      {levels[0]?.items.map((item) => (
        <button
          key={item.id}
          type="button"
          aria-label={`Rail: ${String(item.label)}`}
          onClick={() => levels[0]?.onSelect?.(item.id)}
        />
      ))}
      {levels[0] && (levels[0].onNew || levels[0].newDisabled) ? (
        <button
          type="button"
          aria-label={
            levels[0].newDisabled && levels[0].newDisabledReason
              ? `${levels[0].newLabel} (${levels[0].newDisabledReason})`
              : levels[0].newLabel
          }
          disabled={Boolean(levels[0].newDisabled)}
          onClick={() => levels[0]?.onNew?.()}
        />
      ) : null}
      {children}
    </>
  ),
}));

vi.mock("@adh-sdk/site-renderer", async (importOriginal) => {
  const actual = await importOriginal<typeof import("@adh-sdk/site-renderer")>();
  return { ...actual, SiteRenderer: () => null };
});

vi.mock("../SiteSettingsDialog", () => ({
  SiteSettingsDialog: ({ slug, initialSection }: { slug: string; initialSection?: string }) => (
    <div data-testid="settings-dialog">{`${slug} ${initialSection ?? ""}`}</div>
  ),
}));

import { AdhSitesFeature } from "../AdhSitesFeature";

const navigate = vi.fn();

function site(over: Partial<AdhManagedSite> = {}): AdhManagedSite {
  return {
    id: "s1",
    ecosystemId: "eco-1",
    owner: { kind: "customer", id: "c1" },
    address: { ecosystem: "acme", site: "narratives-run", path: "/acme/sites/narratives-run" },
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

function renderFeature(path: string[]) {
  return render(<AdhSitesFeature workspaceSlug="acme" path={path} navigate={navigate} />);
}

/** The wizard's current step, read from its track, or null when no wizard is drawn. */
function wizardStep(): string | null {
  const li = document.querySelector('[role="dialog"] [aria-current="step"]');
  if (!li) return null;
  return [...li.childNodes]
    .filter((node) => !(node instanceof HTMLElement))
    .map((node) => node.textContent ?? "")
    .join("")
    .trim();
}

beforeEach(() => {
  hooks.canManage = true;
  hooks.sites = [site()];
  hooks.managedEcosystemIds = [];
  hooks.addressEcosystemIds = [];
  hooks.ownerReads = [];
  hooks.ownerFetching = false;
  hooks.archived = undefined;
  hooks.handle = "acme-product";
  hooks.handleError = null;
  hooks.error = null;
  hooks.pending = false;
  navigate.mockReset();
});

afterEach(cleanup);

describe("AdhSitesFeature new, settings and layout views", () => {
  it("draws the wizard over the list for a manager at [\"new\"], on Starting point", () => {
    renderFeature(["new"]);
    expect(wizardStep()).toBe("Starting point");
    // The wizard may be modal, so the rail under it can be out of the accessibility tree but is still drawn.
    expect(screen.getByRole("button", { name: "Rail: Narratives run", hidden: true })).toBeInTheDocument();
    expect(screen.getByTestId("rail-selected").textContent).toBe("");
  });

  it("draws the list only for a member at [\"new\"]", () => {
    hooks.canManage = false;
    renderFeature(["new"]);
    expect(wizardStep()).toBeNull();
    expect(screen.getByRole("button", { name: "Rail: Narratives run" })).toBeInTheDocument();
  });

  it("opens the wizard on Name for [\"new\", \"progress\"]", () => {
    renderFeature(["new", "progress"]);
    expect(wizardStep()).toBe("Name");
  });

  it("opens the settings dialog on Layout for [slug, \"layout\"] and selects the slug in the rail", () => {
    renderFeature(["narratives-run", "layout"]);
    expect(screen.getByTestId("settings-dialog").textContent).toBe("narratives-run layout");
    expect(screen.getByTestId("rail-selected").textContent).toBe("narratives-run");
  });

  it("opens the settings dialog on General for [slug, \"settings\"]", () => {
    renderFeature(["narratives-run", "settings"]);
    expect(screen.getByTestId("settings-dialog").textContent).toBe("narratives-run general");
  });

  it("opens no settings dialog for a member", () => {
    hooks.canManage = false;
    renderFeature(["narratives-run", "settings"]);
    expect(screen.queryByTestId("settings-dialog")).toBeNull();
  });

  it("opens [\"new\"] from the level's + for a manager, and keeps a member's disabled with its reason", () => {
    renderFeature([]);
    // With sites listed the level's + is the one New site: the detail is the select hint.
    const buttons = screen.getAllByRole("button", { name: "New site" });
    expect(buttons).toHaveLength(1);
    buttons[0]!.click();
    expect(navigate).toHaveBeenCalledWith(["new"]);
    cleanup();

    hooks.canManage = false;
    renderFeature([]);
    const disabled = screen.getAllByRole("button", { name: /^New site \(Only people who manage/ });
    expect(disabled).toHaveLength(1);
    expect(disabled[0]).toBeDisabled();
  });

  it("offers New site in an empty list's detail as well as on the +", () => {
    hooks.sites = [];
    renderFeature([]);
    expect(screen.getByText("No sites yet")).toBeInTheDocument();
    const buttons = screen.getAllByRole("button", { name: "New site" });
    expect(buttons).toHaveLength(2);
    for (const button of buttons) button.click();
    expect(navigate).toHaveBeenCalledTimes(2);
    expect(navigate).toHaveBeenNthCalledWith(2, ["new"]);
    cleanup();

    hooks.canManage = false;
    renderFeature([]);
    const disabled = screen.getAllByRole("button", { name: /^New site \(Only people who manage/ });
    expect(disabled).toHaveLength(2);
    for (const button of disabled) expect(button).toBeDisabled();
  });

  // adh-sites-122
  it("says what it is reading while the list loads", () => {
    hooks.pending = true;
    renderFeature([]);
    expect(screen.getByText("Loading sites…")).toBeInTheDocument();
    expect(screen.getByText("Reading this workspace's sites.")).toBeInTheDocument();
    expect(screen.queryByText("No sites yet")).not.toBeInTheDocument();
  });
});

// A product's Sites row opens the feature on THAT ecosystem (Mike, 2026-12-02): the host names it,
// and the host shows the row only to the ecosystem's manager.
describe("AdhSitesFeature scoped to a named ecosystem", () => {
  function renderScoped(path: string[]) {
    return render(<AdhSitesFeature workspaceSlug="acme" ecosystemId="eco-product" path={path} navigate={navigate} />);
  }

  it("shows the named ecosystem's handle in the address, never the workspace's", () => {
    hooks.sites = [];
    renderScoped([]);
    expect(hooks.addressEcosystemIds).toContain("eco-product");
    expect(screen.getByText("agenticdeveloperhub.com/acme-product/sites/<name>")).toBeInTheDocument();
    expect(screen.queryByText("agenticdeveloperhub.com/acme/sites/<name>")).not.toBeInTheDocument();
  });

  it("shows no handle while the named ecosystem's is still being read", () => {
    hooks.sites = [];
    hooks.handle = null;
    renderScoped([]);
    expect(screen.getByText("agenticdeveloperhub.com/…/sites/<name>")).toBeInTheDocument();
  });

  it("says so when the named ecosystem's handle cannot be read", () => {
    hooks.sites = [];
    hooks.handle = null;
    hooks.handleError = new Error("the backend is down");
    renderScoped([]);
    expect(screen.getByRole("alert").textContent).toBe(
      "Couldn't read this ecosystem's site address: the backend is down",
    );
  });

  it("says nothing of the handle while it is only still being read", () => {
    hooks.sites = [];
    hooks.handle = null;
    renderScoped([]);
    expect(screen.queryByRole("alert")).toBeNull();
  });

  it("lists the named ecosystem's sites, not the workspace's", () => {
    renderScoped([]);
    expect(hooks.managedEcosystemIds).toContain("eco-product");
    expect(hooks.managedEcosystemIds).not.toContain("eco-1");
    expect(screen.getByRole("button", { name: "Rail: Narratives run" })).toBeInTheDocument();
  });

  it("opens the new site wizard there, as its manager, even where the workspace says member", () => {
    hooks.canManage = false;
    renderScoped(["new"]);
    expect(wizardStep()).toBe("Starting point");
  });

  it("says Sites is off for that ecosystem, not for the workspace, when the ecosystem's is off", () => {
    hooks.error = Object.assign(new Error("feature removed"), { status: 403, code: "feature_removed" });
    renderScoped([]);
    expect(screen.getByText("Sites isn't turned on for this ecosystem")).toBeInTheDocument();
    expect(screen.queryByText(/for this workspace/)).not.toBeInTheDocument();
    expect(screen.getByRole("link", { name: "Open Ecosystems" }).getAttribute("href")).toBe("/acme/ecosystems/eco-product");
    cleanup();

    renderFeature([]);
    expect(screen.getByText("Sites isn't turned on for this workspace")).toBeInTheDocument();
    // The rail lists nothing while the feature is off.
    expect(screen.queryByRole("button", { name: "Rail: Narratives run" })).toBeNull();
  });
});

// A member at the workspace's old address `/<workspace>/sites/<slug>` for a site of another
// ecosystem the workspace owns (every site's address before migration 0341) is told where the site
// is now, as the visitor view is.
describe("AdhSitesFeature onMoved", () => {
  const elsewhere = () =>
    site({ address: { ecosystem: "acme-docs", site: "narratives-run", path: "/acme-docs/sites/narratives-run" } });

  it("tells the host the address of a site of another ecosystem at the workspace's path, once", () => {
    hooks.canManage = false;
    hooks.sites = [elsewhere()];
    const onMoved = vi.fn();
    const { rerender } = render(
      <AdhSitesFeature workspaceSlug="acme" path={["narratives-run"]} navigate={navigate} onMoved={onMoved} />,
    );
    expect(onMoved).toHaveBeenCalledTimes(1);
    expect(onMoved).toHaveBeenCalledWith("/acme-docs/sites/narratives-run");
    expect(hooks.ownerReads).toContain("acme");
    expect(screen.getByText("Loading sites…")).toBeInTheDocument();
    // A host passes a new callback on every render; the address is still told once.
    rerender(
      <AdhSitesFeature workspaceSlug="acme" path={["narratives-run"]} navigate={navigate} onMoved={onMoved} />,
    );
    expect(onMoved).toHaveBeenCalledTimes(1);
  });

  it("reads the workspace handle lower-cased", () => {
    hooks.canManage = false;
    hooks.sites = [elsewhere()];
    const onMoved = vi.fn();
    render(<AdhSitesFeature workspaceSlug="Acme" path={["narratives-run"]} navigate={navigate} onMoved={onMoved} />);
    expect(hooks.ownerReads).toContain("acme");
    expect(onMoved).toHaveBeenCalledWith("/acme-docs/sites/narratives-run");
  });

  // A slug is unique per ecosystem only: the workspace's list can hold `narratives-run` twice.
  const twins = () => [
    site({ id: "here", title: "Workspace run" }),
    site({
      id: "there",
      title: "Docs run",
      address: { ecosystem: "acme-docs", site: "narratives-run", path: "/acme-docs/sites/narratives-run" },
    }),
  ];

  it("lists both of a member's sites that share a slug, and opens the other ecosystem's at its address", () => {
    hooks.canManage = false;
    hooks.sites = twins();
    const onMoved = vi.fn();
    render(<AdhSitesFeature workspaceSlug="acme" path={[]} navigate={navigate} onMoved={onMoved} />);

    fireEvent.click(screen.getByRole("button", { name: "Rail: Docs run" }));
    expect(onMoved).toHaveBeenCalledWith("/acme-docs/sites/narratives-run");
    expect(navigate).not.toHaveBeenCalled();
    fireEvent.click(screen.getByRole("button", { name: "Rail: Workspace run" }));
    expect(navigate).toHaveBeenCalledWith(["narratives-run"]);
  });

  it("without an onMoved shows a member one row per slug, the workspace's own", () => {
    hooks.canManage = false;
    hooks.sites = twins();
    render(<AdhSitesFeature workspaceSlug="acme" path={[]} navigate={navigate} />);
    expect(screen.queryByRole("button", { name: "Rail: Docs run" })).toBeNull();
    fireEvent.click(screen.getByRole("button", { name: "Rail: Workspace run" }));
    expect(navigate).toHaveBeenCalledWith(["narratives-run"]);
  });

  it("says nothing for the workspace's own site", () => {
    const onMoved = vi.fn();
    render(<AdhSitesFeature workspaceSlug="acme" path={["narratives-run"]} navigate={navigate} onMoved={onMoved} />);
    expect(onMoved).not.toHaveBeenCalled();
    expect(screen.queryByText("Loading sites…")).not.toBeInTheDocument();
  });

  it("says nothing on the list, whatever addresses its sites have", () => {
    hooks.sites = [elsewhere()];
    const onMoved = vi.fn();
    render(<AdhSitesFeature workspaceSlug="acme" path={[]} navigate={navigate} onMoved={onMoved} />);
    expect(onMoved).not.toHaveBeenCalled();
  });

  it("says nothing when the host named the ecosystem", () => {
    hooks.sites = [elsewhere()];
    const onMoved = vi.fn();
    render(
      <AdhSitesFeature
        workspaceSlug="acme"
        ecosystemId="eco-product"
        path={["narratives-run"]}
        navigate={navigate}
        onMoved={onMoved}
      />,
    );
    expect(onMoved).not.toHaveBeenCalled();
    expect(hooks.ownerReads).toEqual([]);
  });

  it("reads no owner list without an onMoved (a manager's view reads the managed list instead)", () => {
    hooks.sites = [elsewhere()];
    render(<AdhSitesFeature workspaceSlug="acme" path={["narratives-run"]} navigate={navigate} />);
    expect(hooks.ownerReads).toEqual([]);
  });

  it("waits for the owner list to settle, and tells the address once across re-reads", () => {
    hooks.canManage = false;
    hooks.sites = [elsewhere()];
    hooks.ownerFetching = true;
    const onMoved = vi.fn();
    const ui = () => (
      <AdhSitesFeature workspaceSlug="acme" path={["narratives-run"]} navigate={navigate} onMoved={onMoved} />
    );
    const { rerender } = render(ui());
    expect(onMoved).not.toHaveBeenCalled();
    hooks.ownerFetching = false;
    rerender(ui());
    expect(onMoved).toHaveBeenCalledTimes(1);
    hooks.ownerFetching = true;
    rerender(ui());
    hooks.ownerFetching = false;
    rerender(ui());
    expect(onMoved).toHaveBeenCalledTimes(1);
  });

  it("never sends a manager away from a site their own lists hold, whatever the owner list says", () => {
    hooks.canManage = true;
    hooks.archived = [];
    // The managed list holds the slug; the owner list (the same rows here) names another ecosystem.
    hooks.sites = [elsewhere()];
    const onMoved = vi.fn();
    render(<AdhSitesFeature workspaceSlug="acme" path={["narratives-run"]} navigate={navigate} onMoved={onMoved} />);
    expect(onMoved).not.toHaveBeenCalled();
    expect(screen.queryByText("Loading…")).not.toBeInTheDocument();
  });
});
