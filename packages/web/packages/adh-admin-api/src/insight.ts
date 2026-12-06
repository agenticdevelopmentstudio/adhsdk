"use client";

import { useQuery, useMutation, useQueryClient } from "@tanstack/react-query";
import { authedJson, type V1Deleted } from "./http";
import type { paths } from "./schema";
import type { AdminRequestBody, AdminSuccessBody } from "./types";

// ── Usage cost insight: what the platform costs, and who drives it ─────────
//
// The admin-gated `/usage/insight/*` reports read the metered usage and price it:
// a month's run rate, the priced items over a range, a time series, and a
// per-organization/ecosystem/user/persona breakdown with its drill-down
// (`/usage/insight/breakdown/{by}/{key}`). The prices themselves are two admin-edited
// tables — per-unit rates (`/usage/rates`) and fixed monthly costs (`/usage/fixed-costs`)
// — so a write to either re-prices every report, and each mutation below invalidates the
// whole insight key rather than guessing which reports it touched.
//
// Every call goes to the legacy admin route of the admin document (`openapi.admin.json`),
// which answers in camelCase. The exported types keep the snake_case shape the console
// already reads, so the adapters below (`from*` for responses, `to*Wire` for bodies) are
// the only places that know the wire names.
//
// Every money field is an integer µUSD count, or `null` when unpriced; format it with
// `formatMicros` from `@adh-sdk/ui/lib/money`.

/** A camelCase name in snake_case: `cacheRead` → `cache_read`. */
type SnakeCase<S extends string> = S extends `${infer C}${infer Rest}`
  ? `${C extends Lowercase<C> ? C : `_${Lowercase<C>}`}${SnakeCase<Rest>}`
  : S;

/**
 * A legacy (camelCase) shape with every key snake_cased, arrays and nesting included: the
 * shape `/v1` sent, which the console's exported types keep. `./usage` uses it too.
 */
export type Snaked<T> = T extends readonly (infer U)[]
  ? Snaked<U>[]
  : T extends object
    ? { [K in keyof T as K extends string ? SnakeCase<K> : K]: Snaked<T[K]> }
    : T;

type RunRateWire = AdminSuccessBody<"/usage/insight/run-rate", "get">;
type ItemsWire = AdminSuccessBody<"/usage/insight/items", "get">;
type ItemWire = ItemsWire["items"][number];
type OverviewWire = AdminSuccessBody<"/usage/insight/overview", "get">;
type PointWire = OverviewWire["points"][number];
type LlmTokensWire = PointWire["llmTokens"];
type BreakdownWire = AdminSuccessBody<"/usage/insight/breakdown", "get">;
type BreakdownRowWire = BreakdownWire["rows"][number];
type BreakdownDetailWire = AdminSuccessBody<"/usage/insight/breakdown/{by}/{key}", "get">;
type RateWire = AdminSuccessBody<"/usage/rates", "get">["rows"][number];
type FixedCostWire = AdminSuccessBody<"/usage/fixed-costs", "get">["rows"][number];

/** An inclusive calendar-day range, both ends `YYYY-MM-DD` (UTC days). */
export interface InsightRange {
  from: string;
  to: string;
}

export type RunRate = Snaked<RunRateWire>;
export type InsightItems = Snaked<ItemsWire>;
export type InsightItem = InsightItems["items"][number];
export type InsightOverview = Snaked<OverviewWire>;
export type InsightInterval = InsightOverview["interval"];
export type Breakdown = Snaked<BreakdownWire>;
export type BreakdownBy = Breakdown["by"];
/** The drill-down: `GET /usage/insight/breakdown/{by}/{key}` answers this shape, not the page. */
export type BreakdownDetail = Snaked<BreakdownDetailWire>;

/** What the breakdown ranks by: direct cost, estimated (direct + hosting share), or requests. */
export type BreakdownSort = NonNullable<
  NonNullable<paths["/usage/insight/breakdown"]["get"]["parameters"]["query"]>["sort"]
>;

export interface BreakdownParams extends InsightRange {
  by: BreakdownBy;
  sort?: BreakdownSort;
  /** Page size, 1–200 (the server defaults to 50). */
  limit?: number;
  offset?: number;
}

/** A rate row; `created` is a unix timestamp in seconds (the wire sends `createdAt`, ISO). */
export type UsageRate = Omit<Snaked<RateWire>, "created_at"> & {
  object?: "usage.rate";
  created: number;
};
export type CreateRateBody = Snaked<AdminRequestBody<"/usage/rates", "post">>;
export type UpdateRateBody = Snaked<AdminRequestBody<"/usage/rates/{id}", "patch">>;
/** A fixed-cost row; `created`/`updated` are unix seconds (the wire sends ISO `createdAt`/`updatedAt`). */
export type FixedCost = Omit<Snaked<FixedCostWire>, "created_at" | "updated_at"> & {
  object?: "usage.fixed_cost";
  created: number;
  updated: number;
};
export type CreateFixedCostBody = Snaked<AdminRequestBody<"/usage/fixed-costs", "post">>;
export type UpdateFixedCostBody = Snaked<AdminRequestBody<"/usage/fixed-costs/{id}", "patch">>;

/** A query string from the params that are set; `undefined` ones are left off. */
function query(params: Record<string, string | number | undefined>): string {
  const qs = new URLSearchParams();
  for (const [name, value] of Object.entries(params)) {
    if (value !== undefined) qs.set(name, String(value));
  }
  return qs.toString();
}

const rangeQuery = ({ from, to }: InsightRange) => ({ from, to });

/** An ISO date-time as unix seconds, the way `/v1` sent `created`/`updated`. */
const isoToUnix = (iso: string): number => Math.floor(Date.parse(iso) / 1000);

// ── Response adapters: the legacy camelCase shape → the exported snake_case one ──

function fromLlmTokens(w: LlmTokensWire): Snaked<LlmTokensWire> {
  return {
    input: w.input,
    output: w.output,
    cache_read: w.cacheRead,
    cache_write: w.cacheWrite,
    reasoning: w.reasoning,
  };
}

function fromRunRate(w: RunRateWire): RunRate {
  return {
    month: w.month,
    elapsed_days: w.elapsedDays,
    days_in_month: w.daysInMonth,
    direct_to_date_micros: w.directToDateMicros,
    fixed_month_micros: w.fixedMonthMicros,
    projected_month_micros: w.projectedMonthMicros,
    unpriced_items: w.unpricedItems,
    by_category: w.byCategory.map((c) => ({ category: c.category, direct_micros: c.directMicros })),
  };
}

function fromItem(w: ItemWire): InsightItem {
  return {
    category: w.category,
    provider: w.provider,
    sku: w.sku,
    // The quantity keys are the meter's own names (`input_tokens`, `minutes`), passed through.
    quantities: w.quantities,
    captured_micros: w.capturedMicros,
    cost_micros: w.costMicros,
    source: w.source,
    unpriced_lines: w.unpricedLines,
    lines: w.lines,
    rates: w.rates.map((r) => ({
      category: r.category,
      provider: r.provider,
      sku: r.sku,
      quantity_key: r.quantityKey,
      micros_per_unit: r.microsPerUnit,
      effective_from: r.effectiveFrom,
    })),
  };
}

function fromItems(w: ItemsWire): InsightItems {
  return { from: w.from, to: w.to, items: w.items.map(fromItem) };
}

function fromPoint(w: PointWire): InsightOverview["points"][number] {
  return {
    start: w.start,
    requests: w.requests,
    bytes_in: w.bytesIn,
    bytes_out: w.bytesOut,
    server_ms: w.serverMs,
    db_ms: w.dbMs,
    llm_tokens: fromLlmTokens(w.llmTokens),
    embeddings: w.embeddings,
    emails: w.emails,
    sms_segments: w.smsSegments,
    storage_ops: w.storageOps,
    direct_micros: w.directMicros,
    unpriced_lines: w.unpricedLines,
  };
}

function fromOverview(w: OverviewWire): InsightOverview {
  return { interval: w.interval, points: w.points.map(fromPoint) };
}

function fromBreakdownRow(w: BreakdownRowWire): Breakdown["rows"][number] {
  return {
    key: w.key,
    label: w.label,
    requests: w.requests,
    server_ms: w.serverMs,
    db_ms: w.dbMs,
    llm_tokens: fromLlmTokens(w.llmTokens),
    direct_micros: w.directMicros,
    hosting_share_micros: w.hostingShareMicros,
    estimated_micros: w.estimatedMicros,
    unpriced_lines: w.unpricedLines,
  };
}

function fromBreakdown(w: BreakdownWire): Breakdown {
  return {
    by: w.by,
    total: w.total,
    fixed_micros: w.fixedMicros,
    rows: w.rows.map(fromBreakdownRow),
  };
}

function fromBreakdownDetail(w: BreakdownDetailWire): BreakdownDetail {
  return {
    by: w.by,
    key: w.key,
    label: w.label,
    items: w.items.map(fromItem),
    daily: w.daily.map((d) => ({
      day: d.day,
      direct_micros: d.directMicros,
      unpriced_lines: d.unpricedLines,
      requests: d.requests,
    })),
  };
}

function fromRate(w: RateWire): UsageRate {
  return {
    object: "usage.rate",
    id: w.id,
    category: w.category,
    provider: w.provider,
    sku: w.sku,
    quantity_key: w.quantityKey,
    micros_per_unit: w.microsPerUnit,
    effective_from: w.effectiveFrom,
    note: w.note,
    created: isoToUnix(w.createdAt),
    created_by_user_id: w.createdByUserId,
  };
}

function fromFixedCost(w: FixedCostWire): FixedCost {
  return {
    object: "usage.fixed_cost",
    id: w.id,
    provider: w.provider,
    label: w.label,
    monthly_micros: w.monthlyMicros,
    effective_from: w.effectiveFrom,
    effective_to: w.effectiveTo,
    note: w.note,
    created: isoToUnix(w.createdAt),
    updated: isoToUnix(w.updatedAt),
  };
}

/**
 * The legacy delete answers `{ ok: true }` (an error status otherwise); the console reads the
 * `/v1` deleted object, so the id it asked to delete is echoed back in that shape.
 */
function deleted(id: string, object: string): V1Deleted {
  return { id, object, deleted: true };
}

// ── Body adapters: the exported snake_case body → the legacy camelCase one ──
//
// Only the fields the caller set: an absent field must never reach the wire as undefined,
// while an explicit `null` (`effective_to: null`, "still in effect") must.

function toRateWire(b: CreateRateBody): AdminRequestBody<"/usage/rates", "post"> {
  const out: AdminRequestBody<"/usage/rates", "post"> = {
    category: b.category,
    provider: b.provider,
    sku: b.sku,
    quantityKey: b.quantity_key,
    microsPerUnit: b.micros_per_unit,
  };
  if (b.effective_from !== undefined) out.effectiveFrom = b.effective_from;
  if (b.note !== undefined) out.note = b.note;
  return out;
}

function toRatePatchWire(b: UpdateRateBody): AdminRequestBody<"/usage/rates/{id}", "patch"> {
  const out: AdminRequestBody<"/usage/rates/{id}", "patch"> = {};
  if (b.micros_per_unit !== undefined) out.microsPerUnit = b.micros_per_unit;
  if (b.effective_from !== undefined) out.effectiveFrom = b.effective_from;
  if (b.note !== undefined) out.note = b.note;
  return out;
}

function toFixedCostWire(b: CreateFixedCostBody): AdminRequestBody<"/usage/fixed-costs", "post"> {
  const out: AdminRequestBody<"/usage/fixed-costs", "post"> = {
    provider: b.provider,
    label: b.label,
    monthlyMicros: b.monthly_micros,
    effectiveFrom: b.effective_from,
  };
  if (b.effective_to !== undefined) out.effectiveTo = b.effective_to;
  if (b.note !== undefined) out.note = b.note;
  return out;
}

function toFixedCostPatchWire(
  b: UpdateFixedCostBody,
): AdminRequestBody<"/usage/fixed-costs/{id}", "patch"> {
  const out: AdminRequestBody<"/usage/fixed-costs/{id}", "patch"> = {};
  if (b.label !== undefined) out.label = b.label;
  if (b.monthly_micros !== undefined) out.monthlyMicros = b.monthly_micros;
  if (b.effective_from !== undefined) out.effectiveFrom = b.effective_from;
  if (b.effective_to !== undefined) out.effectiveTo = b.effective_to;
  if (b.note !== undefined) out.note = b.note;
  return out;
}

// ── Network shaping (mirrors syncTablesApi) ─────────────────────────────────
//
// A plain object so the URL and body shaping is unit-testable at the fetch boundary
// (mock `./http`); the hooks below are thin react-query wrappers over it.
export const insightApi = {
  async runRate(month: string): Promise<RunRate> {
    return fromRunRate(
      await authedJson<RunRateWire>(`/api/usage/insight/run-rate?${query({ month })}`),
    );
  },

  async items(range: InsightRange): Promise<InsightItems> {
    return fromItems(
      await authedJson<ItemsWire>(`/api/usage/insight/items?${query(rangeQuery(range))}`),
    );
  },

  async overview(range: InsightRange, interval?: InsightInterval): Promise<InsightOverview> {
    return fromOverview(
      await authedJson<OverviewWire>(
        `/api/usage/insight/overview?${query({ ...rangeQuery(range), interval })}`,
      ),
    );
  },

  async breakdown({ by, sort, limit, offset, ...range }: BreakdownParams): Promise<Breakdown> {
    return fromBreakdown(
      await authedJson<BreakdownWire>(
        `/api/usage/insight/breakdown?${query({ ...rangeQuery(range), by, sort, limit, offset })}`,
      ),
    );
  },

  async breakdownDetail(by: BreakdownBy, key: string, range: InsightRange): Promise<BreakdownDetail> {
    return fromBreakdownDetail(
      await authedJson<BreakdownDetailWire>(
        `/api/usage/insight/breakdown/${encodeURIComponent(by)}/${encodeURIComponent(key)}?${query(rangeQuery(range))}`,
      ),
    );
  },

  /** The whole table: the legacy route does not page (`{ rows }`). */
  async rates(): Promise<UsageRate[]> {
    return (await authedJson<AdminSuccessBody<"/usage/rates", "get">>("/api/usage/rates")).rows.map(
      fromRate,
    );
  },

  async createRate(body: CreateRateBody): Promise<UsageRate> {
    return fromRate(
      await authedJson<AdminSuccessBody<"/usage/rates", "post", 201>>("/api/usage/rates", {
        method: "POST",
        body: JSON.stringify(toRateWire(body)),
      }),
    );
  },

  async updateRate(id: string, changes: UpdateRateBody): Promise<UsageRate> {
    return fromRate(
      await authedJson<AdminSuccessBody<"/usage/rates/{id}", "patch">>(
        `/api/usage/rates/${encodeURIComponent(id)}`,
        { method: "PATCH", body: JSON.stringify(toRatePatchWire(changes)) },
      ),
    );
  },

  async deleteRate(id: string): Promise<V1Deleted> {
    await authedJson<AdminSuccessBody<"/usage/rates/{id}", "delete">>(
      `/api/usage/rates/${encodeURIComponent(id)}`,
      { method: "DELETE" },
    );
    return deleted(id, "usage.rate");
  },

  /** The whole table: the legacy route does not page (`{ rows }`). */
  async fixedCosts(): Promise<FixedCost[]> {
    return (
      await authedJson<AdminSuccessBody<"/usage/fixed-costs", "get">>("/api/usage/fixed-costs")
    ).rows.map(fromFixedCost);
  },

  async createFixedCost(body: CreateFixedCostBody): Promise<FixedCost> {
    return fromFixedCost(
      await authedJson<AdminSuccessBody<"/usage/fixed-costs", "post", 201>>(
        "/api/usage/fixed-costs",
        { method: "POST", body: JSON.stringify(toFixedCostWire(body)) },
      ),
    );
  },

  async updateFixedCost(id: string, changes: UpdateFixedCostBody): Promise<FixedCost> {
    return fromFixedCost(
      await authedJson<AdminSuccessBody<"/usage/fixed-costs/{id}", "patch">>(
        `/api/usage/fixed-costs/${encodeURIComponent(id)}`,
        { method: "PATCH", body: JSON.stringify(toFixedCostPatchWire(changes)) },
      ),
    );
  },

  async deleteFixedCost(id: string): Promise<V1Deleted> {
    await authedJson<AdminSuccessBody<"/usage/fixed-costs/{id}", "delete">>(
      `/api/usage/fixed-costs/${encodeURIComponent(id)}`,
      { method: "DELETE" },
    );
    return deleted(id, "usage.fixed_cost");
  },
};

// ── Hooks ───────────────────────────────────────────────────────────────────

/** Every insight read keys under this, so one invalidation re-prices them all. */
export const INSIGHT_QUERY_KEY = ["admin", "usage", "insight"] as const;

const insightKey = (...parts: readonly unknown[]) => [...INSIGHT_QUERY_KEY, ...parts] as const;

/** The run rate for a `YYYY-MM` month. */
export function useRunRate(month: string) {
  return useQuery({
    queryKey: insightKey("run-rate", month),
    queryFn: () => insightApi.runRate(month),
  });
}

export function useInsightItems(range: InsightRange) {
  return useQuery({
    queryKey: insightKey("items", range.from, range.to),
    queryFn: () => insightApi.items(range),
  });
}

/** The time series; `interval` omitted lets the server pick its default (day). */
export function useInsightOverview(range: InsightRange, interval?: InsightInterval) {
  return useQuery({
    queryKey: insightKey("overview", range.from, range.to, interval ?? null),
    queryFn: () => insightApi.overview(range, interval),
  });
}

export function useBreakdown(params: BreakdownParams) {
  const { from, to, by, sort, limit, offset } = params;
  return useQuery({
    queryKey: insightKey("breakdown", by, from, to, sort ?? null, limit ?? null, offset ?? null),
    queryFn: () => insightApi.breakdown(params),
  });
}

/** One breakdown row's items and daily series (idle until a key is chosen). */
export function useBreakdownDetail(by: BreakdownBy, key: string | undefined, range: InsightRange) {
  return useQuery({
    queryKey: insightKey("breakdown-detail", by, key ?? "", range.from, range.to),
    enabled: !!key,
    queryFn: () => insightApi.breakdownDetail(by, key!, range),
  });
}

export function useRates() {
  return useQuery({ queryKey: insightKey("rates"), queryFn: () => insightApi.rates() });
}

export function useFixedCosts() {
  return useQuery({ queryKey: insightKey("fixed-costs"), queryFn: () => insightApi.fixedCosts() });
}

/** A write to the price tables: on success, every insight read is stale. */
function useInsightMutation<TVars, TResult>(mutationFn: (vars: TVars) => Promise<TResult>) {
  const qc = useQueryClient();
  return useMutation({
    mutationFn,
    onSuccess: () => qc.invalidateQueries({ queryKey: INSIGHT_QUERY_KEY }),
  });
}

export function useCreateRate() {
  return useInsightMutation((body: CreateRateBody) => insightApi.createRate(body));
}

export function useUpdateRate() {
  return useInsightMutation(({ id, changes }: { id: string; changes: UpdateRateBody }) =>
    insightApi.updateRate(id, changes),
  );
}

export function useDeleteRate() {
  return useInsightMutation((id: string) => insightApi.deleteRate(id));
}

export function useCreateFixedCost() {
  return useInsightMutation((body: CreateFixedCostBody) => insightApi.createFixedCost(body));
}

export function useUpdateFixedCost() {
  return useInsightMutation(({ id, changes }: { id: string; changes: UpdateFixedCostBody }) =>
    insightApi.updateFixedCost(id, changes),
  );
}

export function useDeleteFixedCost() {
  return useInsightMutation((id: string) => insightApi.deleteFixedCost(id));
}
