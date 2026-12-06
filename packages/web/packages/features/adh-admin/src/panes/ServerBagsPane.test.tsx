// @vitest-environment jsdom
// The admin Server Bags list, mounted once per workspace: `store="system"` (Admin Configuration) is
// the global `system.server_bag`, `store="hub"` (Hub Configuration) the hub ecosystem's own bags.
// They are two tables behind two reads, so every test here holds one store to its own route and
// away from the other's.
// Only the network is replaced: the system route (`@adh-sdk/auth/client`) and the hub ecosystem's bag
// client (`@adh-sdk/data/ecosystem-config`).
import { afterEach, beforeEach, describe, expect, it, vi } from "vitest";
import { QueryClient, QueryClientProvider } from "@tanstack/react-query";
import { cleanup, fireEvent, render, renderHook, screen, waitFor, within } from "@testing-library/react";
import type { ReactNode } from "react";

const { authedJson, authedRequest, listAllV1 } = vi.hoisted(() => ({
  authedJson: vi.fn(),
  authedRequest: vi.fn(),
  listAllV1: vi.fn(),
}));
vi.mock("@adh-sdk/auth/client", async (importOriginal) => ({
  ...(await importOriginal<typeof import("@adh-sdk/auth/client")>()),
  authedJson,
  authedRequest,
  listAllV1,
}));
const { ecoGet, ecoCreate, ecoUpdate, ecoDelete } = vi.hoisted(() => ({
  ecoGet: vi.fn(),
  ecoCreate: vi.fn(),
  ecoUpdate: vi.fn(),
  ecoDelete: vi.fn(),
}));
vi.mock("@adh-sdk/data/ecosystem-config", async (importOriginal) => ({
  ...(await importOriginal<typeof import("@adh-sdk/data/ecosystem-config")>()),
  ecosystemServerBagsApi: { get: ecoGet, create: ecoCreate, update: ecoUpdate, delete: ecoDelete },
}));
vi.mock("next/navigation", () => ({ useRouter: () => ({ push: vi.fn() }) }));

import { ServerBagsPane } from "./ServerBagsPane";
import {
  adminEcosystemServerBagsKey,
  ecosystemServerBagsKey,
  invalidateEcosystemServerBags,
} from "@adh-sdk/data/ecosystem-config";
import {
  serverBagsKey,
  useDeleteBag,
  useUpdateBag,
  type BagStore,
  type ServerBag,
  type UpdateBagBody,
} from "@adh-sdk/adh-admin-api/admin";

const HUB = "00000000-0000-4000-8000-00000000a001";
const SYSTEM_URL = "/api/v1/server_bag";

/** A `GET /v1/server_bag` row as the system route returns it: its two dates in unix seconds. */
const wire = (key: string, value: unknown, description: string) => ({
  key,
  value,
  description,
  created: 1790812800,
  updated: 1790812800,
});

/** A bag as the ecosystem client returns it: already mapped, ISO strings. */
const ecoBag = (key: string, value: unknown, description: string) => ({
  key,
  value,
  description,
  createdAt: "2026-10-01T00:00:00.000Z",
  updatedAt: "2026-10-01T00:00:00.000Z",
});

const SYSTEM_BAGS = [
  wire("sys.one", { limit: 1 }, "First global bag"),
  wire("sys.two", { limit: 2 }, "Second global bag"),
];
const HUB_BAGS = [
  ecoBag("hub.one", { quota: 1 }, "First hub bag"),
  ecoBag("hub.two", { quota: 2 }, "Second hub bag"),
];
const SYSTEM_KEYS = ["sys.one", "sys.two"];
const HUB_KEYS = ["hub.one", "hub.two"];
const STORES = ["system", "hub"] as const;

const EMPTY_LABEL = "No server bags yet.";
const LOAD_FAILED = "Couldn't load the server bag";

/** Make the system route's list read return `rows`. */
function serveSystem(rows: unknown[]) {
  listAllV1.mockImplementation(async (url: string) => (url === SYSTEM_URL ? rows : []));
}

/** Make the ecosystem client's read return `rows`. */
function serveHub(rows: unknown[]) {
  ecoGet.mockResolvedValue(rows);
}

beforeEach(() => {
  for (const mock of [authedJson, authedRequest, listAllV1, ecoGet, ecoCreate, ecoUpdate, ecoDelete]) {
    mock.mockReset();
  }
  serveSystem(SYSTEM_BAGS);
  serveHub(HUB_BAGS);
  authedRequest.mockResolvedValue(undefined);
  ecoDelete.mockResolvedValue(undefined);
});
afterEach(cleanup);

function newClient(): QueryClient {
  return new QueryClient({ defaultOptions: { queries: { retry: false } } });
}

/** A provider over `client`, for a hook rendered on its own. */
function withClient(client: QueryClient): (props: { children: ReactNode }) => ReactNode {
  return ({ children }) => <QueryClientProvider client={client}>{children}</QueryClientProvider>;
}

/**
 * Mount one workspace's pane and wait for `settled` to show: by default the last key of that
 * store's two-bag fixture. A test whose list is cut down, empty or failed names what it waits for.
 */
async function mount(store: BagStore, settled: string = store === "hub" ? "hub.two" : "sys.two") {
  render(
    <QueryClientProvider client={newClient()}>
      <ServerBagsPane store={store} />
    </QueryClientProvider>,
  );
  await screen.findByText(settled);
}

/** Take the mounted pane down so the same test can mount the other workspace's. */
function unmount() {
  cleanup();
}

/** The keys of the visible rows, top to bottom. */
function keysInOrder(): string[] {
  const grid = screen.getByRole("grid", { name: "Server bags" });
  return within(grid)
    .getAllByRole("row")
    .slice(1) // the header row
    // The key cell is the row's first monospace span (the value preview is the second).
    .map((row) => row.querySelector(".font-mono")?.textContent ?? "")
    .filter(Boolean);
}

function expectNoneShown(keys: string[]) {
  for (const key of keys) expect(screen.queryByText(key)).toBeNull();
}

/** Select one row → Delete → type the word → confirm. */
function deleteBag(key: string) {
  fireEvent.click(screen.getByRole("checkbox", { name: `Select ${key}` }));
  fireEvent.click(screen.getByRole("button", { name: "Delete" }));
  // The confirmation is typed; scoped to the dialog because the bar's own Delete has the same name.
  const dialog = within(screen.getByRole("dialog"));
  fireEvent.change(dialog.getByRole("textbox"), { target: { value: "delete" } });
  fireEvent.click(dialog.getByRole("button", { name: "Delete" }));
}

describe("ServerBagsPane — each workspace reads its own store", () => {
  // Case 2.2.1, 2.2.2, 2.2.18
  it("the system store reads /v1/server_bag and never the ecosystem client", async () => {
    await mount("system");
    expect(listAllV1).toHaveBeenCalledTimes(1);
    // The bare route: no `ecosystem` in the URL or the query, so the gateway binds it to
    // `system.server_bag`.
    expect(listAllV1).toHaveBeenCalledWith(SYSTEM_URL, {}, expect.anything());
    expect(keysInOrder()).toEqual(SYSTEM_KEYS);
    expect(ecoGet).not.toHaveBeenCalled();
  });

  // Case 2.2.3, 2.2.4, 2.2.19
  it("the hub store reads the hub ecosystem's bags and never the system route", async () => {
    await mount("hub");
    expect(ecoGet).toHaveBeenCalledTimes(1);
    expect(ecoGet).toHaveBeenCalledWith(HUB);
    expect(keysInOrder()).toEqual(HUB_KEYS);
    expect(listAllV1).not.toHaveBeenCalled();
  });

  // Case 2.2.5, 2.2.6, 2.2.9, 2.2.12
  it("each store lists only its own bags", async () => {
    await mount("system");
    expect(keysInOrder()).toEqual(SYSTEM_KEYS);
    expectNoneShown(HUB_KEYS);
    unmount();
    await mount("hub");
    expect(keysInOrder()).toEqual(HUB_KEYS);
    expectNoneShown(SYSTEM_KEYS);
  });

  // Case 2.2.7, 2.2.10
  it("an empty store renders an empty list, in each store", async () => {
    // Each store is emptied while the OTHER keeps its two bags: an empty list that borrowed the
    // other store's rows would show them here.
    serveSystem([]);
    await mount("system", EMPTY_LABEL);
    expect(keysInOrder()).toEqual([]);
    expectNoneShown(HUB_KEYS);
    unmount();

    serveSystem(SYSTEM_BAGS);
    serveHub([]);
    await mount("hub", EMPTY_LABEL);
    expect(keysInOrder()).toEqual([]);
    expectNoneShown(SYSTEM_KEYS);
  });

  // Case 2.2.8, 2.2.11
  it("a store with one bag shows it, in each store", async () => {
    serveSystem([SYSTEM_BAGS[0]]);
    await mount("system", "sys.one");
    expect(keysInOrder()).toEqual(["sys.one"]);
    unmount();

    serveHub([HUB_BAGS[0]]);
    await mount("hub", "hub.one");
    expect(keysInOrder()).toEqual(["hub.one"]);
  });
});

describe("ServerBagsPane — a write goes to its workspace's store", () => {
  // Case 2.2.13
  it("a delete in the system store goes to the system route and never the ecosystem client", async () => {
    await mount("system");
    deleteBag("sys.one");
    await waitFor(() => expect(authedRequest).toHaveBeenCalledTimes(1));
    // The admin document's system item route, so the row deleted is `system.server_bag`'s.
    expect(authedRequest).toHaveBeenCalledWith("/api/system/server-bag/sys.one", { method: "DELETE" });
    expect(ecoDelete).not.toHaveBeenCalled();
  });

  // Case 2.2.14
  it("a delete in the hub store goes through the ecosystem client and never the system route", async () => {
    await mount("hub");
    deleteBag("hub.one");
    await waitFor(() => expect(ecoDelete).toHaveBeenCalledTimes(1));
    expect(ecoDelete).toHaveBeenCalledWith(HUB, "hub.one");
    expect(authedRequest).not.toHaveBeenCalled();
  });

  // The ecosystem client sends `{ ecosystem: <hub id>, ...body }`, so a body that carried an
  // `ecosystem` of its own would re-aim the write. The hook sends the update's two fields only.
  it("a hub update sends only value and description, never an ecosystem the changes carried", async () => {
    ecoUpdate.mockResolvedValue(ecoBag("hub.one", { quota: 9 }, "Raised"));
    const { result } = renderHook(() => useUpdateBag("hub"), { wrapper: withClient(newClient()) });
    const changes = {
      value: { quota: 9 },
      description: "Raised",
      ecosystem: "11111111-1111-4111-8111-111111111111",
    } as UpdateBagBody;
    await result.current.mutateAsync({ key: "hub.one", changes });

    expect(ecoUpdate).toHaveBeenCalledTimes(1);
    const [ecosystemId, key, body] = ecoUpdate.mock.calls[0] as [string, string, object];
    expect(ecosystemId).toBe(HUB);
    expect(key).toBe("hub.one");
    expect(body).toEqual({ value: { quota: 9 }, description: "Raised" });
    expect(body).not.toHaveProperty("ecosystem");
    expect(authedJson).not.toHaveBeenCalled();
  });
});

describe("ServerBagsPane — a failed read is shown, never papered over with the other store", () => {
  // Case 2.2.15
  it("a failed global read shows the failure and never reads the ecosystem's bags", async () => {
    listAllV1.mockRejectedValue(new Error("the global store is down"));
    await mount("system", LOAD_FAILED);
    expect(screen.getByText(/the global store is down/)).toBeTruthy();
    // The failure replaces the list: no grid, so no bag of either store.
    expect(screen.queryByRole("grid", { name: "Server bags" })).toBeNull();
    expectNoneShown([...SYSTEM_KEYS, ...HUB_KEYS]);
    expect(ecoGet).not.toHaveBeenCalled();
  });

  // Case 2.2.16
  it("a failed ecosystem read shows the failure and never reads the global store", async () => {
    ecoGet.mockRejectedValue(new Error("the hub's bags are down"));
    await mount("hub", LOAD_FAILED);
    expect(screen.getByText(/the hub's bags are down/)).toBeTruthy();
    expect(screen.queryByRole("grid", { name: "Server bags" })).toBeNull();
    expectNoneShown([...SYSTEM_KEYS, ...HUB_KEYS]);
    expect(listAllV1).not.toHaveBeenCalled();
  });
});

describe("ServerBagsPane — the cache", () => {
  // No case of its own: the design's D3 leans on it. Under one key the second pane to mount would
  // be handed the first store's rows from the cache, and a write in one store would not know
  // which list to refresh.
  it("the two stores are cached under different keys", async () => {
    expect(serverBagsKey("system")).toEqual(["admin", "server-bag", "system"]);
    // The hub store's key carries the hub id: the data tier spells it, so the per-ecosystem pane's
    // writes can reach it (see "the per-ecosystem pane's key" below).
    expect(serverBagsKey("hub")).toEqual(["admin", "server-bag", HUB]);
    expect(serverBagsKey("hub")).toEqual(adminEcosystemServerBagsKey(HUB));

    // Both panes on ONE client, as the console has them.
    const client = newClient();
    render(
      <QueryClientProvider client={client}>
        <ServerBagsPane store="system" />
        <ServerBagsPane store="hub" />
      </QueryClientProvider>,
    );
    await screen.findByText("sys.two");
    await screen.findByText("hub.two");

    const cachedKeys = (store: BagStore) =>
      (client.getQueryData<ServerBag[]>(serverBagsKey(store)) ?? []).map((bag) => bag.key);
    expect(cachedKeys("system")).toEqual(SYSTEM_KEYS);
    expect(cachedKeys("hub")).toEqual(HUB_KEYS);
    // And nothing under the key both stores shared before the split.
    expect(client.getQueryData(["admin", "server-bag"])).toBeUndefined();
    for (const store of STORES) {
      expect(client.getQueryState(serverBagsKey(store))?.status).toBe("success");
    }
  });

  // The per-ecosystem Server Bags pane (`@adh-sdk/ecosystem-config`) reads the hub ecosystem's bags
  // under a key of its own. The two pages edit the same rows, so a write on either has to reach
  // the other's entry.
  describe("the per-ecosystem pane's key", () => {
    const isInvalidated = (client: QueryClient, key: readonly unknown[]) =>
      client.getQueryState(key)?.isInvalidated;

    /** A client holding all three lists, with no observer to refetch them. */
    function seeded(): QueryClient {
      const client = newClient();
      client.setQueryData(serverBagsKey("system"), []);
      client.setQueryData(serverBagsKey("hub"), []);
      client.setQueryData(ecosystemServerBagsKey(HUB), []);
      return client;
    }

    it("a hub write invalidates the hub list and the per-ecosystem pane's, never the system list", async () => {
      const client = seeded();
      const { result } = renderHook(() => useDeleteBag("hub"), { wrapper: withClient(client) });
      await result.current.mutateAsync("hub.one");
      expect(isInvalidated(client, serverBagsKey("hub"))).toBe(true);
      expect(isInvalidated(client, ecosystemServerBagsKey(HUB))).toBe(true);
      expect(isInvalidated(client, serverBagsKey("system"))).toBe(false);
    });

    it("a system write invalidates the system list only", async () => {
      const client = seeded();
      const { result } = renderHook(() => useDeleteBag("system"), { wrapper: withClient(client) });
      await result.current.mutateAsync("sys.one");
      expect(isInvalidated(client, serverBagsKey("system"))).toBe(true);
      expect(isInvalidated(client, serverBagsKey("hub"))).toBe(false);
      expect(isInvalidated(client, ecosystemServerBagsKey(HUB))).toBe(false);
    });

    it("the per-ecosystem pane's write for the hub ecosystem invalidates the hub list", async () => {
      const client = seeded();
      // What that pane runs after each of its writes.
      await invalidateEcosystemServerBags(client, HUB);
      expect(isInvalidated(client, serverBagsKey("hub"))).toBe(true);
      expect(isInvalidated(client, ecosystemServerBagsKey(HUB))).toBe(true);
      expect(isInvalidated(client, serverBagsKey("system"))).toBe(false);
    });

    it("the per-ecosystem pane's write for another ecosystem leaves the hub list alone", async () => {
      const client = seeded();
      await invalidateEcosystemServerBags(client, "11111111-1111-4111-8111-111111111111");
      expect(isInvalidated(client, serverBagsKey("hub"))).toBe(false);
      expect(isInvalidated(client, serverBagsKey("system"))).toBe(false);
    });
  });
});
