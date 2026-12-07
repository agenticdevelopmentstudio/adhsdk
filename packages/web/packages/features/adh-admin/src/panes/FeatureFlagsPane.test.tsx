// @vitest-environment jsdom
// The admin Feature Flags list: one row per flag — hub flags included, which the backend lists
// with `id: 0` — toggled one write at a time, filtered by key or description, sorted per column.
// The pane is mounted once per workspace: `scope="system"` (Admin Configuration) lists and creates
// system flags, `scope="hub"` (Hub Configuration) the hub ecosystem's own.
// Only the network is replaced: the system route (`@adh-sdk/auth/client`) and the hub ecosystem's flag
// client (`@adh-sdk/data/ecosystem-config`).
import { afterEach, beforeEach, describe, expect, it, vi } from "vitest";
import type { ReactNode } from "react";
import { QueryClient, QueryClientProvider } from "@tanstack/react-query";
import {
  cleanup,
  fireEvent,
  render,
  renderHook,
  screen,
  waitFor,
  within,
} from "@testing-library/react";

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
const { ecoCreate, ecoUpdate, ecoDelete } = vi.hoisted(() => ({
  ecoCreate: vi.fn(),
  ecoUpdate: vi.fn(),
  ecoDelete: vi.fn(),
}));
vi.mock("@adh-sdk/data/ecosystem-config", async (importOriginal) => ({
  ...(await importOriginal<typeof import("@adh-sdk/data/ecosystem-config")>()),
  ecosystemFeatureFlagsApi: { get: vi.fn(), create: ecoCreate, update: ecoUpdate, delete: ecoDelete },
}));
vi.mock("next/navigation", () => ({ useRouter: () => ({ push: vi.fn() }) }));

import {
  adminEcosystemFeatureFlagsKey,
  ecosystemFeatureFlagsKey,
  invalidateEcosystemFeatureFlags,
} from "@adh-sdk/data/ecosystem-config";
import { FeatureFlagsPane } from "./FeatureFlagsPane";
import {
  ADMIN_FLAGS_URL,
  useAdminFlags,
  useCreateHubFlag,
  useDeleteFlag,
  useUpdateFlag,
  type FlagScope,
} from "@adh-sdk/adh-admin-api/admin";

const HUB = "00000000-0000-4000-8000-00000000a001";

const wire = (id: number, key: string, description: string, enabled: boolean) => ({
  id,
  key,
  description,
  enabled,
  created: 1790812800,
  updated: 1790812800,
});
type Wire = ReturnType<typeof wire>;

// The order `GET /system/feature-flags` returns: system rows by id, then hub rows (id 0) by key.
const FLAGS = [
  wire(1, "auth_beta", "Beta login", false),
  wire(2, "ui-dark-mode", "Theme switch", true),
  wire(0, "magic_link", "Email auth links", false),
  wire(0, "signup_open", "Allow new accounts", true),
  wire(0, "sso_login", "Single sign-on", false),
];
const SYSTEM_FLAGS = FLAGS.filter((f) => f.id > 0);
const HUB_FLAGS = FLAGS.filter((f) => f.id === 0);
const SYSTEM_KEYS = ["auth_beta", "ui-dark-mode"];
const HUB_KEYS = ["magic_link", "signup_open", "sso_login"];

/** The empty-list sentence of each scope: what a mount waits for when its side has no row. */
const EMPTY: Record<FlagScope, string> = {
  system: "No system flags yet.",
  hub: "No hub flags yet.",
};

/** Make the list read return `rows` (read again on every refetch, so a test can grow them). */
function serve(rows: () => unknown[]) {
  listAllV1.mockImplementation(async (url: string) => (url === ADMIN_FLAGS_URL ? rows() : []));
}

beforeEach(() => {
  authedJson.mockReset();
  authedRequest.mockReset();
  listAllV1.mockReset();
  ecoCreate.mockReset();
  ecoUpdate.mockReset();
  ecoDelete.mockReset();
  serve(() => FLAGS);
  authedJson.mockResolvedValue(FLAGS[0]);
  ecoCreate.mockResolvedValue({});
  ecoUpdate.mockResolvedValue({});
});
afterEach(cleanup);

/**
 * Mount one workspace's pane and wait for `settled` to show: by default the last key of that
 * scope in the five-flag fixture. A test whose list is cut down names what it waits for.
 */
async function mount(scope: FlagScope, settled: string = scope === "hub" ? "sso_login" : "ui-dark-mode") {
  const client = new QueryClient({ defaultOptions: { queries: { retry: false } } });
  render(
    <QueryClientProvider client={client}>
      <FeatureFlagsPane scope={scope} />
    </QueryClientProvider>,
  );
  await screen.findByText(settled);
}

/** Take the mounted pane down so the same test can mount the other workspace's. */
function unmount() {
  cleanup();
}

/**
 * The keys of the visible rows, top to bottom. `hidden` reads the list through the aria-hidden a
 * modal dialog puts on the page behind it, so a test can check the list while the dialog is open.
 */
function keysInOrder({ hidden = false }: { hidden?: boolean } = {}): string[] {
  const grid = screen.getByRole("grid", { name: "Feature flags", hidden });
  return within(grid)
    .getAllByRole("row", { hidden })
    .slice(1) // the header row
    .map((row) => row.querySelector(".font-mono")?.textContent ?? "")
    .filter(Boolean);
}

function select(key: string) {
  fireEvent.click(screen.getByRole("checkbox", { name: `Select ${key}` }));
}

function isChecked(key: string): boolean {
  const box = screen.getByRole("checkbox", { name: `Select ${key}` });
  return box.getAttribute("aria-checked") === "true" || (box as HTMLInputElement).checked === true;
}

function openNewDialog() {
  fireEvent.click(screen.getByRole("button", { name: "New Feature Flag" }));
}

function typeKey(key: string) {
  fireEvent.change(screen.getByPlaceholderText("e.g. ui-dark-mode"), { target: { value: key } });
}

function saveButton() {
  return screen.getByRole("button", { name: "Save" }) as HTMLButtonElement;
}

/** New → type the key → Save. */
function createFlag(key: string) {
  openNewDialog();
  typeKey(key);
  fireEvent.click(saveButton());
}

describe("FeatureFlagsPane — each workspace lists its own scope", () => {
  // Case 2.1.1, 2.1.2, 2.1.9, 2.1.22
  it("the system scope lists only system flags", async () => {
    await mount("system");
    expect(keysInOrder()).toEqual(SYSTEM_KEYS);
    for (const key of HUB_KEYS) expect(screen.queryByText(key)).toBeNull();
  });

  // Case 2.1.3, 2.1.4, 2.1.11, 2.1.23
  it("the hub scope lists only hub flags", async () => {
    await mount("hub");
    expect(keysInOrder()).toEqual(HUB_KEYS);
    for (const key of SYSTEM_KEYS) expect(screen.queryByText(key)).toBeNull();
  });

  // Case 2.1.5
  it("the system scope is empty when only hub flags exist", async () => {
    serve(() => HUB_FLAGS);
    await mount("system", EMPTY.system);
    expect(keysInOrder()).toEqual([]);
    for (const key of HUB_KEYS) expect(screen.queryByText(key)).toBeNull();
  });

  // Case 2.1.6
  it("the hub scope is empty when only system flags exist", async () => {
    serve(() => SYSTEM_FLAGS);
    await mount("hub", EMPTY.hub);
    expect(keysInOrder()).toEqual([]);
    for (const key of SYSTEM_KEYS) expect(screen.queryByText(key)).toBeNull();
  });

  // Case 2.1.7
  it("each scope renders an empty list when no flag exists", async () => {
    serve(() => []);
    await mount("system", EMPTY.system);
    expect(keysInOrder()).toEqual([]);
    expect(screen.queryByText(EMPTY.hub)).toBeNull();
    unmount();
    await mount("hub", EMPTY.hub);
    expect(keysInOrder()).toEqual([]);
    expect(screen.queryByText(EMPTY.system)).toBeNull();
  });

  // Case 2.1.8
  it("the system scope lists a lone system flag", async () => {
    serve(() => [SYSTEM_FLAGS[0], ...HUB_FLAGS]);
    await mount("system", "auth_beta");
    expect(keysInOrder()).toEqual(["auth_beta"]);
  });

  // Case 2.1.10
  it("the hub scope lists a lone hub flag", async () => {
    serve(() => [...SYSTEM_FLAGS, HUB_FLAGS[0]]);
    await mount("hub", "magic_link");
    expect(keysInOrder()).toEqual(["magic_link"]);
  });

  // Case 2.1.20
  it("a failed load shows the failure and no flag, in each scope", async () => {
    listAllV1.mockRejectedValue(new Error("the flag store is down"));
    for (const scope of ["system", "hub"] as const) {
      await mount(scope, "Couldn't load feature flags");
      expect(screen.getByText(/the flag store is down/)).toBeTruthy();
      // The failure replaces the list: no grid, so no flag of either scope.
      expect(screen.queryByRole("grid", { name: "Feature flags" })).toBeNull();
      for (const key of [...SYSTEM_KEYS, ...HUB_KEYS]) expect(screen.queryByText(key)).toBeNull();
      unmount();
    }
  });
});

describe("FeatureFlagsPane — a flag is created in its workspace's scope", () => {
  // Case 2.1.13, 2.1.15
  it("a flag created in the system scope posts to the system route and never the ecosystem client", async () => {
    await mount("system");
    createFlag("new_system_flag");
    await waitFor(() => expect(authedJson).toHaveBeenCalledTimes(1));
    // The whole body, on the admin document's system route, which writes `system.feature_flags`.
    expect(authedJson).toHaveBeenCalledWith("/api/system/feature-flags", {
      method: "POST",
      body: JSON.stringify({ key: "new_system_flag", enabled: false }),
    });
    expect(ecoCreate).not.toHaveBeenCalled();
  });

  // Case 2.1.14, 2.1.16
  it("a flag created in the hub scope goes to the hub ecosystem's route and never the system route", async () => {
    await mount("hub");
    createFlag("new_hub_flag");
    await waitFor(() => expect(ecoCreate).toHaveBeenCalledTimes(1));
    expect(ecoCreate).toHaveBeenCalledWith(HUB, {
      key: "new_hub_flag",
      enabled: false,
      description: undefined,
    });
    expect(authedJson).not.toHaveBeenCalled();
  });

  // Case 2.1.17
  it("a flag created in the system scope shows in the system list and not the hub list", async () => {
    let rows: Wire[] = FLAGS;
    serve(() => rows);
    authedJson.mockImplementation(async () => {
      const created = wire(3, "new_system_flag", "", false);
      rows = [...rows, created];
      return created;
    });
    await mount("system");
    createFlag("new_system_flag");
    await waitFor(() => expect(keysInOrder()).toEqual(["auth_beta", "new_system_flag", "ui-dark-mode"]));
    unmount();
    await mount("hub");
    expect(keysInOrder()).toEqual(HUB_KEYS);
    expect(screen.queryByText("new_system_flag")).toBeNull();
  });

  // Case 2.1.18
  it("a flag created in the hub scope shows in the hub list and not the system list", async () => {
    let rows: Wire[] = FLAGS;
    serve(() => rows);
    ecoCreate.mockImplementation(async () => {
      // The merged read lists a hub flag with id 0.
      rows = [...rows, wire(0, "new_hub_flag", "", false)];
      return {};
    });
    await mount("hub");
    createFlag("new_hub_flag");
    await waitFor(() =>
      expect(keysInOrder()).toEqual(["magic_link", "new_hub_flag", "signup_open", "sso_login"]),
    );
    unmount();
    await mount("system");
    expect(keysInOrder()).toEqual(SYSTEM_KEYS);
    expect(screen.queryByText("new_hub_flag")).toBeNull();
  });

  // Case 2.1.19
  it("a rejected create adds no flag to either scope and never tries the other scope's route", async () => {
    authedJson.mockRejectedValue(new Error("the system route refused it"));
    ecoCreate.mockRejectedValue(new Error("the hub route refused it"));

    await mount("system");
    createFlag("refused_flag");
    // The dialog stays open on the error.
    expect(await screen.findByText(/the system route refused it/)).toBeTruthy();
    expect(screen.getByRole("dialog")).toBeTruthy();
    expect(authedJson).toHaveBeenCalledTimes(1);
    expect(ecoCreate).not.toHaveBeenCalled();
    // The open dialog is modal and hides the page from the accessibility tree, so the list behind
    // it is read through that: no row was added while the error shows, nor after the dialog closes.
    expect(keysInOrder({ hidden: true })).toEqual(SYSTEM_KEYS);
    fireEvent.click(screen.getByRole("button", { name: "Cancel" }));
    await waitFor(() => expect(screen.queryByRole("dialog")).toBeNull());
    expect(keysInOrder()).toEqual(SYSTEM_KEYS);
    unmount();

    authedJson.mockClear();
    await mount("hub");
    expect(keysInOrder()).toEqual(HUB_KEYS);
    createFlag("refused_flag");
    expect(await screen.findByText(/the hub route refused it/)).toBeTruthy();
    expect(screen.getByRole("dialog")).toBeTruthy();
    expect(ecoCreate).toHaveBeenCalledTimes(1);
    expect(authedJson).not.toHaveBeenCalled();
    expect(keysInOrder({ hidden: true })).toEqual(HUB_KEYS);
    fireEvent.click(screen.getByRole("button", { name: "Cancel" }));
    await waitFor(() => expect(screen.queryByRole("dialog")).toBeNull());
    expect(keysInOrder()).toEqual(HUB_KEYS);
    unmount();

    await mount("system");
    expect(keysInOrder()).toEqual(SYSTEM_KEYS);
  });

  // A key is unique across both tables, and the other scope's rows are not on this page: the
  // dialog still has to know them, or Save lights up for a write that can only come back 409.
  // No case of its own: the design's D2 rule that goes with the creates of Case 2.1.13 and 2.1.14.
  it("a key held by the other scope is refused before the write", async () => {
    await mount("system");
    openNewDialog();
    typeKey("magic_link"); // a hub flag's key
    expect(saveButton().disabled).toBe(true);
    expect(screen.getByText(/already exists/)).toBeTruthy();
    expect(authedJson).not.toHaveBeenCalled();
    unmount();

    await mount("hub");
    openNewDialog();
    typeKey("auth_beta"); // a system flag's key
    expect(saveButton().disabled).toBe(true);
    expect(screen.getByText(/already exists/)).toBeTruthy();
    expect(ecoCreate).not.toHaveBeenCalled();
    expect(authedJson).not.toHaveBeenCalled();
  });
});

describe("FeatureFlagsPane — each flag is its own row", () => {
  it("lists every hub flag once, though all of them carry id 0", async () => {
    await mount("hub");
    expect(keysInOrder()).toEqual(["magic_link", "signup_open", "sso_login"]);
  });

  it("asks the backend for the current keys only (it leaves out a pending rename's old-key twin)", async () => {
    await mount("system");
    expect(ADMIN_FLAGS_URL).toBe("/api/v1/feature_flags?current=true");
    expect(listAllV1).toHaveBeenCalledWith(ADMIN_FLAGS_URL);
  });

  it("selecting one hub flag selects that flag only", async () => {
    await mount("hub");
    select("magic_link");
    expect(isChecked("magic_link")).toBe(true);
    expect(isChecked("sso_login")).toBe(false);
    expect(isChecked("signup_open")).toBe(false);
  });

  it("enabling one hub flag among several writes that flag once, on the hub ecosystem's route", async () => {
    await mount("hub");
    select("magic_link");
    fireEvent.click(screen.getByRole("button", { name: "Enable" }));
    await waitFor(() => expect(ecoUpdate).toHaveBeenCalledTimes(1));
    expect(ecoUpdate).toHaveBeenCalledWith(HUB, "magic_link", expect.objectContaining({ enabled: true }));
    // Nothing went to the system id route — `/feature_flags/0` is the write the bug made.
    expect(authedJson).not.toHaveBeenCalled();
  });

  it("disabling one system flag writes that flag once, by its serial id", async () => {
    await mount("system");
    select("ui-dark-mode");
    fireEvent.click(screen.getByRole("button", { name: "Disable" }));
    await waitFor(() => expect(authedJson).toHaveBeenCalledTimes(1));
    expect(authedJson).toHaveBeenCalledWith("/api/system/feature-flags/2", {
      method: "PUT",
      body: JSON.stringify({ enabled: false }),
    });
    expect(ecoUpdate).not.toHaveBeenCalled();
  });

  it("a row whose id is not a positive serial is written as a hub flag, never by id", async () => {
    const { id: _dropped, ...noId } = wire(0, "id_less", "No id on the wire", false);
    serve(() => [...FLAGS, noId]);
    await mount("hub");
    select("id_less");
    fireEvent.click(screen.getByRole("button", { name: "Enable" }));
    await waitFor(() => expect(ecoUpdate).toHaveBeenCalledTimes(1));
    expect(ecoUpdate).toHaveBeenCalledWith(HUB, "id_less", expect.objectContaining({ enabled: true }));
    expect(authedJson).not.toHaveBeenCalled();
  });
});

describe("FeatureFlagsPane — filter is key or description only", () => {
  function filter(term: string) {
    fireEvent.change(screen.getByRole("searchbox", { name: "Filter feature flags" }), {
      target: { value: term },
    });
  }

  it('"auth" matches a key or a description, case-insensitively, and nothing else', async () => {
    // One match per scope in the fixture: auth_beta (system) by key, magic_link (hub) by its
    // description ("Email auth links").
    await mount("system");
    filter("AUTH");
    expect(keysInOrder()).toEqual(["auth_beta"]);
    unmount();
    await mount("hub");
    filter("AUTH");
    expect(keysInOrder()).toEqual(["magic_link"]);
  });

  it("does not match the State column's words", async () => {
    await mount("system");
    // "abled" is in every row's State ("Enabled"/"Disabled") and in no key or description.
    filter("abled");
    expect(keysInOrder()).toEqual([]);
    expect(screen.getByText("No flags match these filters.")).toBeTruthy();
  });
});

describe("FeatureFlagsPane — sorting", () => {
  function sortBy(header: string) {
    const grid = screen.getByRole("grid", { name: "Feature flags" });
    fireEvent.click(within(grid).getByRole("button", { name: header }));
  }

  it("opens sorted by key, and the Key header flips it", async () => {
    await mount("hub");
    expect(keysInOrder()).toEqual(["magic_link", "signup_open", "sso_login"]);
    sortBy("Key");
    expect(keysInOrder()).toEqual(["sso_login", "signup_open", "magic_link"]);
  });

  it("sorts by description", async () => {
    await mount("hub");
    sortBy("Description");
    expect(keysInOrder()).toEqual(["signup_open", "magic_link", "sso_login"]);
    sortBy("Description");
    expect(keysInOrder()).toEqual(["sso_login", "magic_link", "signup_open"]);
  });

  it("sorts by state into two blocks", async () => {
    await mount("hub");
    sortBy("State");
    const asc = keysInOrder();
    expect(new Set(asc.slice(0, 2))).toEqual(new Set(["magic_link", "sso_login"]));
    expect(asc.slice(2)).toEqual(["signup_open"]);
    sortBy("State");
    const desc = keysInOrder();
    expect(desc.slice(0, 1)).toEqual(["signup_open"]);
    expect(new Set(desc.slice(1))).toEqual(new Set(["magic_link", "sso_login"]));
  });
});

describe("FeatureFlagsPane — the edit dialog's draft", () => {
  const description = () =>
    screen.getByPlaceholderText("What does this flag gate? (optional)") as HTMLInputElement;

  it("survives Cancel and is there when the same row is reopened", async () => {
    await mount("system");
    select("ui-dark-mode");
    fireEvent.click(screen.getByRole("button", { name: "Edit" }));
    fireEvent.change(description(), { target: { value: "Half-typed" } });
    fireEvent.click(screen.getByRole("button", { name: "Cancel" }));
    await waitFor(() => expect(screen.queryByRole("dialog")).toBeNull());
    fireEvent.click(screen.getByRole("button", { name: "Edit" }));
    expect(description().value).toBe("Half-typed");
  });

  it("a renamed row stays selected under its new key", async () => {
    let rows = FLAGS;
    serve(() => rows);
    authedJson.mockImplementation(async () => {
      rows = rows.map((r) => (r.id === 2 ? { ...r, key: "dark_theme" } : r));
      return rows.find((r) => r.id === 2);
    });
    await mount("system");
    select("ui-dark-mode");
    fireEvent.click(screen.getByRole("button", { name: "Edit" }));
    fireEvent.change(screen.getByPlaceholderText("e.g. ui-dark-mode"), { target: { value: "dark_theme" } });
    fireEvent.click(screen.getByRole("button", { name: "Save" }));
    await screen.findByText("dark_theme");
    await waitFor(() => expect(isChecked("dark_theme")).toBe(true));
  });
});

// The per-ecosystem Feature Flags pane (`@adh-sdk/ecosystem-config`) reads the hub ecosystem's flags
// under a key of its own. The two pages edit the same rows, so a write on either has to reach the
// other's entry.
describe("the flag hooks — the per-ecosystem pane's key", () => {
  const isInvalidated = (client: QueryClient, key: readonly unknown[]) =>
    client.getQueryState(key)?.isInvalidated;

  /** A client holding both lists, with no observer to refetch them. */
  function seeded(): QueryClient {
    const client = new QueryClient({ defaultOptions: { queries: { retry: false } } });
    client.setQueryData(adminEcosystemFeatureFlagsKey(HUB), []);
    client.setQueryData(ecosystemFeatureFlagsKey(HUB), []);
    return client;
  }

  function withClient(client: QueryClient): (props: { children: ReactNode }) => ReactNode {
    return ({ children }) => <QueryClientProvider client={client}>{children}</QueryClientProvider>;
  }

  it("the merged list is cached under the key the data tier spells for the hub ecosystem", async () => {
    const client = new QueryClient({ defaultOptions: { queries: { retry: false } } });
    const { result } = renderHook(() => useAdminFlags(), { wrapper: withClient(client) });
    await waitFor(() => expect(result.current.isSuccess).toBe(true));
    expect(client.getQueryData(adminEcosystemFeatureFlagsKey(HUB))).toHaveLength(FLAGS.length);
    expect(adminEcosystemFeatureFlagsKey(HUB)).toEqual(["admin", "flags", HUB]);
  });

  it("a hub flag write invalidates the merged list and the per-ecosystem pane's", async () => {
    const client = seeded();
    const { result } = renderHook(() => useUpdateFlag(), { wrapper: withClient(client) });
    await result.current.mutateAsync({
      ref: { scope: "hub", key: "magic_link" },
      changes: { enabled: true },
    });
    expect(isInvalidated(client, adminEcosystemFeatureFlagsKey(HUB))).toBe(true);
    expect(isInvalidated(client, ecosystemFeatureFlagsKey(HUB))).toBe(true);
  });

  it("a hub flag create and a hub flag delete do the same", async () => {
    for (const write of ["create", "delete"] as const) {
      const client = seeded();
      const { result } = renderHook(
        () => ({ create: useCreateHubFlag(), remove: useDeleteFlag() }),
        { wrapper: withClient(client) },
      );
      if (write === "create") {
        await result.current.create.mutateAsync({ key: "new_flag", enabled: false, description: "" });
      } else await result.current.remove.mutateAsync({ scope: "hub", key: "magic_link" });
      expect(isInvalidated(client, adminEcosystemFeatureFlagsKey(HUB))).toBe(true);
      expect(isInvalidated(client, ecosystemFeatureFlagsKey(HUB))).toBe(true);
    }
  });

  it("a system flag write invalidates the merged list only", async () => {
    const client = seeded();
    const { result } = renderHook(() => useUpdateFlag(), { wrapper: withClient(client) });
    await result.current.mutateAsync({ ref: { scope: "system", id: 1 }, changes: { enabled: true } });
    expect(isInvalidated(client, adminEcosystemFeatureFlagsKey(HUB))).toBe(true);
    expect(isInvalidated(client, ecosystemFeatureFlagsKey(HUB))).toBe(false);
  });

  it("the per-ecosystem pane's write for the hub ecosystem invalidates the merged list", async () => {
    const client = seeded();
    // What that pane runs after each of its writes.
    await invalidateEcosystemFeatureFlags(client, HUB);
    expect(isInvalidated(client, adminEcosystemFeatureFlagsKey(HUB))).toBe(true);
  });

  it("the per-ecosystem pane's write for another ecosystem leaves the merged list alone", async () => {
    const client = seeded();
    await invalidateEcosystemFeatureFlags(client, "11111111-1111-4111-8111-111111111111");
    expect(isInvalidated(client, adminEcosystemFeatureFlagsKey(HUB))).toBe(false);
  });
});
