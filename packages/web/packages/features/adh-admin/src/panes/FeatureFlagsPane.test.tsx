// @vitest-environment jsdom
// The admin Feature Flags list: one row per flag — hub flags included, which the backend lists
// with `id: 0` — toggled one write at a time, filtered by key or description, sorted per column.
// Only the network is replaced: the system route (`../api/http`) and the hub ecosystem's flag
// client (`@adh-sdk/data/ecosystem-config`).
import { afterEach, beforeEach, describe, expect, it, vi } from "vitest";
import { QueryClient, QueryClientProvider } from "@tanstack/react-query";
import { cleanup, fireEvent, render, screen, waitFor, within } from "@testing-library/react";

const { authedJson, authedRequest, listAllV1 } = vi.hoisted(() => ({
  authedJson: vi.fn(),
  authedRequest: vi.fn(),
  listAllV1: vi.fn(),
}));
vi.mock("../api/http", async (importOriginal) => ({
  ...(await importOriginal<typeof import("../api/http")>()),
  authedJson,
  authedRequest,
  listAllV1,
}));
const { ecoUpdate, ecoDelete } = vi.hoisted(() => ({ ecoUpdate: vi.fn(), ecoDelete: vi.fn() }));
vi.mock("@adh-sdk/data/ecosystem-config", async (importOriginal) => ({
  ...(await importOriginal<typeof import("@adh-sdk/data/ecosystem-config")>()),
  ecosystemFeatureFlagsApi: { get: vi.fn(), create: vi.fn(), update: ecoUpdate, delete: ecoDelete },
}));
vi.mock("next/navigation", () => ({ useRouter: () => ({ push: vi.fn() }) }));

import { FeatureFlagsPane } from "./FeatureFlagsPane";
import { ADMIN_FLAGS_URL } from "../api/admin";

const HUB = "00000000-0000-4000-8000-00000000a001";

const wire = (id: number, key: string, description: string, enabled: boolean) => ({
  id,
  key,
  description,
  enabled,
  created: 1790812800,
  updated: 1790812800,
});

// The order `GET /system/feature-flags` returns: system rows by id, then hub rows (id 0) by key.
const FLAGS = [
  wire(1, "auth_beta", "Beta login", false),
  wire(2, "ui-dark-mode", "Theme switch", true),
  wire(0, "magic_link", "Email auth links", false),
  wire(0, "signup_open", "Allow new accounts", true),
  wire(0, "sso_login", "Single sign-on", false),
];

beforeEach(() => {
  authedJson.mockReset();
  authedRequest.mockReset();
  listAllV1.mockReset();
  ecoUpdate.mockReset();
  ecoDelete.mockReset();
  listAllV1.mockImplementation(async (url: string) =>
    url === ADMIN_FLAGS_URL ? FLAGS : [],
  );
  authedJson.mockResolvedValue(FLAGS[0]);
  ecoUpdate.mockResolvedValue({});
});
afterEach(cleanup);

async function mount() {
  const client = new QueryClient({ defaultOptions: { queries: { retry: false } } });
  render(
    <QueryClientProvider client={client}>
      <FeatureFlagsPane />
    </QueryClientProvider>,
  );
  await screen.findByText("sso_login");
}

/** The keys of the visible rows, top to bottom. */
function keysInOrder(): string[] {
  const grid = screen.getByRole("grid", { name: "Feature flags" });
  return within(grid)
    .getAllByRole("row")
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

describe("FeatureFlagsPane — each flag is its own row", () => {
  it("lists every hub flag once, though all of them carry id 0", async () => {
    await mount();
    expect(keysInOrder()).toEqual(["auth_beta", "magic_link", "signup_open", "sso_login", "ui-dark-mode"]);
  });

  it("asks the backend for the current keys only (it leaves out a pending rename's old-key twin)", async () => {
    await mount();
    expect(ADMIN_FLAGS_URL).toBe("/api/v1/feature_flags?current=true");
    expect(listAllV1).toHaveBeenCalledWith(ADMIN_FLAGS_URL);
  });

  it("selecting one hub flag selects that flag only", async () => {
    await mount();
    select("magic_link");
    expect(isChecked("magic_link")).toBe(true);
    expect(isChecked("sso_login")).toBe(false);
    expect(isChecked("signup_open")).toBe(false);
  });

  it("enabling one hub flag among several writes that flag once, on the hub ecosystem's route", async () => {
    await mount();
    select("magic_link");
    fireEvent.click(screen.getByRole("button", { name: "Enable" }));
    await waitFor(() => expect(ecoUpdate).toHaveBeenCalledTimes(1));
    expect(ecoUpdate).toHaveBeenCalledWith(HUB, "magic_link", expect.objectContaining({ enabled: true }));
    // Nothing went to the system id route — `/feature_flags/0` is the write the bug made.
    expect(authedJson).not.toHaveBeenCalled();
  });

  it("disabling one system flag writes that flag once, by its serial id", async () => {
    await mount();
    select("ui-dark-mode");
    fireEvent.click(screen.getByRole("button", { name: "Disable" }));
    await waitFor(() => expect(authedJson).toHaveBeenCalledTimes(1));
    expect(authedJson).toHaveBeenCalledWith("/api/v1/feature_flags/2", {
      method: "POST",
      body: JSON.stringify({ enabled: false }),
    });
    expect(ecoUpdate).not.toHaveBeenCalled();
  });

  it("a row whose id is not a positive serial is written as a hub flag, never by id", async () => {
    const { id: _dropped, ...noId } = wire(0, "id_less", "No id on the wire", false);
    listAllV1.mockImplementation(async (url: string) =>
      url === ADMIN_FLAGS_URL ? [...FLAGS, noId] : [],
    );
    await mount();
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
    await mount();
    filter("AUTH");
    // auth_beta by key, magic_link by its description ("Email auth links").
    expect(keysInOrder()).toEqual(["auth_beta", "magic_link"]);
  });

  it("does not match the State column's words", async () => {
    await mount();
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
    await mount();
    expect(keysInOrder()).toEqual(["auth_beta", "magic_link", "signup_open", "sso_login", "ui-dark-mode"]);
    sortBy("Key");
    expect(keysInOrder()).toEqual(["ui-dark-mode", "sso_login", "signup_open", "magic_link", "auth_beta"]);
  });

  it("sorts by description", async () => {
    await mount();
    sortBy("Description");
    expect(keysInOrder()).toEqual(["signup_open", "auth_beta", "magic_link", "sso_login", "ui-dark-mode"]);
    sortBy("Description");
    expect(keysInOrder()).toEqual(["ui-dark-mode", "sso_login", "magic_link", "auth_beta", "signup_open"]);
  });

  it("sorts by state into two blocks", async () => {
    await mount();
    sortBy("State");
    const asc = keysInOrder();
    expect(new Set(asc.slice(0, 3))).toEqual(new Set(["auth_beta", "magic_link", "sso_login"]));
    expect(new Set(asc.slice(3))).toEqual(new Set(["ui-dark-mode", "signup_open"]));
    sortBy("State");
    const desc = keysInOrder();
    expect(new Set(desc.slice(0, 2))).toEqual(new Set(["ui-dark-mode", "signup_open"]));
    expect(new Set(desc.slice(2))).toEqual(new Set(["auth_beta", "magic_link", "sso_login"]));
  });
});

describe("FeatureFlagsPane — the edit dialog's draft", () => {
  const description = () =>
    screen.getByPlaceholderText("What does this flag gate? (optional)") as HTMLInputElement;

  it("survives Cancel and is there when the same row is reopened", async () => {
    await mount();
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
    listAllV1.mockImplementation(async (url: string) => (url === ADMIN_FLAGS_URL ? rows : []));
    authedJson.mockImplementation(async () => {
      rows = rows.map((r) => (r.id === 2 ? { ...r, key: "dark_theme" } : r));
      return rows.find((r) => r.id === 2);
    });
    await mount();
    select("ui-dark-mode");
    fireEvent.click(screen.getByRole("button", { name: "Edit" }));
    fireEvent.change(screen.getByPlaceholderText("e.g. ui-dark-mode"), { target: { value: "dark_theme" } });
    fireEvent.click(screen.getByRole("button", { name: "Save" }));
    await screen.findByText("dark_theme");
    await waitFor(() => expect(isChecked("dark_theme")).toBe(true));
  });
});
