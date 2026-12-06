// @vitest-environment jsdom
// The insight API layer at the `authedJson` boundary: every report goes to its legacy admin
// route (`/api/usage/insight/*`) with the documented query string, every price-table write
// sends the legacy method and the camelCase body, every legacy (camelCase) answer comes back
// in the snake_case shape the console reads, and a write invalidates every insight read (a
// rate change re-prices all of them).
import { beforeEach, describe, expect, it, vi } from "vitest";
import type { ReactNode } from "react";
import { QueryClient, QueryClientProvider } from "@tanstack/react-query";
import { renderHook, waitFor } from "@testing-library/react";

const { authedJson } = vi.hoisted(() => ({ authedJson: vi.fn() }));
vi.mock("../http", () => ({ authedJson }));

import {
  INSIGHT_QUERY_KEY,
  insightApi,
  useBreakdown,
  useBreakdownDetail,
  useCreateFixedCost,
  useCreateRate,
  useDeleteFixedCost,
  useDeleteRate,
  useFixedCosts,
  useInsightItems,
  useInsightOverview,
  useRates,
  useRunRate,
  useUpdateFixedCost,
  useUpdateRate,
} from "../insight";

const range = { from: "2026-09-01", to: "2026-09-30" };
const KEY = "0b7c1b1e-7a3f-4c1e-9a55-2f1d2c3b4a59";

// ── Legacy fixtures: the camelCase shapes of openapi.admin.json ─────────────

const llmTokensWire = { input: 10, output: 20, cacheRead: 3, cacheWrite: 4, reasoning: 5 };
const llmTokens = { input: 10, output: 20, cache_read: 3, cache_write: 4, reasoning: 5 };

const runRateWire = {
  month: "2026-09",
  elapsedDays: 5,
  daysInMonth: 30,
  directToDateMicros: 1_000,
  fixedMonthMicros: 20_000_000,
  projectedMonthMicros: 20_006_000,
  unpricedItems: 1,
  byCategory: [{ category: "llm", directMicros: 1_000 }],
};

const itemWire = {
  category: "llm",
  provider: "anthropic",
  sku: "claude-x",
  quantities: { input_tokens: 100, output_tokens: 50 },
  capturedMicros: 300,
  costMicros: null,
  source: "mixed" as const,
  unpricedLines: 2,
  lines: 7,
  rates: [
    {
      category: "llm",
      provider: "anthropic",
      sku: "claude-x",
      quantityKey: "input_tokens",
      microsPerUnit: "3",
      effectiveFrom: "2026-09-10",
    },
  ],
};
const item = {
  category: "llm",
  provider: "anthropic",
  sku: "claude-x",
  quantities: { input_tokens: 100, output_tokens: 50 },
  captured_micros: 300,
  cost_micros: null,
  source: "mixed",
  unpriced_lines: 2,
  lines: 7,
  rates: [
    {
      category: "llm",
      provider: "anthropic",
      sku: "claude-x",
      quantity_key: "input_tokens",
      micros_per_unit: "3",
      effective_from: "2026-09-10",
    },
  ],
};

const itemsWire = { from: range.from, to: range.to, items: [itemWire] };

const overviewWire = {
  interval: "week" as const,
  points: [
    {
      start: "2026-08-31",
      requests: 12,
      bytesIn: 1_024,
      bytesOut: 2_048,
      serverMs: 30,
      dbMs: 9,
      llmTokens: llmTokensWire,
      embeddings: 1,
      emails: 2,
      smsSegments: 3,
      storageOps: 4,
      directMicros: 500,
      unpricedLines: 0,
    },
  ],
};

const breakdownWire = {
  by: "persona" as const,
  total: 1,
  fixedMicros: 20_000_000,
  rows: [
    {
      key: KEY,
      label: "Ada",
      requests: 12,
      serverMs: 30,
      dbMs: 9,
      llmTokens: llmTokensWire,
      directMicros: null,
      hostingShareMicros: 77,
      estimatedMicros: 77,
      unpricedLines: 1,
    },
  ],
};

const detailWire = {
  by: "user" as const,
  key: KEY,
  label: "ada",
  items: [itemWire],
  daily: [{ day: "2026-09-01", directMicros: 12, unpricedLines: 0, requests: 3 }],
};

const CREATED_ISO = "2026-09-01T00:00:00.000Z";
const UPDATED_ISO = "2026-09-02T00:00:00.000Z";
const CREATED_UNIX = Date.parse(CREATED_ISO) / 1000;
const UPDATED_UNIX = Date.parse(UPDATED_ISO) / 1000;

const rateWire = {
  id: "r1",
  category: "llm" as const,
  provider: "anthropic",
  sku: "claude-x",
  quantityKey: "input_tokens",
  microsPerUnit: "3",
  effectiveFrom: "2026-09-01",
  note: "list price",
  createdAt: CREATED_ISO,
  createdByUserId: null,
};
const rate = {
  object: "usage.rate",
  id: "r1",
  category: "llm",
  provider: "anthropic",
  sku: "claude-x",
  quantity_key: "input_tokens",
  micros_per_unit: "3",
  effective_from: "2026-09-01",
  note: "list price",
  created: CREATED_UNIX,
  created_by_user_id: null,
};

const fixedCostWire = {
  id: "f1",
  provider: "railway",
  label: "Hosting",
  monthlyMicros: 20_000_000,
  effectiveFrom: "2026-09-01",
  effectiveTo: null,
  note: "",
  createdAt: CREATED_ISO,
  updatedAt: UPDATED_ISO,
};
const fixedCost = {
  object: "usage.fixed_cost",
  id: "f1",
  provider: "railway",
  label: "Hosting",
  monthly_micros: 20_000_000,
  effective_from: "2026-09-01",
  effective_to: null,
  note: "",
  created: CREATED_UNIX,
  updated: UPDATED_UNIX,
};

/** Answer each legacy route with its fixture, the way the backend would. */
function legacyBackend(url: string, init?: { method?: string }): unknown {
  const method = init?.method ?? "GET";
  const path = url.split("?")[0]!;
  if (path === "/api/usage/insight/run-rate") return runRateWire;
  if (path === "/api/usage/insight/items") return itemsWire;
  if (path === "/api/usage/insight/overview") return overviewWire;
  if (path === "/api/usage/insight/breakdown") return breakdownWire;
  if (path.startsWith("/api/usage/insight/breakdown/")) return detailWire;
  if (path.startsWith("/api/usage/rates")) {
    if (method === "GET") return { rows: [rateWire] };
    if (method === "DELETE") return { ok: true };
    return rateWire;
  }
  if (path.startsWith("/api/usage/fixed-costs")) {
    if (method === "GET") return { rows: [fixedCostWire] };
    if (method === "DELETE") return { ok: true };
    return fixedCostWire;
  }
  throw new Error(`unexpected ${method} ${url}`);
}

beforeEach(() => {
  authedJson.mockReset();
  authedJson.mockImplementation(async (url: string, init?: { method?: string }) =>
    legacyBackend(url, init),
  );
});

function harness() {
  const client = new QueryClient({ defaultOptions: { queries: { retry: false } } });
  const wrapper = ({ children }: { children: ReactNode }) => (
    <QueryClientProvider client={client}>{children}</QueryClientProvider>
  );
  return { client, wrapper };
}

describe("each admin call goes to its legacy route, with the legacy method", () => {
  it.each<[name: string, call: () => Promise<unknown>, url: string, method: string]>([
    ["runRate", () => insightApi.runRate("2026-09"), "/api/usage/insight/run-rate?month=2026-09", "GET"],
    ["items", () => insightApi.items(range), "/api/usage/insight/items?from=2026-09-01&to=2026-09-30", "GET"],
    [
      "overview",
      () => insightApi.overview(range),
      "/api/usage/insight/overview?from=2026-09-01&to=2026-09-30",
      "GET",
    ],
    [
      "breakdown",
      () => insightApi.breakdown({ ...range, by: "organization" }),
      "/api/usage/insight/breakdown?from=2026-09-01&to=2026-09-30&by=organization",
      "GET",
    ],
    [
      "breakdownDetail",
      () => insightApi.breakdownDetail("user", KEY, range),
      `/api/usage/insight/breakdown/user/${KEY}?from=2026-09-01&to=2026-09-30`,
      "GET",
    ],
    ["rates", () => insightApi.rates(), "/api/usage/rates", "GET"],
    [
      "createRate",
      () =>
        insightApi.createRate({
          category: "llm",
          provider: "p",
          sku: "s",
          quantity_key: "k",
          micros_per_unit: "1",
        }),
      "/api/usage/rates",
      "POST",
    ],
    ["updateRate", () => insightApi.updateRate("r1", { note: "n" }), "/api/usage/rates/r1", "PATCH"],
    ["deleteRate", () => insightApi.deleteRate("r1"), "/api/usage/rates/r1", "DELETE"],
    ["fixedCosts", () => insightApi.fixedCosts(), "/api/usage/fixed-costs", "GET"],
    [
      "createFixedCost",
      () =>
        insightApi.createFixedCost({
          provider: "p",
          label: "l",
          monthly_micros: 1,
          effective_from: "2026-09-01",
        }),
      "/api/usage/fixed-costs",
      "POST",
    ],
    [
      "updateFixedCost",
      () => insightApi.updateFixedCost("f1", { label: "l" }),
      "/api/usage/fixed-costs/f1",
      "PATCH",
    ],
    ["deleteFixedCost", () => insightApi.deleteFixedCost("f1"), "/api/usage/fixed-costs/f1", "DELETE"],
  ])("%s", async (_name, call, url, method) => {
    await call();
    expect(authedJson).toHaveBeenCalledTimes(1);
    const [calledUrl, init] = authedJson.mock.calls[0]! as [string, { method?: string } | undefined];
    expect(calledUrl).toBe(url);
    expect(calledUrl.startsWith("/api/v1/")).toBe(false);
    expect(init?.method ?? "GET").toBe(method);
  });
});

describe("insightApi reports", () => {
  it("run rate: the month as a query param, the answer snake_cased", async () => {
    await expect(insightApi.runRate("2026-09")).resolves.toEqual({
      month: "2026-09",
      elapsed_days: 5,
      days_in_month: 30,
      direct_to_date_micros: 1_000,
      fixed_month_micros: 20_000_000,
      projected_month_micros: 20_006_000,
      unpriced_items: 1,
      by_category: [{ category: "llm", direct_micros: 1_000 }],
    });
    expect(authedJson).toHaveBeenCalledWith("/api/usage/insight/run-rate?month=2026-09");
  });

  it("items: the range; each item and its rates snake_cased, quantity keys untouched", async () => {
    await expect(insightApi.items(range)).resolves.toEqual({
      from: range.from,
      to: range.to,
      items: [item],
    });
    expect(authedJson).toHaveBeenCalledWith(
      "/api/usage/insight/items?from=2026-09-01&to=2026-09-30",
    );
  });

  it("overview: the range, with the interval only when given; points snake_cased", async () => {
    await expect(insightApi.overview(range, "week")).resolves.toEqual({
      interval: "week",
      points: [
        {
          start: "2026-08-31",
          requests: 12,
          bytes_in: 1_024,
          bytes_out: 2_048,
          server_ms: 30,
          db_ms: 9,
          llm_tokens: llmTokens,
          embeddings: 1,
          emails: 2,
          sms_segments: 3,
          storage_ops: 4,
          direct_micros: 500,
          unpriced_lines: 0,
        },
      ],
    });
    expect(authedJson).toHaveBeenLastCalledWith(
      "/api/usage/insight/overview?from=2026-09-01&to=2026-09-30&interval=week",
    );
    await insightApi.overview(range);
    expect(authedJson).toHaveBeenLastCalledWith(
      "/api/usage/insight/overview?from=2026-09-01&to=2026-09-30",
    );
  });

  it("breakdown: range, dimension, and only the paging/sort params that are set", async () => {
    await expect(insightApi.breakdown({ ...range, by: "organization" })).resolves.toEqual({
      by: "persona",
      total: 1,
      fixed_micros: 20_000_000,
      rows: [
        {
          key: KEY,
          label: "Ada",
          requests: 12,
          server_ms: 30,
          db_ms: 9,
          llm_tokens: llmTokens,
          direct_micros: null,
          hosting_share_micros: 77,
          estimated_micros: 77,
          unpriced_lines: 1,
        },
      ],
    });
    expect(authedJson).toHaveBeenLastCalledWith(
      "/api/usage/insight/breakdown?from=2026-09-01&to=2026-09-30&by=organization",
    );
    await insightApi.breakdown({ ...range, by: "persona", sort: "estimated", limit: 25, offset: 50 });
    expect(authedJson).toHaveBeenLastCalledWith(
      "/api/usage/insight/breakdown?from=2026-09-01&to=2026-09-30&by=persona&sort=estimated&limit=25&offset=50",
    );
  });

  it("breakdown detail: dimension and key in the path, range in the query", async () => {
    await expect(insightApi.breakdownDetail("user", KEY, range)).resolves.toEqual({
      by: "user",
      key: KEY,
      label: "ada",
      items: [item],
      daily: [{ day: "2026-09-01", direct_micros: 12, unpriced_lines: 0, requests: 3 }],
    });
    expect(authedJson).toHaveBeenCalledWith(
      `/api/usage/insight/breakdown/user/${KEY}?from=2026-09-01&to=2026-09-30`,
    );
  });
});

describe("insightApi price tables", () => {
  it("lists read the whole legacy table (`{ rows }`), each row snake_cased with unix stamps", async () => {
    await expect(insightApi.rates()).resolves.toEqual([rate]);
    expect(authedJson).toHaveBeenLastCalledWith("/api/usage/rates");

    await expect(insightApi.fixedCosts()).resolves.toEqual([fixedCost]);
    expect(authedJson).toHaveBeenLastCalledWith("/api/usage/fixed-costs");
  });

  it("rates: POST, PATCH by id, DELETE by id, with camelCase bodies", async () => {
    const body = {
      category: "llm" as const,
      provider: "anthropic",
      sku: "claude-x",
      quantity_key: "input_tokens",
      micros_per_unit: "3",
    };
    await expect(insightApi.createRate(body)).resolves.toEqual(rate);
    expect(authedJson).toHaveBeenLastCalledWith("/api/usage/rates", {
      method: "POST",
      body: JSON.stringify({
        category: "llm",
        provider: "anthropic",
        sku: "claude-x",
        quantityKey: "input_tokens",
        microsPerUnit: "3",
      }),
    });
    await expect(insightApi.updateRate("r1", { micros_per_unit: "2.5" })).resolves.toEqual(rate);
    expect(authedJson).toHaveBeenLastCalledWith("/api/usage/rates/r1", {
      method: "PATCH",
      body: JSON.stringify({ microsPerUnit: "2.5" }),
    });
    await expect(insightApi.deleteRate("r1")).resolves.toEqual({
      id: "r1",
      object: "usage.rate",
      deleted: true,
    });
    expect(authedJson).toHaveBeenLastCalledWith("/api/usage/rates/r1", { method: "DELETE" });
  });

  it("fixed costs: POST, PATCH by id, DELETE by id, with camelCase bodies", async () => {
    const body = {
      provider: "railway",
      label: "Hosting",
      monthly_micros: 20_000_000,
      effective_from: "2026-09-01",
    };
    await expect(insightApi.createFixedCost(body)).resolves.toEqual(fixedCost);
    expect(authedJson).toHaveBeenLastCalledWith("/api/usage/fixed-costs", {
      method: "POST",
      body: JSON.stringify({
        provider: "railway",
        label: "Hosting",
        monthlyMicros: 20_000_000,
        effectiveFrom: "2026-09-01",
      }),
    });
    // An explicit null ("still in effect") reaches the wire; an absent field does not.
    await expect(insightApi.updateFixedCost("f1", { effective_to: null })).resolves.toEqual(fixedCost);
    expect(authedJson).toHaveBeenLastCalledWith("/api/usage/fixed-costs/f1", {
      method: "PATCH",
      body: JSON.stringify({ effectiveTo: null }),
    });
    await expect(insightApi.deleteFixedCost("f1")).resolves.toEqual({
      id: "f1",
      object: "usage.fixed_cost",
      deleted: true,
    });
    expect(authedJson).toHaveBeenLastCalledWith("/api/usage/fixed-costs/f1", {
      method: "DELETE",
    });
  });
});

// Explicit row types: each hook returns its own result type, which a bare tuple array would
// unify into one (and then reject the other rows).
type QueryRow = [name: string, hook: () => { isSuccess: boolean }, url: string];
type MutationRow = [
  name: string,
  hook: () => { mutateAsync: (vars: never) => Promise<unknown> },
  vars: unknown,
];

describe("query hooks", () => {
  it.each<QueryRow>([
    ["useRunRate", () => useRunRate("2026-09"), "/api/usage/insight/run-rate?month=2026-09"],
    [
      "useInsightItems",
      () => useInsightItems(range),
      "/api/usage/insight/items?from=2026-09-01&to=2026-09-30",
    ],
    [
      "useInsightOverview",
      () => useInsightOverview(range, "month"),
      "/api/usage/insight/overview?from=2026-09-01&to=2026-09-30&interval=month",
    ],
    [
      "useBreakdown",
      () => useBreakdown({ ...range, by: "ecosystem", sort: "requests" }),
      "/api/usage/insight/breakdown?from=2026-09-01&to=2026-09-30&by=ecosystem&sort=requests",
    ],
    [
      "useBreakdownDetail",
      () => useBreakdownDetail("organization", KEY, range),
      `/api/usage/insight/breakdown/organization/${KEY}?from=2026-09-01&to=2026-09-30`,
    ],
    ["useRates", () => useRates(), "/api/usage/rates"],
    ["useFixedCosts", () => useFixedCosts(), "/api/usage/fixed-costs"],
  ])("%s fetches its URL under the insight key", async (_name, hook, url) => {
    const { client, wrapper } = harness();
    const { result } = renderHook(hook, { wrapper });
    await waitFor(() => expect(result.current.isSuccess).toBe(true));
    expect(authedJson).toHaveBeenCalledWith(url);
    const keys = client.getQueryCache().getAll().map((q) => q.queryKey);
    expect(keys).toHaveLength(1);
    expect(keys[0]!.slice(0, INSIGHT_QUERY_KEY.length)).toEqual([...INSIGHT_QUERY_KEY]);
  });

  it("useBreakdownDetail stays idle until a key is chosen", () => {
    const { wrapper } = harness();
    const { result } = renderHook(() => useBreakdownDetail("user", undefined, range), { wrapper });
    expect(result.current.fetchStatus).toBe("idle");
    expect(authedJson).not.toHaveBeenCalled();
  });
});

describe("mutation hooks invalidate every insight read", () => {
  it.each<MutationRow>([
    ["useCreateRate", () => useCreateRate(), { category: "llm", provider: "p", sku: "s", quantity_key: "k", micros_per_unit: "1" }],
    ["useUpdateRate", () => useUpdateRate(), { id: "r1", changes: { note: "n" } }],
    ["useDeleteRate", () => useDeleteRate(), "r1"],
    ["useCreateFixedCost", () => useCreateFixedCost(), { provider: "p", label: "l", monthly_micros: 1, effective_from: "2026-09-01" }],
    ["useUpdateFixedCost", () => useUpdateFixedCost(), { id: "f1", changes: { label: "l" } }],
    ["useDeleteFixedCost", () => useDeleteFixedCost(), "f1"],
  ])("%s", async (_name, hook, vars) => {
    const { client, wrapper } = harness();
    const spy = vi.spyOn(client, "invalidateQueries");
    const { result } = renderHook(hook, { wrapper });
    // Each hook takes its own variables; the table pairs them by row.
    await result.current.mutateAsync(vars as never);
    expect(spy).toHaveBeenCalledWith({ queryKey: INSIGHT_QUERY_KEY });
  });
});
