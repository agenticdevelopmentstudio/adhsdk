// @vitest-environment jsdom
// The per-ecosystem Feature Flags pane: filtered by key or description only, sorted per column —
// the same rule as the admin site's list, through the shared `useEditableList`. Mocks only the
// data boundary.
import { afterEach, beforeEach, describe, expect, it, vi } from "vitest";
import { QueryClient, QueryClientProvider } from "@tanstack/react-query";
import { cleanup, fireEvent, render, screen, waitFor, within } from "@testing-library/react";

// The client is replaced; the rest of the module (the cache keys and the invalidation every write
// runs) is the real one.
vi.mock("@adh-sdk/data/ecosystem-config", async (importOriginal) => ({
  ...(await importOriginal<typeof import("@adh-sdk/data/ecosystem-config")>()),
  ecosystemFeatureFlagsApi: { get: vi.fn(), create: vi.fn(), update: vi.fn(), delete: vi.fn() },
}));

import {
  adminEcosystemFeatureFlagsKey,
  ecosystemFeatureFlagsApi,
  type EcosystemFeatureFlag,
} from "@adh-sdk/data/ecosystem-config";
import { FeatureFlagsPane } from "./FeatureFlagsPane";

const api = vi.mocked(ecosystemFeatureFlagsApi);

const flag = (key: string, description: string, enabled: boolean): EcosystemFeatureFlag => ({
  key,
  description,
  enabled,
  createdAt: "2026-11-22T00:00:00.000Z",
  updatedAt: "2026-11-22T00:00:00.000Z",
});

// Alphabetized by key, as the api layer returns them.
const FLAGS = [
  flag("auth_beta", "Beta login", false),
  flag("magic_link", "Email auth links", false),
  flag("signup_open", "Allow new accounts", true),
  flag("sso_login", "Single sign-on", false),
  flag("ui-dark-mode", "Theme switch", true),
];

beforeEach(() => {
  vi.clearAllMocks();
  api.get.mockResolvedValue(FLAGS);
});
afterEach(cleanup);

function newClient(): QueryClient {
  return new QueryClient({ defaultOptions: { queries: { retry: false } } });
}

async function mount(client: QueryClient = newClient()) {
  render(
    <QueryClientProvider client={client}>
      <FeatureFlagsPane ecosystemId="eco-1" />
    </QueryClientProvider>,
  );
  await screen.findByText("sso_login");
}

/** The keys of the visible rows, top to bottom. */
function keysInOrder(): string[] {
  const table = screen.getByRole("table", { name: "Feature flags" });
  return within(table)
    .getAllByRole("row")
    .slice(1) // the header row
    .map((row) => row.querySelector(".font-mono")?.textContent ?? "")
    .filter(Boolean);
}

function filter(term: string) {
  fireEvent.change(screen.getByRole("searchbox", { name: "Filter feature flags by key or description" }), {
    target: { value: term },
  });
}

function sortBy(header: string) {
  const table = screen.getByRole("table", { name: "Feature flags" });
  fireEvent.click(within(table).getByRole("button", { name: header }));
}

describe("FeatureFlagsPane (ecosystem) — filter is key or description only", () => {
  it('"auth" matches a key or a description, case-insensitively', async () => {
    await mount();
    filter("AUTH");
    expect(keysInOrder()).toEqual(["auth_beta", "magic_link"]);
  });

  it("does not match the Enabled column's state", async () => {
    await mount();
    // "abled" is every row's state word and in no key or description.
    filter("abled");
    expect(keysInOrder()).toEqual([]);
    expect(screen.getByText("No flags match your filter.")).toBeTruthy();
  });
});

describe("FeatureFlagsPane (ecosystem) — sorting", () => {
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
    sortBy("Enabled");
    const asc = keysInOrder();
    expect(new Set(asc.slice(0, 3))).toEqual(new Set(["auth_beta", "magic_link", "sso_login"]));
    expect(new Set(asc.slice(3))).toEqual(new Set(["ui-dark-mode", "signup_open"]));
    sortBy("Enabled");
    const desc = keysInOrder();
    expect(new Set(desc.slice(0, 2))).toEqual(new Set(["ui-dark-mode", "signup_open"]));
    expect(new Set(desc.slice(2))).toEqual(new Set(["auth_beta", "magic_link", "sso_login"]));
  });

  it("toggling one row's checkbox writes that flag only", async () => {
    api.update.mockResolvedValue(FLAGS[1]!);
    await mount();
    fireEvent.click(screen.getByRole("checkbox", { name: "Enabled — magic_link" }));
    await waitFor(() => expect(api.update).toHaveBeenCalledTimes(1));
    expect(api.update).toHaveBeenCalledWith("eco-1", "magic_link", { enabled: true });
  });

  // The admin console lists the hub ecosystem's flags under a key of its own. A write here goes
  // stale there unless it invalidates that key too; another ecosystem's entry is left alone.
  it("a write invalidates the admin console's list for this ecosystem, and no other", async () => {
    api.update.mockResolvedValue(FLAGS[1]!);
    const client = newClient();
    client.setQueryData(adminEcosystemFeatureFlagsKey("eco-1"), []);
    client.setQueryData(adminEcosystemFeatureFlagsKey("eco-2"), []);
    await mount(client);
    fireEvent.click(screen.getByRole("checkbox", { name: "Enabled — magic_link" }));
    await waitFor(() =>
      expect(client.getQueryState(adminEcosystemFeatureFlagsKey("eco-1"))?.isInvalidated).toBe(true),
    );
    expect(client.getQueryState(adminEcosystemFeatureFlagsKey("eco-2"))?.isInvalidated).toBe(false);
    // Its own read is refetched as before: once on mount, once after the write.
    await waitFor(() => expect(api.get).toHaveBeenCalledTimes(2));
  });
});
