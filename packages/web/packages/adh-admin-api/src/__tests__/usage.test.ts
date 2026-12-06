// @vitest-environment jsdom
// The usage module at the `authedJson` boundary: the enforcement read and the tier write go to
// their legacy admin routes with the legacy method, the tier list stays on the public `/v1`
// route, and each answer reaches the console in the shape its exported type names.
import { beforeEach, describe, expect, it, vi } from "vitest";
import { createElement, type ReactNode } from "react";
import { QueryClient, QueryClientProvider } from "@tanstack/react-query";
import { renderHook, waitFor } from "@testing-library/react";

const { authedJson, listAllV1 } = vi.hoisted(() => ({ authedJson: vi.fn(), listAllV1: vi.fn() }));
vi.mock("../http", () => ({
  authedJson,
  listAllV1,
  unixToIso: (s: number) => new Date(s * 1000).toISOString(),
}));
// The enforcement write reuses the flag store's hooks; this file tests only the reads and the tier write.
vi.mock("../admin", () => ({
  useCreateFlag: () => ({ mutateAsync: vi.fn() }),
  useUpdateFlag: () => ({ mutateAsync: vi.fn() }),
}));

import { useRateLimitTiers, useUpdateRateLimitTier, useUsageEnforcement } from "../usage";

const TIER_ID = "11111111-2222-4333-8444-555555555555";

const enforcementWire = {
  enabled: true,
  source: "flag" as const,
  envOverride: null,
  flag: { id: 7, enabled: true },
  unknownPricePolicy: "ceiling" as const,
  unknownPriceInputMicrosPerMToken: 15_000_000,
  unknownPriceOutputMicrosPerMToken: 75_000_000,
  turnTokenReserve: 4_000,
  eventRetentionDays: 90,
  visitorGlobalDailyTokenBudget: null,
  visitorGlobalDailyCostMicros: 5_000_000,
  visitorTurnTokenReserve: 2_000,
};

const tierWriteWire = {
  id: TIER_ID,
  slug: "pro",
  name: "Pro",
  rateCapacity: 100,
  rateRefillTokens: 10,
  rateRefillSeconds: 1,
  quotaRequests: null,
  quotaBytes: 1_000,
  quotaTokens: null,
  quotaCostMicros: 2_000,
  quotaPeriodDays: 30,
  quotaEnforced: true,
  isDefault: false,
  isActive: true,
  createdAt: "2026-09-01T00:00:00.000Z",
  updatedAt: "2026-09-02T00:00:00.000Z",
};

const tierPublicWire = {
  id: TIER_ID,
  slug: "pro",
  name: "Pro",
  rate_capacity: 100,
  rate_refill_tokens: 10,
  rate_refill_seconds: 1,
  quota_requests: null,
  quota_bytes: 1_000,
  quota_tokens: null,
  quota_cost_micros: 2_000,
  quota_period_days: 30,
  quota_enforced: true,
  is_default: false,
  is_active: true,
  created: Date.parse("2026-09-01T00:00:00.000Z") / 1000,
  updated: Date.parse("2026-09-02T00:00:00.000Z") / 1000,
};

/** The camelCase row the tier editor reads, from either route. */
const tier = {
  id: TIER_ID,
  slug: "pro",
  name: "Pro",
  rateCapacity: 100,
  rateRefillTokens: 10,
  rateRefillSeconds: 1,
  quotaRequests: null,
  quotaBytes: 1_000,
  quotaTokens: null,
  quotaCostMicros: 2_000,
  quotaPeriodDays: 30,
  quotaEnforced: true,
  isDefault: false,
  isActive: true,
  createdAt: "2026-09-01T00:00:00.000Z",
  updatedAt: "2026-09-02T00:00:00.000Z",
};

beforeEach(() => {
  authedJson.mockReset();
  listAllV1.mockReset();
});

function harness() {
  const client = new QueryClient({ defaultOptions: { queries: { retry: false } } });
  const wrapper = ({ children }: { children: ReactNode }) =>
    createElement(QueryClientProvider, { client }, children);
  return { client, wrapper };
}

describe("each admin call goes to its legacy route, with the legacy method", () => {
  it("the enforcement read: GET /api/usage/enforcement", async () => {
    authedJson.mockResolvedValue(enforcementWire);
    const { wrapper } = harness();
    const { result } = renderHook(() => useUsageEnforcement(), { wrapper });
    await waitFor(() => expect(result.current.isSuccess).toBe(true));
    expect(authedJson).toHaveBeenCalledTimes(1);
    expect(authedJson).toHaveBeenCalledWith("/api/usage/enforcement");
  });

  it("the tier write: PUT /api/usage/rate-limit-tiers/{id}", async () => {
    authedJson.mockResolvedValue(tierWriteWire);
    const { wrapper } = harness();
    const { result } = renderHook(() => useUpdateRateLimitTier(), { wrapper });
    await result.current.mutateAsync({ id: TIER_ID, changes: { name: "Pro" } });
    expect(authedJson).toHaveBeenCalledTimes(1);
    const [url, init] = authedJson.mock.calls[0]! as [string, { method: string }];
    expect(url).toBe(`/api/usage/rate-limit-tiers/${TIER_ID}`);
    expect(init.method).toBe("PUT");
  });
});

describe("useUsageEnforcement", () => {
  it("hands the console the snake_case shape it reads", async () => {
    authedJson.mockResolvedValue(enforcementWire);
    const { wrapper } = harness();
    const { result } = renderHook(() => useUsageEnforcement(), { wrapper });
    await waitFor(() => expect(result.current.isSuccess).toBe(true));
    expect(result.current.data).toEqual({
      enabled: true,
      source: "flag",
      env_override: null,
      flag: { id: 7, enabled: true },
      unknown_price_policy: "ceiling",
      unknown_price_input_micros_per_m_token: 15_000_000,
      unknown_price_output_micros_per_m_token: 75_000_000,
      turn_token_reserve: 4_000,
      event_retention_days: 90,
      visitor_global_daily_token_budget: null,
      visitor_global_daily_cost_micros: 5_000_000,
      visitor_turn_token_reserve: 2_000,
    });
  });

  it("keeps a missing flag row as null", async () => {
    authedJson.mockResolvedValue({ ...enforcementWire, flag: null });
    const { wrapper } = harness();
    const { result } = renderHook(() => useUsageEnforcement(), { wrapper });
    await waitFor(() => expect(result.current.isSuccess).toBe(true));
    expect(result.current.data?.flag).toBeNull();
  });
});

describe("rate-limit tiers", () => {
  it("the list stays on the public /v1 route", async () => {
    listAllV1.mockResolvedValue([tierPublicWire]);
    const { wrapper } = harness();
    const { result } = renderHook(() => useRateLimitTiers(), { wrapper });
    await waitFor(() => expect(result.current.isSuccess).toBe(true));
    expect(listAllV1).toHaveBeenCalledWith("/api/v1/usage/rate_limit_tiers");
    expect(authedJson).not.toHaveBeenCalled();
    expect(result.current.data).toEqual([tier]);
  });

  it("the write sends only the set fields, camelCase, and adapts the camelCase answer", async () => {
    authedJson.mockResolvedValue(tierWriteWire);
    const { client, wrapper } = harness();
    const spy = vi.spyOn(client, "invalidateQueries");
    const { result } = renderHook(() => useUpdateRateLimitTier(), { wrapper });
    const row = await result.current.mutateAsync({
      id: TIER_ID,
      changes: { name: "Pro", quotaRequests: null, quotaEnforced: true },
    });
    expect(authedJson).toHaveBeenCalledWith(`/api/usage/rate-limit-tiers/${TIER_ID}`, {
      method: "PUT",
      body: JSON.stringify({ name: "Pro", quotaRequests: null, quotaEnforced: true }),
    });
    expect(row).toEqual(tier);
    expect(spy).toHaveBeenCalledWith({ queryKey: ["admin", "usage", "tiers"] });
  });
});
