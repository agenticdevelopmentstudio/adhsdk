// @vitest-environment jsdom
import { afterEach, beforeEach, describe, expect, it, vi } from "vitest";
import { QueryClient, QueryClientProvider } from "@tanstack/react-query";
import { cleanup, fireEvent, render, screen, waitFor, within } from "@testing-library/react";
import { AuthHttpError } from "@adh-sdk/auth/client";
import type { HubSetting } from "../api/hub-settings";

// The real hooks run against a mocked transport: the list is one `authedJson` GET, and the
// writes are `authedJson` PUT/DELETE on the item path.
const { authedJson } = vi.hoisted(() => ({ authedJson: vi.fn() }));
vi.mock("../api/http", () => ({ authedJson }));
vi.mock("next/navigation", () => ({ useRouter: () => ({ push: vi.fn() }) }));

import { HubConfigPane } from "./HubConfigPane";

const LIST = "/api/admin/hub-settings";

const row = (over: Partial<HubSetting> & Pick<HubSetting, "key" | "group" | "label" | "type">): HubSetting => ({
  description: "",
  isDefault: true,
  updatedAt: null,
  updatedBy: null,
  ...over,
});

// Deliberately NOT in group order: the pane orders by the group map, then by registry order.
function registry(): HubSetting[] {
  return [
    row({
      key: "usage.unknownPricePolicy",
      group: "usage",
      label: "Model with no known price",
      description: "How to bill a model whose price is not on file.",
      type: "choice",
      value: "ceiling",
      default: "ceiling",
      choices: ["ceiling", "refuse", "free"],
    }),
    row({
      key: "jobs.semanticIndexIntervalMs",
      group: "jobs",
      label: "Search index interval",
      description: "How often changed rows are embedded for search.",
      type: "duration",
      value: 60_000,
      default: 300_000,
      isDefault: false,
      min: 10_000,
      max: 86_400_000,
    }),
    row({
      key: "mystery.thing",
      group: "mystery",
      label: "Mystery thing",
      type: "text",
      value: "",
      default: "",
    }),
    row({
      key: "jobs.visitorChatReapIntervalMs",
      group: "jobs",
      label: "Visitor chat cleanup interval",
      description: "How often expired visitor chats are removed.",
      type: "duration",
      value: 3_600_000,
      default: 3_600_000,
    }),
    row({
      key: "webSearch.apiKey",
      group: "webSearch",
      label: "Web search API key",
      description: "The key for the MCP web search provider.",
      type: "secret",
      isSet: true,
      isDefault: false,
    }),
    row({
      key: "chat.maxParticipants",
      group: "chat",
      label: "Chat size limit",
      description: "The most people one chat can hold.",
      type: "integer",
      value: 64,
      default: 32,
      isDefault: false,
      min: 2,
      max: 500,
    }),
    row({
      key: "limits.dailyRequests",
      group: "limits",
      label: "Daily request cap",
      type: "integer",
      value: null,
      default: 25_000,
      isDefault: false,
      nullable: true,
    }),
    row({
      key: "integrations.syncEnabled",
      group: "integrations",
      label: "Sync integrations",
      description: "Whether connected integrations sync in the background.",
      type: "boolean",
      value: false,
      default: true,
      isDefault: false,
    }),
    row({
      key: "catalog.extraModels",
      group: "catalog",
      label: "Extra models",
      type: "integer",
      value: 1_000,
      default: 1_000,
    }),
  ];
}

let settings: HubSetting[];

beforeEach(() => {
  settings = registry();
  authedJson.mockReset();
  authedJson.mockImplementation(async (url: string, init?: { method?: string }) => {
    if (url === LIST && !init?.method) return { settings };
    return {};
  });
});
afterEach(cleanup);

function mount() {
  const client = new QueryClient({ defaultOptions: { queries: { retry: false } } });
  render(
    <QueryClientProvider client={client}>
      <HubConfigPane />
    </QueryClientProvider>,
  );
}

const loaded = () => screen.findByText("Search index interval");

/** The rendered row holding `text`. */
function rowOf(text: string): HTMLElement {
  return screen.getByText(text).closest('[role="row"]') as HTMLElement;
}

const select = (label: string) =>
  fireEvent.click(screen.getByRole("checkbox", { name: `Select ${label}` }));

const button = (name: string) => screen.getByRole("button", { name }) as HTMLButtonElement;

function groupHeaders(): string[] {
  return Array.from(document.querySelectorAll("[data-group-header]")).map(
    (el) => el.textContent ?? "",
  );
}

describe("the page", () => {
  it("has the title and the intro", async () => {
    mount();
    await loaded();
    expect(screen.getAllByText("Hub Config").length).toBeGreaterThan(0);
    expect(screen.getByText(/A change takes effect within 30 seconds, with no deploy\./)).toBeTruthy();
  });

  it("draws three skeleton bars while the first load is in flight", () => {
    authedJson.mockImplementation(() => new Promise(() => {}));
    mount();
    expect(screen.getAllByText("Hub Config").length).toBeGreaterThan(0);
    expect(document.querySelectorAll('[data-slot="skeleton"]')).toHaveLength(3);
    expect(screen.queryByRole("grid")).toBeNull();
  });
});

describe("a failed load with no rows", () => {
  it("says the backend's status and offers Try again in place of the list", async () => {
    authedJson.mockRejectedValue(new AuthHttpError(503, "Service Unavailable"));
    mount();
    const alert = await screen.findByRole("alert");
    expect(alert.textContent).toContain("Couldn't load the settings. The backend answered 503.");
    expect(within(alert).getByRole("button", { name: "Try again" })).toBeTruthy();
    expect(screen.queryByRole("grid")).toBeNull();
  });

  it("falls back to the error's message when it carries no status", async () => {
    authedJson.mockRejectedValue(new Error("Network unreachable"));
    mount();
    const alert = await screen.findByRole("alert");
    expect(alert.textContent).toContain("Couldn't load the settings. Network unreachable");
  });

  it("Try again refetches, and the rows replace the error", async () => {
    authedJson.mockRejectedValueOnce(new AuthHttpError(503, "Service Unavailable"));
    mount();
    const alert = await screen.findByRole("alert");
    fireEvent.click(within(alert).getByRole("button", { name: "Try again" }));
    expect(await screen.findByText("Search index interval")).toBeTruthy();
    expect(authedJson).toHaveBeenCalledTimes(2);
    expect(screen.queryByText(/Couldn't load the settings\. The backend/)).toBeNull();
  });
});

describe("grouping", () => {
  it("puts a header before each group, in the map's order, unknown ids last", async () => {
    mount();
    await loaded();
    expect(groupHeaders()).toEqual([
      "Background jobs",
      "Integrations",
      "Usage",
      "Chat",
      "Model catalog",
      "Request limits",
      "Web search",
      "mystery",
    ]);
  });

  it("keeps registry order inside a group", async () => {
    mount();
    await loaded();
    const rows = screen.getAllByRole("row").map((r) => r.textContent ?? "");
    const first = rows.findIndex((t) => t.includes("Search index interval"));
    const second = rows.findIndex((t) => t.includes("Visitor chat cleanup interval"));
    expect(first).toBeGreaterThan(-1);
    expect(second).toBe(first + 1);
  });

  it("offers no column sort", async () => {
    mount();
    await loaded();
    const headers = screen.getAllByRole("columnheader");
    for (const header of headers) expect(within(header).queryByRole("button")).toBeNull();
  });
});

describe("the columns", () => {
  it("stacks the label, the key and the description in the Setting cell", async () => {
    mount();
    await loaded();
    const r = rowOf("Search index interval");
    expect(within(r).getByText("jobs.semanticIndexIntervalMs")).toBeTruthy();
    expect(within(r).getByText("How often changed rows are embedded for search.")).toBeTruthy();
  });

  it("formats a duration as words, bold when changed", async () => {
    mount();
    await loaded();
    const r = rowOf("Search index interval");
    const value = within(r).getByText("1 minute");
    expect(value.className).toContain("font-semibold");
    expect(within(r).getByText("5 minutes")).toBeTruthy();
    expect(within(r).getByText("Changed")).toBeTruthy();
  });

  it("leaves an unchanged value plain and badges it Default", async () => {
    mount();
    await loaded();
    const r = rowOf("Visitor chat cleanup interval");
    const values = within(r).getAllByText("1 hour");
    expect(values).toHaveLength(2);
    expect(values[0]!.className).not.toContain("font-semibold");
    expect(within(r).getByText("Default")).toBeTruthy();
  });

  it("groups an integer's digits", async () => {
    mount();
    await loaded();
    expect(within(rowOf("Extra models")).getAllByText("1,000")).toHaveLength(2);
  });

  it("reads null on a nullable integer as No cap", async () => {
    mount();
    await loaded();
    const r = rowOf("Daily request cap");
    expect(within(r).getByText("No cap")).toBeTruthy();
    expect(within(r).getByText("25,000")).toBeTruthy();
  });

  it("reads a boolean as On or Off", async () => {
    mount();
    await loaded();
    const r = rowOf("Sync integrations");
    expect(within(r).getByText("Off")).toBeTruthy();
    expect(within(r).getByText("On")).toBeTruthy();
  });

  it("reads a choice by its label", async () => {
    mount();
    await loaded();
    expect(within(rowOf("Model with no known price")).getAllByText("Charge the ceiling price")).toHaveLength(2);
  });

  it("reads empty text as a dash", async () => {
    mount();
    await loaded();
    expect(within(rowOf("Mystery thing")).getAllByText("—")).toHaveLength(2);
  });

  it("masks a set secret, shows its default as Not set and badges it Set", async () => {
    mount();
    await loaded();
    const r = rowOf("Web search API key");
    expect(within(r).getByText("••••••••")).toBeTruthy();
    expect(within(r).getByText("Not set")).toBeTruthy();
    expect(within(r).getByText("Set")).toBeTruthy();
  });

  it("shows an unset secret as Not set twice and badges it Default", async () => {
    settings = registry().map((s) =>
      s.type === "secret" ? { ...s, isSet: false, isDefault: true } : s,
    );
    mount();
    await loaded();
    const r = rowOf("Web search API key");
    expect(within(r).getAllByText("Not set")).toHaveLength(2);
    expect(within(r).getByText("Default")).toBeTruthy();
  });
});

describe("search", () => {
  const search = (term: string) =>
    fireEvent.change(screen.getByLabelText("Filter hub settings"), { target: { value: term } });

  it("matches the description", async () => {
    mount();
    await loaded();
    search("embedded");
    expect(screen.getByText("Search index interval")).toBeTruthy();
    expect(screen.queryByText("Chat size limit")).toBeNull();
  });

  it("matches the key", async () => {
    mount();
    await loaded();
    search("maxParticipants");
    expect(screen.getByText("Chat size limit")).toBeTruthy();
    expect(screen.queryByText("Search index interval")).toBeNull();
  });

  it("matches the group label", async () => {
    mount();
    await loaded();
    search("Background jobs");
    expect(screen.getByText("Search index interval")).toBeTruthy();
    expect(screen.getByText("Visitor chat cleanup interval")).toBeTruthy();
    expect(screen.queryByText("Chat size limit")).toBeNull();
  });

  it("says so when nothing matches", async () => {
    mount();
    await loaded();
    search("zzz-no-such-setting");
    expect(screen.getByText("No settings match these filters.")).toBeTruthy();
  });
});

describe("facets", () => {
  it("State narrows to the changed settings", async () => {
    mount();
    await loaded();
    fireEvent.click(screen.getByRole("button", { name: /^State/ }));
    fireEvent.click(screen.getByRole("checkbox", { name: "Changed" }));
    expect(screen.getByText("Search index interval")).toBeTruthy();
    expect(screen.queryByText("Web search API key")).toBeNull();
    expect(screen.queryByText("Visitor chat cleanup interval")).toBeNull();
    expect(screen.queryByText("Model with no known price")).toBeNull();
  });

  it("State offers Set for a stored secret, the same word as its badge", async () => {
    mount();
    await loaded();
    fireEvent.click(screen.getByRole("button", { name: /^State/ }));
    fireEvent.click(screen.getByRole("checkbox", { name: "Set" }));
    expect(screen.getByText("Web search API key")).toBeTruthy();
    expect(screen.queryByText("Search index interval")).toBeNull();
    expect(screen.queryByText("Visitor chat cleanup interval")).toBeNull();
  });

  it("Group offers the group labels present and narrows to one", async () => {
    mount();
    await loaded();
    fireEvent.click(screen.getByRole("button", { name: /^Group/ }));
    expect(screen.getByRole("checkbox", { name: "Background jobs" })).toBeTruthy();
    expect(screen.getByRole("checkbox", { name: "mystery" })).toBeTruthy();
    expect(screen.queryByRole("checkbox", { name: "Games" })).toBeNull();
    fireEvent.click(screen.getByRole("checkbox", { name: "Usage" }));
    expect(screen.getByText("Model with no known price")).toBeTruthy();
    expect(screen.queryByText("Search index interval")).toBeNull();
  });
});

describe("Edit", () => {
  it("is enabled with exactly one row selected", async () => {
    mount();
    await loaded();
    expect(button("Edit").disabled).toBe(true);
    select("Search index interval");
    expect(button("Edit").disabled).toBe(false);
    select("Chat size limit");
    expect(button("Edit").disabled).toBe(true);
  });

  it("opens the dialog for the selected setting", async () => {
    mount();
    await loaded();
    select("Chat size limit");
    fireEvent.click(button("Edit"));
    const dialog = await screen.findByRole("dialog");
    expect(within(dialog).getByRole("heading", { name: "Chat size limit" })).toBeTruthy();
    expect((within(dialog).getByLabelText("Value") as HTMLInputElement).value).toBe("64");
  });

  it("opens on a double-click of the row", async () => {
    mount();
    await loaded();
    fireEvent.doubleClick(rowOf("Search index interval"));
    const dialog = await screen.findByRole("dialog");
    expect(within(dialog).getByRole("heading", { name: "Search index interval" })).toBeTruthy();
  });

  it("saves through the item path and closes", async () => {
    mount();
    await loaded();
    select("Chat size limit");
    fireEvent.click(button("Edit"));
    const dialog = await screen.findByRole("dialog");
    fireEvent.change(within(dialog).getByLabelText("Value"), { target: { value: "100" } });
    fireEvent.click(within(dialog).getByRole("button", { name: "Save" }));
    await waitFor(() =>
      expect(authedJson).toHaveBeenCalledWith("/api/admin/hub-settings/chat.maxParticipants", {
        method: "PUT",
        body: JSON.stringify({ value: 100 }),
      }),
    );
    await waitFor(() => expect(screen.queryByRole("dialog")).toBeNull());
  });
});

describe("Reset to default", () => {
  it("is disabled when no selected row is changed", async () => {
    mount();
    await loaded();
    expect(button("Reset to default").disabled).toBe(true);
    select("Visitor chat cleanup interval");
    expect(button("Reset to default").disabled).toBe(true);
  });

  it("is enabled by a changed row", async () => {
    mount();
    await loaded();
    select("Search index interval");
    expect(button("Reset to default").disabled).toBe(false);
  });

  it("is enabled by a set secret", async () => {
    mount();
    await loaded();
    select("Web search API key");
    expect(button("Reset to default").disabled).toBe(false);
  });

  it("DELETEs only the changed rows of the selection, behind a progress modal", async () => {
    mount();
    await loaded();
    select("Search index interval");
    select("Visitor chat cleanup interval");
    select("Web search API key");
    fireEvent.click(button("Reset to default"));
    expect(await screen.findByText("Resetting settings")).toBeTruthy();
    await waitFor(() => {
      expect(authedJson).toHaveBeenCalledWith(
        "/api/admin/hub-settings/jobs.semanticIndexIntervalMs",
        { method: "DELETE" },
      );
      expect(authedJson).toHaveBeenCalledWith("/api/admin/hub-settings/webSearch.apiKey", {
        method: "DELETE",
      });
    });
    expect(authedJson).not.toHaveBeenCalledWith(
      "/api/admin/hub-settings/jobs.visitorChatReapIntervalMs",
      { method: "DELETE" },
    );
  });
});

describe("a batch reset", () => {
  it("refreshes the list once at the end, not after every item", async () => {
    mount();
    await loaded();
    select("Search index interval");
    select("Web search API key");
    fireEvent.click(button("Reset to default"));
    await waitFor(() => {
      expect(authedJson).toHaveBeenCalledWith("/api/admin/hub-settings/webSearch.apiKey", {
        method: "DELETE",
      });
    });
    const listGets = () => authedJson.mock.calls.filter(([url, init]) => url === LIST && !init?.method);
    await waitFor(() => expect(listGets()).toHaveLength(2));
    await new Promise((resolve) => setTimeout(resolve, 50));
    expect(listGets()).toHaveLength(2);
  });
});
