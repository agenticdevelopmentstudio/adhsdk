// @vitest-environment jsdom
// SiteDesignPane, the Design topic: the shared SplitViewControl and useSplitView with the labels
// Layout and Preview (3.3(a)); two tabs below 64rem (3.3(b)); side by side or tabbed at 64rem and
// wider (3.3(c)); the preview drawing the unsaved draft with the site's live data, redrawn as the
// layout is edited (3.3(d)); Save from the topic (3.3(e)); no `adh `, `CLI` or `MCP` text (3.5);
// Open Site in its bar (1.4.4).
//
// The width is `useMediaQuery(SPLIT_VIEW_MIN_WIDTH)`, mocked both ways by answering the
// `window.matchMedia` it subscribes to: the ui package ships its hooks bundled into shared chunks,
// so a `vi.mock` of the hook's entry would not reach the copy `useSplitView` calls. The arranger and
// the live page are stand-ins: the arranger hands the pane an edited layout, and the live page
// shows what it was given.
import { cleanup, fireEvent, render, screen, waitFor, within } from "@testing-library/react";
import { afterEach, beforeEach, describe, expect, it, vi } from "vitest";
import type { AdhManagedSite } from "@adh-sdk/data/adh-sites";
import { SPLIT_VIEW_MIN_WIDTH } from "@adh-sdk/ui/blocks";

const hooks = vi.hoisted(() => {
  const mutation = () => ({
    mutate: vi.fn(),
    mutateAsync: vi.fn(async () => undefined),
    reset: vi.fn(),
    isPending: false,
    error: null as Error | null,
  });
  return {
    mutations: { update: mutation(), setState: mutation(), remove: mutation(), extend: mutation() },
    site: null as AdhManagedSite | null,
    validate: vi.fn(async () => ({ valid: true, errors: [], truncated: false })),
  };
});

vi.mock("@adh-sdk/data/adh-sites", async (importOriginal) => {
  const actual = await importOriginal<typeof import("@adh-sdk/data/adh-sites")>();
  return {
    ...actual,
    useAdhSiteMutations: () => hooks.mutations,
    useManagedSite: () => ({
      data: hooks.site ?? undefined,
      isPlaceholderData: false,
      isPending: hooks.site === null,
      isError: false,
      error: null,
      refetch: vi.fn(),
    }),
    validateManagedSiteDocument: (...args: unknown[]) => hooks.validate(...(args as [])),
  };
});

vi.mock("../SiteWaiting", async (importOriginal) => {
  const actual = await importOriginal<typeof import("../SiteWaiting")>();
  return { ...actual, useManagedSiteParts: () => [] };
});

// The edited layout the stand-in arranger hands the pane: the page with a second heading.
const EDITED = {
  schemaVersion: 1,
  root: ["h", "h2"],
  elements: {
    h: { type: "heading", props: { text: { $data: "/headline" } } },
    h2: { type: "heading", props: { text: "Added in the draft" } },
  },
};
vi.mock("../SiteArranger", () => ({
  SiteArranger: ({ onChange }: { onChange: (doc: unknown) => void }) => (
    <div data-testid="arranger">
      <button type="button" onClick={() => onChange(EDITED)}>
        Add a heading
      </button>
    </div>
  ),
}));

// The live page as a stand-in: what it was asked to draw, and from which site.
vi.mock("@adh-sdk/site-renderer/live", () => ({
  LiveSite: ({ target, document }: { target: unknown; document?: { root: string[] } | null }) => (
    <div data-testid="live-site" data-target={JSON.stringify(target)}>
      {document ? document.root.join(",") : "stored page"}
    </div>
  ),
}));

import { SiteDesignPane } from "../SiteDesignPane";
import { SitesScopeContext, type SitesScopeValue } from "../sites-scope";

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
    templateKey: null,
    themeKey: "fishlamp",
    colorMode: "dark",
    visibility: "ecosystem",
    state: "active",
    revision: 1,
    lifespan: { inactiveAfterMinutes: 1440, restartOnPush: true, archiveAfterMinutes: 1440 },
    lastActivityAt: null,
    stateChangedAt: null,
    schedule: { inactivatesAt: null, archivesAt: null, deletesAt: null },
    createdBy: "u1",
    createdAt: null,
    updatedAt: null,
    document: {
      schemaVersion: 1,
      root: ["h"],
      elements: { h: { type: "heading", props: { text: { $data: "/headline" } } } },
    },
    ...over,
  };
}

/** `useMediaQuery` answers `wide` for the split's width query, and no to every other. */
function mockWidth(wide: boolean) {
  window.matchMedia = ((query: string) => ({
    matches: query === SPLIT_VIEW_MIN_WIDTH ? wide : false,
    media: query,
    onchange: null,
    addListener: () => {},
    removeListener: () => {},
    addEventListener: () => {},
    removeEventListener: () => {},
    dispatchEvent: () => false,
  })) as unknown as typeof window.matchMedia;
}

function renderPane() {
  const value: SitesScopeValue = {
    ecosystemId: "eco-1",
    canManage: true,
    owner: "mikefullerton",
    siteHandle: "mikefullerton",
    workspaceSlug: "mikefullerton",
    navigate,
    now: Date.now(),
  };
  return render(
    <SitesScopeContext.Provider value={value}>
      <SiteDesignPane slug="narratives-run" />
    </SitesScopeContext.Provider>,
  );
}

const control = (container: HTMLElement) => container.querySelector<HTMLElement>('[data-slot="split-view-control"]')!;

beforeEach(() => {
  hooks.site = managed();
  hooks.validate.mockClear();
  navigate.mockReset();
  for (const m of Object.values(hooks.mutations)) {
    m.mutate.mockReset();
    m.reset.mockReset();
  }
});

afterEach(cleanup);

describe("SiteDesignPane", () => {
  it("3.3(a) uses the shared split-view control with the labels Layout and Preview", () => {
    mockWidth(false);
    const { container } = renderPane();
    expect(screen.getByText("Design (Narratives run)")).toBeInTheDocument();
    const split = control(container);
    expect(split).not.toBeNull();
    expect(within(split).getByText("Layout")).toBeInTheDocument();
    expect(within(split).getByText("Preview")).toBeInTheDocument();
    expect(within(split).queryByText("Edit")).toBeNull();
  });

  it("3.3(b) is two tabs below 64rem: no side-by-side choice, one pane at a time", () => {
    mockWidth(false);
    const { container } = renderPane();
    expect(screen.queryByRole("group", { name: "Design layout" })).toBeNull();
    expect(screen.queryByLabelText("Side by side view")).toBeNull();
    expect(within(control(container)).getByText("Layout")).toBeInTheDocument();
    expect(screen.getByTestId("arranger")).toBeInTheDocument();
    expect(screen.queryByTestId("live-site")).toBeNull();
    fireEvent.click(within(control(container)).getByText("Preview"));
    expect(screen.queryByTestId("arranger")).toBeNull();
    expect(screen.getByTestId("live-site")).toBeInTheDocument();
  });

  it("3.3(c) offers side by side or tabbed at 64rem and wider, opening side by side", () => {
    mockWidth(true);
    const { container } = renderPane();
    expect(screen.getByLabelText("Side by side view")).toBeInTheDocument();
    expect(screen.getByLabelText("Single tabbed view")).toBeInTheDocument();
    expect(container.querySelector('[data-split-layout="split"]')).not.toBeNull();
    expect(screen.getByTestId("arranger")).toBeInTheDocument();
    expect(screen.getByTestId("live-site")).toBeInTheDocument();
    fireEvent.click(screen.getByLabelText("Single tabbed view"));
    expect(container.querySelector('[data-split-layout="tabbed"]')).not.toBeNull();
    expect(screen.queryByTestId("live-site")).toBeNull();
  });

  it("3.3(d) previews the unsaved layout with the site's live data, and redraws as it is edited", () => {
    mockWidth(true);
    renderPane();
    const live = screen.getByTestId("live-site");
    // The site's own live feed (its data, logs and files), drawing the draft rather than the stored page.
    expect(JSON.parse(live.getAttribute("data-target")!)).toEqual({
      kind: "manager",
      ecosystemId: "eco-1",
      slug: "narratives-run",
    });
    expect(live).toHaveTextContent("h");
    fireEvent.click(screen.getByRole("button", { name: "Add a heading" }));
    expect(screen.getByTestId("live-site")).toHaveTextContent("h,h2");
    expect(hooks.mutations.update.mutate).not.toHaveBeenCalled();
  });

  it("3.3(e) saves the layout from this topic: checked, then sent as the site's document", async () => {
    mockWidth(true);
    renderPane();
    const save = screen.getByRole("button", { name: "Save" });
    expect(save).toBeDisabled();
    fireEvent.click(screen.getByRole("button", { name: "Add a heading" }));
    fireEvent.click(screen.getByRole("button", { name: "Save" }));
    await waitFor(() => expect(hooks.mutations.update.mutate).toHaveBeenCalledTimes(1));
    expect(hooks.validate).toHaveBeenCalledTimes(1);
    const vars = hooks.mutations.update.mutate.mock.calls[0]![0] as { slug: string; patch: { document: typeof EDITED } };
    expect(vars.slug).toBe("narratives-run");
    expect(vars.patch.document.root).toEqual(["h", "h2"]);
    expect(Object.keys(vars.patch)).toEqual(["document"]);
  });

  it("3.3(e) does not save a layout the check refuses, and says why", async () => {
    mockWidth(true);
    hooks.validate.mockResolvedValueOnce({
      valid: false,
      errors: [{ pointer: "/elements/h2/props/text", message: "is too long" }],
      truncated: false,
    } as never);
    renderPane();
    fireEvent.click(screen.getByRole("button", { name: "Add a heading" }));
    fireEvent.click(screen.getByRole("button", { name: "Save" }));
    expect(await screen.findByText("The layout can't be saved yet:")).toBeInTheDocument();
    expect(hooks.mutations.update.mutate).not.toHaveBeenCalled();
  });

  it("3.5 names neither the command line nor MCP", () => {
    mockWidth(true);
    const { container } = renderPane();
    const text = container.textContent ?? "";
    expect(text).not.toContain("adh ");
    expect(text).not.toContain("CLI");
    expect(text).not.toContain("MCP");
  });

  it("1.4.4 has an Open Site button in its bar", () => {
    mockWidth(true);
    const open = vi.spyOn(window, "open").mockImplementation(() => null);
    renderPane();
    const bar = screen.getByRole("toolbar", { name: "Design actions" });
    fireEvent.click(within(bar).getByRole("button", { name: "Open Site" }));
    expect(open).toHaveBeenCalledWith(
      `${window.location.origin}/mikefullerton/sites/narratives-run`,
      "_blank",
      "noopener",
    );
    open.mockRestore();
  });
});
