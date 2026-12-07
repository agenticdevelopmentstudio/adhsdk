// @vitest-environment jsdom
import { afterEach, beforeEach, describe, expect, it, vi } from "vitest";
import { QueryClient, QueryClientProvider } from "@tanstack/react-query";
import { cleanup, fireEvent, render, screen, waitFor, within } from "@testing-library/react";
import { AuthHttpError } from "@adh-sdk/auth/client";
import type { HubSetting } from "@adh-sdk/adh-admin-api/hub-settings";

// The real hooks run against a mocked transport: the list is one `authedJson` GET, and the
// writes are `authedJson` PUT/DELETE on the item path.
const { authedJson } = vi.hoisted(() => ({ authedJson: vi.fn() }));
vi.mock("@adh-sdk/auth/client", async (importOriginal) => ({
  ...(await importOriginal<typeof import("@adh-sdk/auth/client")>()),
  authedJson,
}));
vi.mock("next/navigation", () => ({ useRouter: () => ({ push: vi.fn() }) }));

import { HubConfigGroupPane } from "./HubConfigPane";
import { HubSettingsPane } from "./TopicOverviewPanes";
import { HUB_CONFIG_OVERVIEW, HUB_CONFIG_SUBTOPICS, type HubConfigSubtopicId } from "../adminTopics";

const LIST = "/api/admin/hub-settings";

const row = (over: Partial<HubSetting> & Pick<HubSetting, "key" | "group" | "label" | "type">): HubSetting => ({
  description: "",
  isDefault: true,
  updatedAt: null,
  updatedBy: null,
  ...over,
});

// Deliberately NOT in group order: each group's page takes its own rows, in registry order.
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
      key: "webSearch.apiUrl",
      group: "webSearch",
      label: "Search API URL",
      description: "Where the MCP web search provider is.",
      type: "text",
      value: "https://search.example",
      default: "https://search.example",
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

function mount(page: HubConfigSubtopicId) {
  const client = new QueryClient({ defaultOptions: { queries: { retry: false } } });
  return render(
    <QueryClientProvider client={client}>
      <HubConfigGroupPane page={page} />
    </QueryClientProvider>,
  );
}

/** Mount one group's page and wait for one of its settings to show. */
async function open(page: HubConfigSubtopicId, label: string) {
  mount(page);
  await screen.findByText(label);
}

const labelOf = (page: string) => HUB_CONFIG_SUBTOPICS.find((p) => p.id === page)!.label;

/** The rendered row holding `text`. */
function rowOf(text: string): HTMLElement {
  return screen.getByText(text).closest('[role="row"]') as HTMLElement;
}

/** The keys of the settings the list shows, in order. */
function shownKeys(): string[] {
  return settings
    .map((s) => s.key)
    .filter((key) => screen.queryByText(key) !== null)
    .sort(
      (a, b) =>
        screen.getAllByRole("row").findIndex((r) => r.textContent?.includes(a)) -
        screen.getAllByRole("row").findIndex((r) => r.textContent?.includes(b)),
    );
}

describe("the hub's Settings topic itself", () => {
  it("renders nothing at /hub/settings: the rail's overview fills the detail there", () => {
    const { container } = render(<HubSettingsPane />);
    expect(container.innerHTML).toBe("");
  });
});

describe("a group's page", () => {
  it("is titled with the group's label and carries the section's intro", async () => {
    await open("jobs", "Search index interval");
    expect(screen.getAllByText("Background jobs").length).toBeGreaterThan(0);
    expect(screen.getByText(HUB_CONFIG_OVERVIEW)).toBeTruthy();
    expect(screen.getByText(/A change takes effect within 30 seconds, with no deploy\./)).toBeTruthy();
  });

  it("draws three skeleton bars while the first load is in flight", () => {
    authedJson.mockImplementation(() => new Promise(() => {}));
    mount("jobs");
    expect(screen.getAllByText("Background jobs").length).toBeGreaterThan(0);
    expect(document.querySelectorAll('[data-slot="skeleton"]')).toHaveLength(3);
    expect(screen.queryByRole("grid")).toBeNull();
  });

  // The criterion: every group's page lists that group's settings and no other group's.
  it.each(HUB_CONFIG_SUBTOPICS.filter((p) => p.id !== "general").map((p) => [p.id, p.group] as const))(
    "%s shows only the %s group's settings",
    async (page, group) => {
      mount(page);
      const own = settings.filter((s) => s.group === group);
      if (own.length > 0) await screen.findByText(own[0]!.label);
      else await screen.findByText("No settings in this group.");
      expect(shownKeys().sort()).toEqual(own.map((s) => s.key).sort());
    },
  );

  it("General shows its own settings and those of a group the console has no page for", async () => {
    await open("general", "Mystery thing");
    expect(shownKeys()).toEqual(["mystery.thing"]);
  });

  // The page's URL segment is kebab-case; the backend's group id it shows is not.
  it("web-search shows the backend's webSearch group", async () => {
    await open("web-search", "Web search API key");
    expect(shownKeys().sort()).toEqual(["webSearch.apiKey", "webSearch.apiUrl"]);
  });

  it("keeps registry order", async () => {
    await open("jobs", "Search index interval");
    expect(shownKeys()).toEqual(["jobs.semanticIndexIntervalMs", "jobs.visitorChatReapIntervalMs"]);
  });

  it("draws no group headers and offers no Group filter inside one group", async () => {
    await open("jobs", "Search index interval");
    expect(document.querySelectorAll("[data-group-header]")).toHaveLength(0);
    expect(screen.queryByRole("button", { name: /^Group/ })).toBeNull();
  });

  it("says so when the group has no settings", async () => {
    mount("games");
    expect(await screen.findByText("No settings in this group.")).toBeTruthy();
  });

  it("offers no column sort", async () => {
    await open("jobs", "Search index interval");
    const headers = screen.getAllByRole("columnheader");
    for (const header of headers) expect(within(header).queryByRole("button")).toBeNull();
  });
});

describe("a failed load with no rows", () => {
  it("says the backend's status and offers Try again in place of the list", async () => {
    authedJson.mockRejectedValue(new AuthHttpError(503, "Service Unavailable"));
    mount("jobs");
    const alert = await screen.findByRole("alert");
    expect(alert.textContent).toContain("Couldn't load the settings. The backend answered 503.");
    expect(within(alert).getByRole("button", { name: "Try again" })).toBeTruthy();
    expect(screen.queryByRole("grid")).toBeNull();
  });

  it("falls back to the error's message when it carries no status", async () => {
    authedJson.mockRejectedValue(new Error("Network unreachable"));
    mount("jobs");
    const alert = await screen.findByRole("alert");
    expect(alert.textContent).toContain("Couldn't load the settings. Network unreachable");
  });

  it("Try again refetches, and the rows replace the error", async () => {
    authedJson.mockRejectedValueOnce(new AuthHttpError(503, "Service Unavailable"));
    mount("jobs");
    const alert = await screen.findByRole("alert");
    fireEvent.click(within(alert).getByRole("button", { name: "Try again" }));
    expect(await screen.findByText("Search index interval")).toBeTruthy();
    expect(authedJson).toHaveBeenCalledTimes(2);
    expect(screen.queryByText(/Couldn't load the settings\. The backend/)).toBeNull();
  });
});

describe("the columns", () => {
  it("stacks the label, the key and the description in the Setting cell", async () => {
    await open("jobs", "Search index interval");
    const r = rowOf("Search index interval");
    expect(within(r).getByText("jobs.semanticIndexIntervalMs")).toBeTruthy();
    expect(within(r).getByText("How often changed rows are embedded for search.")).toBeTruthy();
  });

  it("formats a duration as words, bold when changed", async () => {
    await open("jobs", "Search index interval");
    const r = rowOf("Search index interval");
    const value = within(r).getByText("1 minute");
    expect(value.className).toContain("font-semibold");
    expect(within(r).getByText("5 minutes")).toBeTruthy();
    expect(within(r).getByText("Changed")).toBeTruthy();
  });

  it("leaves an unchanged value plain and badges it Default", async () => {
    await open("jobs", "Visitor chat cleanup interval");
    const r = rowOf("Visitor chat cleanup interval");
    const values = within(r).getAllByText("1 hour");
    expect(values).toHaveLength(2);
    expect(values[0]!.className).not.toContain("font-semibold");
    expect(within(r).getByText("Default")).toBeTruthy();
  });

  it("groups an integer's digits", async () => {
    await open("catalog", "Extra models");
    expect(within(rowOf("Extra models")).getAllByText("1,000")).toHaveLength(2);
  });

  it("reads null on a nullable integer as No cap", async () => {
    await open("limits", "Daily request cap");
    const r = rowOf("Daily request cap");
    expect(within(r).getByText("No cap")).toBeTruthy();
    expect(within(r).getByText("25,000")).toBeTruthy();
  });

  it("reads a boolean as On or Off", async () => {
    await open("integrations", "Sync integrations");
    const r = rowOf("Sync integrations");
    expect(within(r).getByText("Off")).toBeTruthy();
    expect(within(r).getByText("On")).toBeTruthy();
  });

  it("reads a choice by its label", async () => {
    await open("usage", "Model with no known price");
    expect(within(rowOf("Model with no known price")).getAllByText("Charge the ceiling price")).toHaveLength(2);
  });

  it("reads empty text as a dash", async () => {
    await open("general", "Mystery thing");
    expect(within(rowOf("Mystery thing")).getAllByText("—")).toHaveLength(2);
  });

  it("masks a set secret, shows its default as Not set and badges it Set", async () => {
    await open("web-search", "Web search API key");
    const r = rowOf("Web search API key");
    expect(within(r).getByText("••••••••")).toBeTruthy();
    expect(within(r).getByText("Not set")).toBeTruthy();
    expect(within(r).getByText("Set")).toBeTruthy();
  });

  it("shows an unset secret as Not set twice and badges it Default", async () => {
    settings = registry().map((s) =>
      s.type === "secret" ? { ...s, isSet: false, isDefault: true } : s,
    );
    await open("web-search", "Web search API key");
    const r = rowOf("Web search API key");
    expect(within(r).getAllByText("Not set")).toHaveLength(2);
    expect(within(r).getByText("Default")).toBeTruthy();
  });
});

describe("search, within the group", () => {
  const search = (group: string, term: string) =>
    fireEvent.change(screen.getByLabelText(`Filter ${labelOf(group).toLowerCase()} settings`), {
      target: { value: term },
    });

  it("matches the description", async () => {
    await open("jobs", "Search index interval");
    search("jobs", "embedded");
    expect(screen.getByText("Search index interval")).toBeTruthy();
    expect(screen.queryByText("Visitor chat cleanup interval")).toBeNull();
  });

  it("matches the key", async () => {
    await open("jobs", "Search index interval");
    search("jobs", "visitorChatReap");
    expect(screen.getByText("Visitor chat cleanup interval")).toBeTruthy();
    expect(screen.queryByText("Search index interval")).toBeNull();
  });

  it("never reaches another group's settings", async () => {
    await open("jobs", "Search index interval");
    search("jobs", "maxParticipants");
    expect(screen.queryByText("Chat size limit")).toBeNull();
    expect(screen.getByText("No settings match these filters.")).toBeTruthy();
  });
});

describe("the State filter", () => {
  it("narrows to the changed settings", async () => {
    await open("jobs", "Search index interval");
    fireEvent.click(screen.getByRole("button", { name: /^State/ }));
    fireEvent.click(screen.getByRole("checkbox", { name: "Changed" }));
    expect(screen.getByText("Search index interval")).toBeTruthy();
    expect(screen.queryByText("Visitor chat cleanup interval")).toBeNull();
  });

  it("offers Set for a stored secret, the same word as its badge", async () => {
    await open("web-search", "Web search API key");
    fireEvent.click(screen.getByRole("button", { name: /^State/ }));
    fireEvent.click(screen.getByRole("checkbox", { name: "Set" }));
    expect(screen.getByText("Web search API key")).toBeTruthy();
    expect(screen.queryByText("Search API URL")).toBeNull();
  });
});

describe("opening a setting", () => {
  it("has no selection checkboxes and no bulk buttons", async () => {
    await open("jobs", "Search index interval");
    expect(screen.queryByRole("checkbox", { name: /^Select / })).toBeNull();
    expect(screen.queryByRole("button", { name: "Edit" })).toBeNull();
    expect(screen.queryByRole("button", { name: "Reset to default" })).toBeNull();
  });

  it("says how to change a setting", async () => {
    await open("jobs", "Search index interval");
    expect(screen.getByText(/Click a setting to change it or put it back to its default\./)).toBeTruthy();
  });

  it("opens the dialog on a single click of the row", async () => {
    await open("chat", "Chat size limit");
    fireEvent.click(rowOf("Chat size limit"));
    const dialog = await screen.findByRole("dialog");
    expect(within(dialog).getByRole("heading", { name: "Chat size limit" })).toBeTruthy();
    expect((within(dialog).getByLabelText("Value") as HTMLInputElement).value).toBe("64");
  });

  it("opens the dialog on Enter from the focused row", async () => {
    await open("jobs", "Search index interval");
    const r = rowOf("Search index interval");
    expect(r.tabIndex).toBe(0);
    fireEvent.keyDown(r, { key: "Enter" });
    const dialog = await screen.findByRole("dialog");
    expect(within(dialog).getByRole("heading", { name: "Search index interval" })).toBeTruthy();
  });

  it("saves through the item path and closes", async () => {
    await open("chat", "Chat size limit");
    fireEvent.click(rowOf("Chat size limit"));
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
