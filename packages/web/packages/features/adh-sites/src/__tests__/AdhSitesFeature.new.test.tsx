// @vitest-environment jsdom
// AdhSitesFeature's new views: `["new"]` draws the wizard over the list for a manager and the list
// only for a member; `["new", "progress"]` opens the wizard on Name. A manager's site opens a child
// level of six topics, Page, Settings, Design, Data, Files and CLI, each opening its own pane
// (3.1(a)); the old `[slug, "settings"]` and `[slug, "layout"]` URLs open the Settings and Design
// topics (3.1(c)); a member's site is its page alone (3.1(d)), and no settings dialog opens
// anywhere (3.2(d)). The rail stack is a pass-through that draws each row and the level's `+` as
// the rail does (named `<newLabel>`, or `<newLabel> (<reason>)` while disabled), and the topics
// level's rows (`Topic: <label>`); the data hooks are mocked, the gallery's thumbnails are not
// drawn, and the topic panes other than Page are stand-ins (their own tests cover them).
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
  /** The owner list's rows, when they differ from the managed list's; undefined uses `sites`. */
  ownerSites: undefined as unknown[] | undefined,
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
      if (owner !== undefined && hooks.ownerSites !== undefined)
        return { ...query(true), data: hooks.ownerSites, error: null, isFetching: hooks.ownerFetching };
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
      {/* The site's topics level, when one is open: its rows in order, and the one selected. */}
      {levels[1] ? (
        <nav aria-label="Topics" data-selected={levels[1].selectedId ?? ""}>
          {levels[1].items.map((item) => (
            <button key={item.id} type="button" onClick={() => levels[1]?.onSelect?.(item.id)}>
              {`Topic: ${String(item.label)}`}
            </button>
          ))}
        </nav>
      ) : null}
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

// The topic panes other than Page, as stand-ins that say which pane is open, and for which site.
vi.mock("../SiteSettingsPane", () => ({
  SiteSettingsPane: ({ slug }: { slug: string }) => <div data-testid="pane">{`settings ${slug}`}</div>,
}));
vi.mock("../SiteDesignPane", () => ({
  SiteDesignPane: ({ slug }: { slug: string }) => <div data-testid="pane">{`design ${slug}`}</div>,
}));
vi.mock("../SiteDataPane", () => ({
  SiteDataPane: ({ slug }: { slug: string }) => <div data-testid="pane">{`data ${slug}`}</div>,
}));
vi.mock("../SiteFilesPane", () => ({
  SiteFilesPane: ({ slug }: { slug: string }) => <div data-testid="pane">{`files ${slug}`}</div>,
}));
// The visitor view, as a stand-in naming the owner and path it was asked for.
vi.mock("../AdhSitesVisitorFeature", () => ({
  AdhSitesVisitorFeature: ({ owner, path }: { owner: string; path: readonly string[] }) => (
    <div data-testid="visitor">{`visitor ${owner}/${path.join("/")}`}</div>
  ),
}));
vi.mock("../SiteCliPane", () => ({
  SiteCliPane: ({ slug }: { slug: string }) => <div data-testid="pane">{`cli ${slug}`}</div>,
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
  hooks.ownerSites = undefined;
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

  it("3.1(a) shows a manager's site as the topics Page, Settings, Design, Data, Files, CLI, in that order", () => {
    renderFeature(["narratives-run"]);
    const topics = screen.getByRole("navigation", { name: "Topics" });
    expect([...topics.querySelectorAll("button")].map((b) => b.textContent)).toEqual([
      "Topic: Page",
      "Topic: Settings",
      "Topic: Design",
      "Topic: Data",
      "Topic: Files",
      "Topic: CLI",
    ]);
    expect(topics.getAttribute("data-selected")).toBe("site");
  });

  it("3.1(a) opens each topic's own pane, and selects that topic", () => {
    const expected: Record<string, { path: string[]; pane: string | null }> = {
      Page: { path: ["narratives-run"], pane: null },
      Settings: { path: ["narratives-run", "settings"], pane: "settings narratives-run" },
      Design: { path: ["narratives-run", "design"], pane: "design narratives-run" },
      Data: { path: ["narratives-run", "data"], pane: "data narratives-run" },
      Files: { path: ["narratives-run", "files"], pane: "files narratives-run" },
      CLI: { path: ["narratives-run", "cli"], pane: "cli narratives-run" },
    };
    for (const [label, { path, pane }] of Object.entries(expected)) {
      navigate.mockReset();
      const view = renderFeature(["narratives-run"]);
      fireEvent.click(screen.getByRole("button", { name: `Topic: ${label}` }));
      expect(navigate).toHaveBeenCalledWith(path);
      view.unmount();

      renderFeature(path);
      const topics = screen.getByRole("navigation", { name: "Topics" });
      expect(topics.getAttribute("data-selected")).toBe(path[1] ?? "site");
      if (pane === null) expect(screen.queryByTestId("pane")).toBeNull();
      else expect(screen.getByTestId("pane").textContent).toBe(pane);
      cleanup();
    }
  });

  it("3.1(c) opens the Settings topic for the old [slug, \"settings\"] URL", () => {
    renderFeature(["narratives-run", "settings"]);
    expect(screen.getByTestId("pane").textContent).toBe("settings narratives-run");
    expect(screen.getByRole("navigation", { name: "Topics" }).getAttribute("data-selected")).toBe("settings");
    expect(screen.getByTestId("rail-selected").textContent).toBe("narratives-run");
  });

  it("3.1(c) opens the Design topic for the old [slug, \"layout\"] URL", () => {
    renderFeature(["narratives-run", "layout"]);
    expect(screen.getByTestId("pane").textContent).toBe("design narratives-run");
    expect(screen.getByRole("navigation", { name: "Topics" }).getAttribute("data-selected")).toBe("design");
  });

  it("3.1(d) keeps a member's site its page alone: no topics, and every topic URL shows the page", () => {
    hooks.canManage = false;
    for (const second of [undefined, "settings", "layout", "design", "data", "files", "cli"]) {
      renderFeature(second ? ["narratives-run", second] : ["narratives-run"]);
      expect(screen.queryByRole("navigation", { name: "Topics" })).toBeNull();
      expect(screen.queryByTestId("pane")).toBeNull();
      cleanup();
    }
  });

  it("3.2(d) opens no settings dialog, for the Settings topic or any other", () => {
    for (const second of ["settings", "layout", "design"]) {
      renderFeature(["narratives-run", second]);
      expect(screen.queryByRole("dialog")).toBeNull();
      cleanup();
    }
  });

  it("3.5(d) says nothing of adh or MCP in the empty state", () => {
    hooks.sites = [];
    const { container } = renderFeature([]);
    expect(screen.getByText("No sites yet")).toBeInTheDocument();
    const text = container.textContent ?? "";
    expect(text).not.toContain("adh");
    expect(text).not.toContain("MCP");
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
    expect(screen.getByText(`${window.location.host}/acme-product/sites/<name>`)).toBeInTheDocument();
    expect(screen.queryByText(`${window.location.host}/acme/sites/<name>`)).not.toBeInTheDocument();
  });

  it("shows no handle while the named ecosystem's is still being read", () => {
    hooks.sites = [];
    hooks.handle = null;
    renderScoped([]);
    expect(screen.getByText(`${window.location.host}/…/sites/<name>`)).toBeInTheDocument();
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

describe("AdhSitesFeature: a Personal ecosystem's site at the account's address (adh-sites-ux-fixes 5.3(e))", () => {
  // Migration 0360 addresses a Personal ecosystem's sites by the account's slug, so Open Site sends
  // the signed-in owner to /<account>/sites/<slug>, the workspace's own path.
  const personal = () =>
    site({
      id: "s-personal",
      ecosystemId: "eco-personal",
      address: { ecosystem: "acme", site: "owner-walk-page", path: "/acme/sites/owner-walk-page" },
      slug: "owner-walk-page",
      title: "Owner walk page",
    });

  it("shows the manager the site as its visitors see it when the workspace's own ecosystem holds no such slug", () => {
    hooks.archived = [];
    hooks.sites = [site()];
    hooks.ownerSites = [personal()];
    const onMoved = vi.fn();
    render(<AdhSitesFeature workspaceSlug="Acme" path={["owner-walk-page"]} navigate={navigate} onMoved={onMoved} />);
    expect(screen.getByTestId("visitor")).toHaveTextContent("visitor acme/owner-walk-page");
    expect(onMoved).not.toHaveBeenCalled();
  });

  it("shows it too when Sites is off for the workspace's own ecosystem", () => {
    hooks.archived = [];
    hooks.sites = [];
    hooks.error = Object.assign(new Error("Sites is not enabled"), { status: 404, code: "feature_not_enabled" });
    hooks.ownerSites = [personal()];
    render(<AdhSitesFeature workspaceSlug="acme" path={["owner-walk-page"]} navigate={navigate} onMoved={vi.fn()} />);
    expect(screen.getByTestId("visitor")).toHaveTextContent("visitor acme/owner-walk-page");
    expect(screen.queryByText("Sites isn't turned on for this workspace")).not.toBeInTheDocument();
  });

  it("keeps the manager view for a slug the workspace's own ecosystem holds", () => {
    hooks.archived = [];
    hooks.sites = [site({ slug: "owner-walk-page", title: "Workspace page" })];
    hooks.ownerSites = [personal()];
    render(<AdhSitesFeature workspaceSlug="acme" path={["owner-walk-page"]} navigate={navigate} onMoved={vi.fn()} />);
    expect(screen.queryByTestId("visitor")).not.toBeInTheDocument();
  });

  it("leaves a member's view alone: their list already opens such a site", () => {
    hooks.canManage = false;
    hooks.sites = [personal()];
    render(<AdhSitesFeature workspaceSlug="acme" path={["owner-walk-page"]} navigate={navigate} onMoved={vi.fn()} />);
    expect(screen.queryByTestId("visitor")).not.toBeInTheDocument();
  });
});
