// @vitest-environment jsdom
// Recipe: adhsdk ecosystem-config, sync-tables topic.
//
// The client is mocked at its boundary so the real react-query wiring and batch runner run. The
// client has one route family, /v1/ecosystems/{id}/sync_tables (asserted path by path in
// data's sync-tables.test.ts), so every call the editor makes on it goes through that route.
import { type ReactNode } from "react";
import { cleanup, fireEvent, render, screen, waitFor } from "@testing-library/react";
import { QueryClient, QueryClientProvider } from "@tanstack/react-query";
import { afterEach, beforeEach, describe, expect, it, vi } from "vitest";

vi.mock("next/navigation", () => ({ useRouter: () => ({ push: vi.fn() }) }));

const { get, setOverride, clearOverride } = vi.hoisted(() => ({
  get: vi.fn(),
  setOverride: vi.fn(),
  clearOverride: vi.fn(),
}));
vi.mock("@adh-sdk/data/ecosystem-config", () => ({
  syncTablesApi: { get, setOverride, clearOverride },
  schemaOf: (row: { resource: string }) => row.resource.split(".")[0] ?? "",
}));

import { SyncTablesEditor, SyncTablesPane } from "./SyncTablesPane";
import { syncTablesKey } from "./sync-tables-hooks";

const row = (resource: string, enabled: boolean, overridden = false) => ({
  resource,
  scope: "owner",
  pushMode: "generic",
  defaultEnabled: overridden ? !enabled : enabled,
  enabled,
  overridden,
});

const CATALOG = [row("content.feed", true), row("content.notes", false), row("mail.threads", false, true)];

afterEach(() => {
  cleanup();
  vi.clearAllMocks();
});

beforeEach(() => {
  get.mockResolvedValue(CATALOG);
  setOverride.mockResolvedValue(CATALOG);
  clearOverride.mockResolvedValue(CATALOG);
});

const newClient = () =>
  new QueryClient({ defaultOptions: { queries: { retry: false }, mutations: { retry: false } } });

function renderEditor(ecosystemId = "eco-1", qc: QueryClient = newClient()) {
  const wrapper = ({ children }: { children: ReactNode }) => (
    <QueryClientProvider client={qc}>{children}</QueryClientProvider>
  );
  return render(<SyncTablesEditor ecosystemId={ecosystemId} />, { wrapper });
}

const tick = async (name: string) =>
  fireEvent.click(await screen.findByRole("checkbox", { name: `Select ${name}` }));

/** Each listed row's resource and the word its Synced cell shows, in list order. */
function syncedByResource(): Record<string, string> {
  const out: Record<string, string> = {};
  for (const r of Array.from(document.querySelectorAll('[role="row"]'))) {
    const resource = r.querySelector('[data-col="resource"] .font-mono')?.textContent;
    const synced = r.querySelector('[data-col="enabled"]:not([role="columnheader"])')?.textContent;
    if (resource && synced != null) out[resource] = synced;
  }
  return out;
}

describe("SyncTablesEditor", () => {
  it("ecosystem-config-034: keeps one cached catalog per ecosystem", async () => {
    const qc = newClient();
    const otherCatalog = [row("other.only", true)];
    get.mockResolvedValueOnce(CATALOG).mockResolvedValueOnce(otherCatalog);
    const first = renderEditor("eco-1", qc);
    await screen.findByText("content.notes");
    first.unmount();
    renderEditor("eco-2", qc);
    await screen.findByText("other.only");
    expect(qc.getQueryData(syncTablesKey("eco-1"))).toEqual(CATALOG);
    expect(qc.getQueryData(syncTablesKey("eco-2"))).toEqual(otherCatalog);
    expect(syncTablesKey("eco-1")).not.toEqual(syncTablesKey("eco-2"));
  });

  it("ecosystem-config-035: saves one table at a time, halting at a failure until the user continues", async () => {
    get.mockResolvedValue([row("a.one", false), row("b.two", false), row("c.three", false)]);
    let landFirst: () => void = () => undefined;
    setOverride
      .mockImplementationOnce(() => new Promise((resolve) => (landFirst = () => resolve([]))))
      .mockRejectedValueOnce(new Error("HTTP 500"))
      .mockResolvedValueOnce([]);
    renderEditor();
    await tick("a.one");
    await tick("b.two");
    await tick("c.three");
    fireEvent.click(screen.getByRole("button", { name: "Sync" }));
    await waitFor(() => expect(setOverride).toHaveBeenCalledTimes(1));
    // The first write is still in flight, so the second has not started.
    expect(setOverride).toHaveBeenCalledTimes(1);
    landFirst();
    await waitFor(() => expect(setOverride).toHaveBeenCalledTimes(2));
    // The run is halted on the second write's failure and asks what to do.
    const cont = await screen.findByRole("button", { name: "Continue" });
    expect(setOverride).toHaveBeenCalledTimes(2);
    expect(setOverride).toHaveBeenNthCalledWith(1, "eco-1", "a.one", true);
    expect(setOverride).toHaveBeenNthCalledWith(2, "eco-1", "b.two", true);
    // The first save stays: nothing was undone.
    expect(clearOverride).not.toHaveBeenCalled();
    fireEvent.click(cont);
    await waitFor(() => expect(setOverride).toHaveBeenCalledTimes(3));
    expect(setOverride).toHaveBeenNthCalledWith(3, "eco-1", "c.three", true);
  });

  it("takes no family and reads through the ecosystem route", async () => {
    // A runtime check, since vitest does not type-check and this package's tsc excludes tests: a
    // stray `family="admin"` (as an untyped caller might still pass) changes nothing. The editor
    // reads the catalog through the ecosystem client with the ecosystem id alone.
    const stray: object = { family: "admin" };
    render(<SyncTablesEditor ecosystemId="eco-1" {...stray} />, {
      wrapper: ({ children }: { children: ReactNode }) => (
        <QueryClientProvider client={newClient()}>{children}</QueryClientProvider>
      ),
    });
    expect(await screen.findByText("content.notes")).toBeTruthy();
    expect(get).toHaveBeenCalledTimes(1);
    expect(get).toHaveBeenCalledWith("eco-1");
    expect(get.mock.calls[0]).toEqual(["eco-1"]);
  });

  it("Sync on the selection writes enabled true through the ecosystem route", async () => {
    const after = [row("content.feed", true), row("content.notes", true, true), row("mail.threads", false, true)];
    get.mockResolvedValueOnce(CATALOG).mockResolvedValue(after);
    setOverride.mockResolvedValueOnce(after);
    renderEditor();
    await tick("content.notes");
    fireEvent.click(screen.getByRole("button", { name: "Sync" }));
    await waitFor(() => expect(setOverride).toHaveBeenCalledTimes(1));
    expect(setOverride).toHaveBeenCalledWith("eco-1", "content.notes", true);
    await waitFor(() => expect(syncedByResource()["content.notes"]).toBe("synced"));
  });

  it("Don't sync on the selection writes enabled false through the ecosystem route", async () => {
    const after = [row("content.feed", false, true), row("content.notes", false), row("mail.threads", false, true)];
    get.mockResolvedValueOnce(CATALOG).mockResolvedValue(after);
    setOverride.mockResolvedValueOnce(after);
    renderEditor();
    await tick("content.feed");
    fireEvent.click(screen.getByRole("button", { name: "Don't sync" }));
    await waitFor(() => expect(setOverride).toHaveBeenCalledTimes(1));
    expect(setOverride).toHaveBeenCalledWith("eco-1", "content.feed", false);
    await waitFor(() => expect(syncedByResource()["content.feed"]).toBe("not synced"));
  });

  it("a catalog with nothing synced shows every row not synced", async () => {
    get.mockResolvedValue([row("content.feed", false), row("content.notes", false), row("mail.threads", false)]);
    renderEditor();
    await screen.findByText("mail.threads");
    expect(syncedByResource()).toEqual({
      "content.feed": "not synced",
      "content.notes": "not synced",
      "mail.threads": "not synced",
    });
  });

  it("a catalog with several synced tables shows each of them synced", async () => {
    get.mockResolvedValue([
      row("content.feed", true),
      row("content.notes", true, true),
      row("mail.threads", false),
      row("persona_memory.links", true),
    ]);
    renderEditor();
    await screen.findByText("persona_memory.links");
    expect(syncedByResource()).toEqual({
      "content.feed": "synced",
      "content.notes": "synced",
      "mail.threads": "not synced",
      "persona_memory.links": "synced",
    });
  });

  it("a refused write is reported and the row keeps the server's state", async () => {
    setOverride.mockRejectedValueOnce(new Error("HTTP 403 Forbidden"));
    renderEditor();
    await tick("content.notes");
    fireEvent.click(screen.getByRole("button", { name: "Sync" }));
    await waitFor(() => expect(setOverride).toHaveBeenCalledTimes(1));
    expect(setOverride).toHaveBeenCalledWith("eco-1", "content.notes", true);
    // The run halts on the refusal and says why.
    // ProgressModal names the error twice (the halted run and its failed row), so find all.
    expect((await screen.findAllByText("HTTP 403 Forbidden")).length).toBeGreaterThan(0);
    expect(screen.getByRole("button", { name: "Continue" })).toBeTruthy();
    // Nothing was reseeded from the refused write: the row still shows what the server holds.
    await waitFor(() => expect(syncedByResource()["content.notes"]).toBe("not synced"));
  });

  it("ecosystem-config-029: Sync writes only the selected rows not already synced", async () => {
    renderEditor();
    await tick("content.feed");
    await tick("content.notes");
    fireEvent.click(screen.getByRole("button", { name: "Sync" }));
    await waitFor(() => expect(setOverride).toHaveBeenCalledTimes(1));
    expect(setOverride).toHaveBeenCalledWith("eco-1", "content.notes", true);
  });

  it("Reset to default clears only overridden rows, and is dead without one", async () => {
    renderEditor();
    await tick("content.feed");
    const reset = screen.getByRole("button", { name: "Reset to default" }) as HTMLButtonElement;
    expect(reset.disabled).toBe(true);
    await tick("mail.threads");
    expect(reset.disabled).toBe(false);
    fireEvent.click(reset);
    await waitFor(() => expect(clearOverride).toHaveBeenCalledTimes(1));
    expect(clearOverride).toHaveBeenCalledWith("eco-1", "mail.threads");
  });

  it("a failed load shows the error, not the empty state", async () => {
    get.mockRejectedValue(new Error("HTTP 403 Forbidden"));
    renderEditor();
    expect(await screen.findByText("Couldn't load sync tables")).toBeTruthy();
    expect(screen.queryByText("No catalog tables.")).toBeNull();
  });
});

describe("SyncTablesPane", () => {
  it("says no product is selected, and reads nothing, without an ecosystem", () => {
    render(<SyncTablesPane />);
    expect(screen.getByText("No product selected.")).toBeTruthy();
    expect(get).not.toHaveBeenCalled();
  });
});
