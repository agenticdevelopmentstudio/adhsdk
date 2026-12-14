// @vitest-environment jsdom
// SiteDataPane: the Data topic. Its table of data keys and log streams with the footer, the empty
// state and a failed read, View on a key (its value as text) and on a log stream (its lines),
// Copy push command for each kind (the page's own commands; off for a key the page does not
// read), and Clear… held on a log stream and on a site that is not
// active, then clearing only after the confirm. Open Site opens the site's public address in a new
// tab (case 1.4.5) and is held while the address is not known (1.4.11). The site hook and the mutations are mocked; the
// reads go through a real query client over mocked fetchers.
import { cleanup, fireEvent, render, screen, waitFor, within } from "@testing-library/react";
import { afterEach, beforeEach, describe, expect, it, vi } from "vitest";
import { QueryClient } from "@tanstack/react-query";
import type {
  AdhManagedSite,
  AdhSiteDataResponse,
  AdhSiteLogLine,
  AdhSiteLogStream,
} from "@adh-sdk/data/adh-sites";

const hooks = vi.hoisted(() => {
  const mutation = () => ({
    mutate: vi.fn(),
    mutateAsync: vi.fn(),
    reset: vi.fn(),
    isPending: false,
    error: null as Error | null,
  });
  return {
    mutations: { clearData: mutation() },
    site: { current: null as AdhManagedSite | null },
    fetchSiteData: vi.fn(),
    fetchSiteLogStreams: vi.fn(),
    fetchSiteLogLines: vi.fn(),
    client: { current: null as unknown },
  };
});

vi.mock("@adh-sdk/data/adh-sites", async (importOriginal) => {
  const actual = await importOriginal<typeof import("@adh-sdk/data/adh-sites")>();
  return {
    ...actual,
    useAdhSiteMutations: () => hooks.mutations,
    useManagedSite: () => ({
      data: hooks.site.current ?? undefined,
      isError: false,
      error: null,
      isPending: hooks.site.current === null,
      refetch: vi.fn(),
    }),
    fetchSiteData: hooks.fetchSiteData,
    fetchSiteLogStreams: hooks.fetchSiteLogStreams,
    fetchSiteLogLines: hooks.fetchSiteLogLines,
  };
});

vi.mock("@adh-sdk/data/query", async (importOriginal) => {
  const actual = await importOriginal<typeof import("@adh-sdk/data/query")>();
  return { ...actual, useToolkitQueryClient: () => hooks.client.current };
});

import { SiteDataPane } from "../SiteDataPane";
import { SitesScopeContext, type SitesScopeValue } from "../sites-scope";

function managed(over: Partial<AdhManagedSite> = {}): AdhManagedSite {
  return {
    id: "s1",
    ecosystemId: "eco-1",
    owner: { kind: "customer", id: "c1" },
    address: { ecosystem: "mikefullerton", site: "narratives-run", path: "/mikefullerton/sites/narratives-run" },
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
    lastActivityAt: null,
    stateChangedAt: null,
    schedule: { inactivatesAt: null, archivesAt: null, deletesAt: null },
    createdBy: "u1",
    createdAt: null,
    updatedAt: null,
    document: PAGE,
    ...over,
  };
}

/** A page that reads `status` and shows the `build` log; it reads no `extra`. */
const PAGE = {
  schemaVersion: 1,
  root: ["phase", "log"],
  elements: {
    phase: { type: "badge", props: { text: { $data: "/status/phase" } } },
    log: { type: "log-stream", props: { stream: "build" } },
  },
};

const DATA: AdhSiteDataResponse = {
  data: { status: { phase: "running", step: 3 }, extra: 1 },
  documents: [
    { key: "status", format: "json", revision: 2, bytes: 2048, updatedAt: null },
    { key: "extra", format: "json", revision: 1, bytes: 1, updatedAt: null },
  ],
};

const STREAMS: AdhSiteLogStream[] = [{ stream: "build", lastSeq: 2, updatedAt: null }];

const LINES: AdhSiteLogLine[] = [
  { seq: 1, kind: "start", text: "Build started", at: null },
  { seq: 2, kind: "ok", text: "Build finished", at: null },
];

function renderPane(siteHandle: string | undefined = "mikefullerton") {
  const value: SitesScopeValue = {
    ecosystemId: "eco-1",
    canManage: true,
    owner: "mikefullerton",
    siteHandle,
    workspaceSlug: "mikefullerton",
    navigate: vi.fn(),
    now: Date.parse("2026-12-01T12:00:00Z"),
  };
  return render(
    <SitesScopeContext.Provider value={value}>
      <SiteDataPane slug="narratives-run" />
    </SitesScopeContext.Provider>,
  );
}

const button = (name: string) => screen.getByRole("button", { name }) as HTMLButtonElement;
const select = (name: string) => fireEvent.click(screen.getByRole("checkbox", { name: `Select ${name}` }));

/** The pane once its reads have landed. */
async function renderLoaded() {
  renderPane();
  await screen.findByRole("checkbox", { name: "Select status" });
}

const writeText = vi.fn(async () => undefined);

beforeEach(() => {
  hooks.client.current = new QueryClient({ defaultOptions: { queries: { retry: false } } });
  hooks.site.current = managed();
  hooks.fetchSiteData.mockReset().mockResolvedValue(DATA);
  hooks.fetchSiteLogStreams.mockReset().mockResolvedValue(STREAMS);
  hooks.fetchSiteLogLines.mockReset().mockResolvedValue(LINES);
  for (const m of Object.values(hooks.mutations)) {
    m.mutate.mockReset();
    m.reset.mockReset();
    m.isPending = false;
    m.error = null;
  }
  writeText.mockClear();
  Object.defineProperty(navigator, "clipboard", { value: { writeText }, configurable: true });
});
afterEach(cleanup);

describe("SiteDataPane", () => {
  it("titles the topic and lists each data key and log stream, with the footer", async () => {
    await renderLoaded();
    expect(screen.getByRole("heading", { name: "Data (Narratives run)" })).toBeTruthy();
    expect(screen.getByText("status")).toBeTruthy();
    expect(screen.getAllByText("json")).toHaveLength(2);
    expect(screen.getByText("log: build")).toBeTruthy();
    expect(screen.getByText("2 lines")).toBeTruthy();
    expect(screen.getByText(/3 keys and logs/)).toBeTruthy();
    // The reads are the manager's, for this site.
    expect(hooks.fetchSiteData).toHaveBeenCalledWith({ kind: "manager", ecosystemId: "eco-1", slug: "narratives-run" });
  });

  it("says so when nothing has been pushed", async () => {
    hooks.fetchSiteData.mockResolvedValue({ data: {}, documents: [] });
    hooks.fetchSiteLogStreams.mockResolvedValue([]);
    renderPane();
    expect(await screen.findByText("No data yet")).toBeTruthy();
    expect(screen.getByText("Nothing has been pushed to this site.")).toBeTruthy();
  });

  it("shows a failed read with Try again", async () => {
    hooks.fetchSiteData.mockRejectedValue(new Error("Internal server error"));
    renderPane();
    expect(await screen.findByText("Couldn't load this site's data")).toBeTruthy();
    expect(screen.getByText("Internal server error")).toBeTruthy();
    hooks.fetchSiteData.mockResolvedValue(DATA);
    fireEvent.click(button("Try again"));
    expect(await screen.findByText("status")).toBeTruthy();
  });

  it("holds View, Copy push command and Clear… until a row is selected", async () => {
    await renderLoaded();
    expect(button("View").disabled).toBe(true);
    expect(button("Copy push command").disabled).toBe(true);
    expect(button("Clear…").disabled).toBe(true);
    select("status");
    expect(button("View").disabled).toBe(false);
    expect(button("Copy push command").disabled).toBe(false);
    expect(button("Clear…").disabled).toBe(false);
  });

  it("View shows a key's value as text", async () => {
    await renderLoaded();
    select("status");
    fireEvent.click(button("View"));
    const dialog = screen.getByRole("dialog");
    expect(within(dialog).getByText("status")).toBeTruthy();
    expect(dialog.querySelector("pre")!.textContent).toBe(JSON.stringify(DATA.data.status, null, 2));
  });

  it("View on a log stream reads and shows its lines", async () => {
    await renderLoaded();
    select("log: build");
    fireEvent.click(button("View"));
    const dialog = screen.getByRole("dialog");
    await waitFor(() => expect(dialog.querySelector("pre")!.textContent).toBe("Build started\nBuild finished"));
    expect(hooks.fetchSiteLogLines).toHaveBeenCalledWith(
      { kind: "manager", ecosystemId: "eco-1", slug: "narratives-run" },
      "build",
    );
  });

  it("copies a log stream's append command", async () => {
    await renderLoaded();
    select("log: build");
    fireEvent.click(button("Copy push command"));
    await waitFor(() => expect(writeText).toHaveBeenCalledTimes(1));
    expect(writeText.mock.calls[0]![0]).toBe('adh sites log append -E eco-1 narratives-run build "Started"');
  });

  it("copies a key's push command", async () => {
    await renderLoaded();
    select("status");
    fireEvent.click(button("Copy push command"));
    await waitFor(() => expect(writeText).toHaveBeenCalledTimes(1));
    // The page's own part for the key: a placeholder shaped by what it binds, never the value held.
    expect(writeText.mock.calls[0]![0]).toBe(
      `adh sites data put -E eco-1 narratives-run status '{"phase":"<text>"}'`,
    );
  });

  it("holds Copy push command on a key the page does not read, and says why", async () => {
    await renderLoaded();
    select("extra");
    expect(button("Copy push command").disabled).toBe(true);
    expect(screen.getByTitle("The page does not read this key")).toBeTruthy();
  });

  it("holds Copy push command with no reason while the frame is the list's row, which has no page", async () => {
    // The list's row carries no document: the page's parts are not known yet, not none.
    hooks.site.current = managed({ document: undefined });
    await renderLoaded();
    select("status");
    expect(button("Copy push command").disabled).toBe(true);
    expect(screen.queryByTitle("The page does not read this key")).toBeNull();
  });

  it("holds Clear… on a log stream, which can't be cleared", async () => {
    await renderLoaded();
    select("log: build");
    expect(button("Clear…").disabled).toBe(true);
    expect(screen.getByTitle("A log stream can't be cleared")).toBeTruthy();
  });

  it("holds Clear… on a site that is not active", async () => {
    hooks.site.current = managed({ state: "inactive" });
    await renderLoaded();
    select("status");
    expect(button("Clear…").disabled).toBe(true);
    expect(screen.getByTitle("Activate the site to clear its data")).toBeTruthy();
  });

  it("clears a key only after the confirm", async () => {
    await renderLoaded();
    select("status");
    fireEvent.click(button("Clear…"));
    expect(hooks.mutations.clearData.mutate).not.toHaveBeenCalled();
    const dialog = screen.getByRole("dialog");
    expect(within(dialog).getByText("Clear status?")).toBeTruthy();
    fireEvent.click(within(dialog).getByRole("button", { name: "Clear" }));
    expect(hooks.mutations.clearData.mutate).toHaveBeenCalledWith(
      { slug: "narratives-run", key: "status" },
      expect.anything(),
    );
  });

  it("cancelling the confirm clears nothing", async () => {
    await renderLoaded();
    select("status");
    fireEvent.click(button("Clear…"));
    fireEvent.click(within(screen.getByRole("dialog")).getByRole("button", { name: "Cancel" }));
    expect(hooks.mutations.clearData.mutate).not.toHaveBeenCalled();
    expect(screen.queryByRole("dialog")).toBeNull();
  });

  it("1.4.5 1.4.13 has an Open Site button that opens the site's address in a new tab", () => {
    const open = vi.spyOn(window, "open").mockReturnValue(null);
    renderPane();
    const openSite = button("Open Site");
    expect(openSite.disabled).toBe(false);
    fireEvent.click(openSite);
    expect(open).toHaveBeenCalledWith(
      `${window.location.origin}/mikefullerton/sites/narratives-run`,
      "_blank",
      "noopener",
    );
    open.mockRestore();
  });

  it("1.4.5 1.4.13 keeps Open Site enabled with no row selected (it is the site's, not a row's)", () => {
    renderPane();
    expect(button("Open Site").disabled).toBe(false);
  });

  it("1.4.11 1.4.14 holds Open Site while the site's address is not known, and opens nothing", () => {
    hooks.site.current = managed({ address: null });
    const open = vi.spyOn(window, "open").mockReturnValue(null);
    renderPane(undefined);
    const openSite = button("Open Site");
    expect(openSite.disabled).toBe(true);
    fireEvent.click(openSite);
    expect(open).not.toHaveBeenCalled();
    open.mockRestore();
  });
});
