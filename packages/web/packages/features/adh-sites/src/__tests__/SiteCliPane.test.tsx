// @vitest-environment jsdom
// SiteCliPane, the CLI topic: the `adh` commands for this site, each with a copy button and the
// site's real `-E <ecosystem> <slug>`: one `adh sites data put` per data key on the page, `adh
// sites files upload`, and `adh sites log append` only when the page shows a log (3.5(a)); the one
// line about a model doing the same through MCP (3.5(b)); Open Site in its bar (1.4.7).
import { cleanup, fireEvent, render, screen, waitFor, within } from "@testing-library/react";
import { afterEach, beforeEach, describe, expect, it, vi } from "vitest";
import type { AdhManagedSite } from "@adh-sdk/data/adh-sites";

const hooks = vi.hoisted(() => ({ site: null as AdhManagedSite | null }));

vi.mock("@adh-sdk/data/adh-sites", async (importOriginal) => {
  const actual = await importOriginal<typeof import("@adh-sdk/data/adh-sites")>();
  return {
    ...actual,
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

import { SiteCliPane, SITE_CLI_MCP_LINE } from "../SiteCliPane";
import { SitesScopeContext, type SitesScopeValue } from "../sites-scope";

const LOGGED_PAGE = {
  schemaVersion: 1,
  root: ["h", "p", "log"],
  elements: {
    h: { type: "heading", props: { text: { $data: "/headline" } } },
    p: { type: "progress-bar", props: { progress: { $data: "/progress" } } },
    log: { type: "log-stream", props: { stream: "build" } },
  },
};

const UNLOGGED_PAGE = {
  schemaVersion: 1,
  root: ["h"],
  elements: { h: { type: "heading", props: { text: { $data: "/headline" } } } },
};

function managed(document: unknown): AdhManagedSite {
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
    lifespan: { inactiveAfterMinutes: null, restartOnPush: true, archiveAfterMinutes: null },
    lastActivityAt: null,
    stateChangedAt: null,
    schedule: { inactivatesAt: null, archivesAt: null, deletesAt: null },
    createdBy: "u1",
    createdAt: null,
    updatedAt: null,
    document,
  } as AdhManagedSite;
}

function renderPane() {
  const value: SitesScopeValue = {
    ecosystemId: "eco-1",
    canManage: true,
    owner: "mikefullerton",
    siteHandle: "mikefullerton",
    workspaceSlug: "mikefullerton",
    navigate: vi.fn(),
    now: Date.now(),
  };
  return render(
    <SitesScopeContext.Provider value={value}>
      <SiteCliPane slug="narratives-run" />
    </SitesScopeContext.Provider>,
  );
}

/** The command blocks, by their ref, each with its code. */
function commandBlocks(): Map<string, HTMLElement> {
  const list = screen.getByRole("list", { name: "Commands" });
  return new Map(
    [...list.querySelectorAll<HTMLElement>("[data-command]")].map((el) => [el.getAttribute("data-command")!, el]),
  );
}

beforeEach(() => {
  hooks.site = managed(LOGGED_PAGE);
});

afterEach(cleanup);

describe("SiteCliPane", () => {
  it("3.5(a) shows one data put per data key on the page, the upload and the log append, with the real -E", () => {
    renderPane();
    expect(screen.getByText("CLI (Narratives run)")).toBeInTheDocument();
    const blocks = commandBlocks();
    expect([...blocks.keys()]).toEqual(["data:headline", "data:progress", "files:upload", "log:build"]);
    expect(blocks.get("data:headline")!).toHaveTextContent("adh sites data put -E eco-1 narratives-run headline");
    expect(blocks.get("data:progress")!).toHaveTextContent("adh sites data put -E eco-1 narratives-run progress");
    expect(blocks.get("files:upload")!).toHaveTextContent("adh sites files upload -E eco-1 narratives-run ./report.pdf");
    expect(blocks.get("log:build")!).toHaveTextContent('adh sites log append -E eco-1 narratives-run build "Started"');
  });

  it("3.5(a) gives every command its own copy button, which copies that command", async () => {
    const writeText = vi.fn(async () => undefined);
    Object.defineProperty(navigator, "clipboard", { value: { writeText }, configurable: true });
    renderPane();
    const blocks = commandBlocks();
    for (const block of blocks.values()) expect(within(block).getByRole("button", { name: "Copy code" })).toBeInTheDocument();
    fireEvent.click(within(blocks.get("files:upload")!).getByRole("button", { name: "Copy code" }));
    await waitFor(() =>
      expect(writeText).toHaveBeenCalledWith("adh sites files upload -E eco-1 narratives-run ./report.pdf"),
    );
  });

  it("3.5(a) shows no log append when the page shows no log", () => {
    hooks.site = managed(UNLOGGED_PAGE);
    renderPane();
    const blocks = commandBlocks();
    expect([...blocks.keys()]).toEqual(["data:headline", "files:upload"]);
    expect(screen.queryByText(/adh sites log append/)).toBeNull();
  });

  it("3.5(b) carries the one line about a model doing the same through MCP", () => {
    const { container } = renderPane();
    expect(screen.getByText(SITE_CLI_MCP_LINE)).toBeInTheDocument();
    expect((container.textContent ?? "").match(/MCP/g)).toHaveLength(1);
  });

  it("1.4.7 has an Open Site button in its bar", () => {
    const open = vi.spyOn(window, "open").mockImplementation(() => null);
    renderPane();
    const bar = screen.getByRole("toolbar", { name: "CLI actions" });
    fireEvent.click(within(bar).getByRole("button", { name: "Open Site" }));
    expect(open).toHaveBeenCalledWith(
      `${window.location.origin}/mikefullerton/sites/narratives-run`,
      "_blank",
      "noopener",
    );
    open.mockRestore();
  });
});
