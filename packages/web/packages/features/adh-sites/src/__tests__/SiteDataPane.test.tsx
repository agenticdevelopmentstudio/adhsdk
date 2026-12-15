// @vitest-environment jsdom
// SiteDataPane: the Data topic. A row for each element on the page that holds content, with Edit
// (3.4 a); Edit writing a bound prop's data key with no layout save (3.4 b) and an unbound prop
// into the layout (3.4 c); the editor each value shape gets (3.4 d); a structured value refused
// while it is not JSON or does not fit its element (3.4 e); log streams with View and no Edit
// (3.4 f); no row for an element with no content (3.4 g); a key no element reads, with View and
// Clear… after a confirm on an active site only (3.4 h); and no push command or tool names
// anywhere (3.5 f). Also the title and footer, the empty state, a failed read, and Open Site
// (1.4.5, 1.4.11). The site hook and the mutations are mocked; the reads go through a real query
// client over mocked fetchers.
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
    mutations: { clearData: mutation(), putData: mutation(), update: mutation() },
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

/**
 * A page with a content element of each shape the topic edits, three elements with no content (a
 * divider with no label, columns and an accordion) and a log stream. It reads `status`, `progress`
 * and `notes`; it reads no `extra`.
 */
const PAGE = {
  schemaVersion: 1,
  root: [
    "heading-1",
    "badge-1",
    "progress-bar-1",
    "list-1",
    "table-1",
    "markdown-1",
    "divider-1",
    "columns-1",
    "accordion-1",
    "log-stream-1",
  ],
  elements: {
    "heading-1": { type: "heading", props: { text: "Overview", level: 2 } },
    "badge-1": { type: "badge", props: { text: { $data: "/status/phase" } } },
    "progress-bar-1": { type: "progress-bar", props: { progress: { $data: "/progress" }, label: "documents" } },
    "list-1": { type: "list", props: { items: ["Plan", "Build"] } },
    "table-1": {
      type: "table",
      props: { columns: [{ key: "name", label: "Name" }], rows: [{ name: "alpha" }] },
    },
    "markdown-1": { type: "markdown", props: { content: { $data: "/notes" } } },
    "divider-1": { type: "divider", props: {} },
    "columns-1": { type: "columns", props: { split: "equal" }, children: [] },
    "accordion-1": { type: "accordion", props: { openFirst: true }, children: [] },
    "log-stream-1": { type: "log-stream", props: { stream: "build" } },
  },
};

/** An element of the saved document, as the layout save hands it over. */
type SavedPatch = { slug: string; patch: { document: { root: string[]; elements: Record<string, { type: string; props: Record<string, unknown> }> } } };

function savedPatch(): SavedPatch {
  return hooks.mutations.update.mutateAsync.mock.calls[0]![0] as SavedPatch;
}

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

const DATA: AdhSiteDataResponse = {
  data: {
    status: { phase: "running", step: 3 },
    progress: { done: 3, total: 9 },
    notes: "# Notes",
    extra: { n: 1 },
  },
  documents: [
    { key: "status", format: "json", revision: 2, bytes: 2048, updatedAt: null },
    { key: "progress", format: "json", revision: 1, bytes: 20, updatedAt: null },
    { key: "notes", format: "markdown", revision: 1, bytes: 7, updatedAt: null },
    { key: "extra", format: "json", revision: 1, bytes: 7, updatedAt: null },
  ],
};

const STREAMS: AdhSiteLogStream[] = [{ stream: "build", lastSeq: 2, updatedAt: null }];

const LINES: AdhSiteLogLine[] = [
  { seq: 1, kind: "start", text: "Build started", at: null },
  { seq: 2, kind: "ok", text: "Build finished", at: null },
];

function renderPane(siteHandle: string | null = "mikefullerton") {
  const value: SitesScopeValue = {
    ecosystemId: "eco-1",
    canManage: true,
    owner: "mikefullerton",
    siteHandle: siteHandle ?? undefined,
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

/** The pane once its reads have landed. */
async function renderLoaded() {
  renderPane();
  await screen.findByRole("button", { name: "Edit Heading (heading-1)" });
}

/** Opens an element's Edit dialog. */
function openEdit(name: string): HTMLElement {
  fireEvent.click(button(`Edit ${name}`));
  return screen.getByRole("dialog");
}

const save = (dialog: HTMLElement) => within(dialog).getByRole("button", { name: "Save" }) as HTMLButtonElement;

beforeEach(() => {
  hooks.client.current = new QueryClient({ defaultOptions: { queries: { retry: false } } });
  hooks.site.current = managed();
  hooks.fetchSiteData.mockReset().mockResolvedValue(DATA);
  hooks.fetchSiteLogStreams.mockReset().mockResolvedValue(STREAMS);
  hooks.fetchSiteLogLines.mockReset().mockResolvedValue(LINES);
  for (const m of Object.values(hooks.mutations)) {
    m.mutate.mockReset();
    m.mutateAsync.mockReset().mockResolvedValue(undefined);
    m.reset.mockReset();
    m.isPending = false;
    m.error = null;
  }
});
afterEach(cleanup);

describe("SiteDataPane", () => {
  it("titles the topic and counts its rows in the footer", async () => {
    await renderLoaded();
    expect(screen.getByRole("heading", { name: "Data (Narratives run)" })).toBeTruthy();
    // Six content elements, one key no element reads, one log stream.
    expect(screen.getByText(/8 entries/)).toBeTruthy();
    // The reads are the manager's, for this site.
    expect(hooks.fetchSiteData).toHaveBeenCalledWith({ kind: "manager", ecosystemId: "eco-1", slug: "narratives-run" });
  });

  it("3.4(a) lists a row naming each content element, with Edit", async () => {
    await renderLoaded();
    for (const [name, id] of [
      ["Heading", "heading-1"],
      ["Badge", "badge-1"],
      ["Progress bar", "progress-bar-1"],
      ["List", "list-1"],
      ["Table", "table-1"],
      ["Markdown", "markdown-1"],
    ] as const) {
      expect(screen.getByText(name)).toBeTruthy();
      expect(screen.getByText(id)).toBeTruthy();
      expect(button(`Edit ${name} (${id})`).disabled).toBe(false);
    }
    // Where each saves: its data key, or the page's layout.
    expect(screen.getAllByText("Page layout")).toHaveLength(3);
  });

  it("3.4(b) Edit on a bound prop puts the key's value, the sub-path set inside it, with no layout save", async () => {
    await renderLoaded();
    const dialog = openEdit("Badge (badge-1)");
    const field = within(dialog).getByLabelText("Text") as HTMLInputElement;
    expect(field.value).toBe("running");
    fireEvent.change(field, { target: { value: "done" } });
    fireEvent.click(save(dialog));
    await waitFor(() =>
      expect(hooks.mutations.putData.mutateAsync).toHaveBeenCalledWith({
        slug: "narratives-run",
        key: "status",
        value: { phase: "done", step: 3 },
      }),
    );
    expect(hooks.mutations.update.mutateAsync).not.toHaveBeenCalled();
    await waitFor(() => expect(screen.queryByRole("dialog")).toBeNull());
  });

  it("3.4(b) Edit on a Markdown text bound to a whole key puts it as markdown", async () => {
    await renderLoaded();
    const dialog = openEdit("Markdown (markdown-1)");
    const field = within(dialog).getByLabelText("Content") as HTMLTextAreaElement;
    expect(field.value).toBe("# Notes");
    fireEvent.change(field, { target: { value: "# New notes" } });
    fireEvent.click(save(dialog));
    await waitFor(() =>
      expect(hooks.mutations.putData.mutateAsync).toHaveBeenCalledWith({
        slug: "narratives-run",
        key: "notes",
        value: "# New notes",
        format: "markdown",
      }),
    );
    expect(hooks.mutations.update.mutateAsync).not.toHaveBeenCalled();
  });

  it("3.4(c) Edit on a prop with no data key writes it into the layout and saves the site", async () => {
    await renderLoaded();
    const dialog = openEdit("Heading (heading-1)");
    const field = within(dialog).getByLabelText("Text") as HTMLInputElement;
    expect(field.value).toBe("Overview");
    fireEvent.change(field, { target: { value: "Summary" } });
    fireEvent.click(save(dialog));
    await waitFor(() => expect(hooks.mutations.update.mutateAsync).toHaveBeenCalledTimes(1));
    const { slug, patch } = savedPatch();
    expect(slug).toBe("narratives-run");
    expect(patch.document.elements["heading-1"]).toEqual({ type: "heading", props: { text: "Summary", level: 2 } });
    // Everything else on the page is as it was.
    expect(patch.document.root).toEqual(PAGE.root);
    expect(patch.document.elements["badge-1"]).toEqual(PAGE.elements["badge-1"]);
    expect(hooks.mutations.putData.mutateAsync).not.toHaveBeenCalled();
  });

  it("3.4(c) shows a failed layout save in the dialog and keeps it open", async () => {
    hooks.mutations.update.mutateAsync.mockRejectedValue(new Error("The layout was refused"));
    await renderLoaded();
    const dialog = openEdit("Heading (heading-1)");
    fireEvent.change(within(dialog).getByLabelText("Text"), { target: { value: "Summary" } });
    fireEvent.click(save(dialog));
    expect(await within(dialog).findByText("The layout was refused")).toBeTruthy();
    expect(screen.getByRole("dialog")).toBeTruthy();
  });

  it("3.4(d) edits text in a text field and long text in a text area", async () => {
    await renderLoaded();
    let dialog = openEdit("Heading (heading-1)");
    expect(within(dialog).getByLabelText("Text").tagName).toBe("INPUT");
    fireEvent.click(within(dialog).getByRole("button", { name: "Cancel" }));
    await waitFor(() => expect(screen.queryByRole("dialog")).toBeNull());
    dialog = openEdit("Markdown (markdown-1)");
    expect(within(dialog).getByLabelText("Content").tagName).toBe("TEXTAREA");
  });

  it("3.4(d) edits a list of strings as rows that can be added and removed", async () => {
    await renderLoaded();
    const dialog = openEdit("List (list-1)");
    expect((within(dialog).getByLabelText("Items 1") as HTMLInputElement).value).toBe("Plan");
    expect((within(dialog).getByLabelText("Items 2") as HTMLInputElement).value).toBe("Build");
    fireEvent.click(within(dialog).getByRole("button", { name: "Add item" }));
    fireEvent.change(within(dialog).getByLabelText("Items 3"), { target: { value: "Ship" } });
    fireEvent.click(within(dialog).getByRole("button", { name: "Remove items 1" }));
    expect(within(dialog).queryByLabelText("Items 3")).toBeNull();
    fireEvent.click(save(dialog));
    await waitFor(() => expect(hooks.mutations.update.mutateAsync).toHaveBeenCalledTimes(1));
    expect(savedPatch().patch.document.elements["list-1"]!.props.items).toEqual(["Build", "Ship"]);
  });

  it("3.4(d) edits a progress bar's done and total in number fields", async () => {
    await renderLoaded();
    const dialog = openEdit("Progress bar (progress-bar-1)");
    const done = within(dialog).getByLabelText("Done") as HTMLInputElement;
    const total = within(dialog).getByLabelText("Total") as HTMLInputElement;
    expect(done.type).toBe("number");
    expect(total.type).toBe("number");
    expect(done.value).toBe("3");
    expect(total.value).toBe("9");
    fireEvent.change(done, { target: { value: "4" } });
    fireEvent.click(save(dialog));
    await waitFor(() =>
      expect(hooks.mutations.putData.mutateAsync).toHaveBeenCalledWith({
        slug: "narratives-run",
        key: "progress",
        value: { done: 4, total: 9 },
      }),
    );
  });

  it("3.4(e) edits a table's rows as JSON, refused while it isn't JSON or doesn't fit, with Save held", async () => {
    await renderLoaded();
    const dialog = openEdit("Table (table-1)");
    const rows = within(dialog).getByLabelText("Rows") as HTMLTextAreaElement;
    expect(rows.tagName).toBe("TEXTAREA");
    expect(JSON.parse(rows.value)).toEqual([{ name: "alpha" }]);
    expect(save(dialog).disabled).toBe(true);

    fireEvent.change(rows, { target: { value: "[{" } });
    expect(within(dialog).getByText("This isn't valid JSON.")).toBeTruthy();
    expect(save(dialog).disabled).toBe(true);

    fireEvent.change(rows, { target: { value: '{"name": "alpha"}' } });
    expect(within(dialog).getByText("This doesn't fit a Table: rows must be a list.")).toBeTruthy();
    expect(save(dialog).disabled).toBe(true);

    fireEvent.change(rows, { target: { value: '[{"name": "beta"}]' } });
    expect(within(dialog).queryByRole("alert")).toBeNull();
    expect(save(dialog).disabled).toBe(false);
    fireEvent.click(save(dialog));
    await waitFor(() => expect(hooks.mutations.update.mutateAsync).toHaveBeenCalledTimes(1));
    expect(savedPatch().patch.document.elements["table-1"]!.props.rows).toEqual([{ name: "beta" }]);
  });

  it("3.4(f) a log stream row keeps View, which shows its lines, and has no Edit", async () => {
    await renderLoaded();
    expect(screen.getByText("log: build")).toBeTruthy();
    expect(screen.getByText("2 lines")).toBeTruthy();
    expect(screen.queryByRole("button", { name: /^Edit .*build/ })).toBeNull();
    expect(screen.queryByRole("button", { name: /^Edit Log stream/ })).toBeNull();
    fireEvent.click(button("View log: build"));
    const dialog = screen.getByRole("dialog");
    await waitFor(() => expect(dialog.querySelector("pre")!.textContent).toBe("Build started\nBuild finished"));
    expect(hooks.fetchSiteLogLines).toHaveBeenCalledWith(
      { kind: "manager", ecosystemId: "eco-1", slug: "narratives-run" },
      "build",
    );
  });

  it("3.4(g) has no row for an element with no content: a divider with no label, columns, an accordion", async () => {
    await renderLoaded();
    for (const id of ["divider-1", "columns-1", "accordion-1", "log-stream-1"]) {
      expect(screen.queryByText(id)).toBeNull();
    }
    expect(screen.queryByRole("button", { name: /^Edit (Divider|Columns|Accordion)/ })).toBeNull();
  });

  it("3.4(h) lists a data key no element reads, with View showing its value", async () => {
    await renderLoaded();
    expect(screen.getByText("extra")).toBeTruthy();
    // A key an element reads is edited through its element, not listed again.
    expect(screen.queryByRole("button", { name: "View status" })).toBeNull();
    fireEvent.click(button("View extra"));
    const dialog = screen.getByRole("dialog");
    expect(dialog.querySelector("pre")!.textContent).toBe(JSON.stringify(DATA.data.extra, null, 2));
  });

  it("3.4(h) clears an unread key only after the confirm", async () => {
    await renderLoaded();
    fireEvent.click(button("Clear extra…"));
    expect(hooks.mutations.clearData.mutate).not.toHaveBeenCalled();
    const dialog = screen.getByRole("dialog");
    expect(within(dialog).getByText("Clear extra?")).toBeTruthy();
    fireEvent.click(within(dialog).getByRole("button", { name: "Clear" }));
    expect(hooks.mutations.clearData.mutate).toHaveBeenCalledWith(
      { slug: "narratives-run", key: "extra" },
      expect.anything(),
    );
  });

  it("3.4(h) cancelling the confirm clears nothing", async () => {
    await renderLoaded();
    fireEvent.click(button("Clear extra…"));
    fireEvent.click(within(screen.getByRole("dialog")).getByRole("button", { name: "Cancel" }));
    expect(hooks.mutations.clearData.mutate).not.toHaveBeenCalled();
    expect(screen.queryByRole("dialog")).toBeNull();
  });

  it("3.4(h) holds Clear… on a site that is not active, and says why", async () => {
    hooks.site.current = managed({ state: "inactive" });
    await renderLoaded();
    expect(button("Clear extra…").disabled).toBe(true);
    expect(screen.getByTitle("Activate the site to clear its data")).toBeTruthy();
  });

  it("phase6-review/U4 holds Save on a site that is not active when the edit writes a data key, and says why", async () => {
    hooks.site.current = managed({ state: "inactive" });
    await renderLoaded();
    const dialog = openEdit("Badge (badge-1)");
    fireEvent.change(within(dialog).getByLabelText("Text"), { target: { value: "done" } });
    expect(save(dialog).disabled).toBe(true);
    expect(within(dialog).getByText("Activate the site to change its data")).toBeTruthy();
    fireEvent.click(save(dialog));
    expect(hooks.mutations.putData.mutateAsync).not.toHaveBeenCalled();
  });

  it("phase6-review4 holds Save when the binding steps into a list by a name, and says why", async () => {
    hooks.fetchSiteData.mockResolvedValue({ ...DATA, data: { ...DATA.data, status: ["running"] } });
    await renderLoaded();
    const dialog = openEdit("Badge (badge-1)");
    fireEvent.change(within(dialog).getByLabelText("Text"), { target: { value: "done" } });
    expect(save(dialog).disabled).toBe(true);
    expect(within(dialog).getByText(/can't be written/)).toBeTruthy();
    fireEvent.click(save(dialog));
    expect(hooks.mutations.putData.mutateAsync).not.toHaveBeenCalled();
  });

  it("phase6-review/U4 still saves a layout-only edit on a site that is not active", async () => {
    hooks.site.current = managed({ state: "inactive" });
    await renderLoaded();
    const dialog = openEdit("Heading (heading-1)");
    fireEvent.change(within(dialog).getByLabelText("Text"), { target: { value: "Summary" } });
    expect(save(dialog).disabled).toBe(false);
    expect(within(dialog).queryByText("Activate the site to change its data")).toBeNull();
    fireEvent.click(save(dialog));
    await waitFor(() => expect(hooks.mutations.update.mutateAsync).toHaveBeenCalledTimes(1));
    expect(hooks.mutations.putData.mutateAsync).not.toHaveBeenCalled();
  });

  it("3.4(h) lists every key while the frame is the list's row, which has no page", async () => {
    hooks.site.current = managed({ document: undefined });
    renderPane();
    expect(await screen.findByRole("button", { name: "View status" })).toBeTruthy();
    expect(screen.queryByRole("button", { name: /^Edit / })).toBeNull();
  });

  it("3.5(f) has no Copy push command, and says nothing of adh, the CLI or MCP", async () => {
    await renderLoaded();
    expect(screen.queryByRole("button", { name: /push command/i })).toBeNull();
    const check = () => {
      const text = document.body.textContent ?? "";
      expect(text).not.toContain("adh ");
      expect(text).not.toContain("CLI");
      expect(text).not.toContain("MCP");
    };
    check();
    // Nor in an Edit dialog, for a data key or for the layout.
    openEdit("Badge (badge-1)");
    check();
    fireEvent.click(within(screen.getByRole("dialog")).getByRole("button", { name: "Cancel" }));
    await waitFor(() => expect(screen.queryByRole("dialog")).toBeNull());
    openEdit("Heading (heading-1)");
    check();
  });

  it("says so when the page holds no content and nothing has been pushed", async () => {
    hooks.site.current = managed({
      document: { schemaVersion: 1, root: ["divider-1"], elements: { "divider-1": { type: "divider", props: {} } } },
    });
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
    expect(await screen.findByText("extra")).toBeTruthy();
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

  it("1.4.11 1.4.14 holds Open Site while the site's address is not known, and opens nothing", () => {
    hooks.site.current = managed({ address: null });
    const open = vi.spyOn(window, "open").mockReturnValue(null);
    renderPane(null);
    const openSite = button("Open Site");
    expect(openSite.disabled).toBe(true);
    fireEvent.click(openSite);
    expect(open).not.toHaveBeenCalled();
    open.mockRestore();
  });
});
