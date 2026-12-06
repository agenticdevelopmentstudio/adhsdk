"use client";

import { useQuery, useMutation, useQueryClient } from "@tanstack/react-query";
import type { SuccessBody } from "@adh-sdk/adh-api-types";
import { authedJson, listAllV1, unixToIso } from "./http";
import { useCreateFlag, useUpdateFlag } from "./admin";
import type { Snaked } from "./insight";
import type { AdminRequestBody, AdminSuccessBody } from "./types";

// ── Usage metering: the enforcement switch + the tiers it arms ────────────
//
// The platform meters every authenticated request and every LLM turn, but a cap
// only REFUSES anything when two switches agree: the tier's own `quota_enforced`
// column, and one global kill switch above all of them. This module reads both
// and writes both — the read through the admin-gated legacy `GET /api/usage/enforcement`,
// which also reports the process-level pricing knobs no row can carry. The route answers in
// camelCase; `fromEnforcement` hands the console the snake_case shape it reads.

/** The `system.feature_flags` key holding the global switch. */
// Mirrors ENFORCEMENT_FLAG_KEY in the backend's src/lib/usage/enforcement.ts, which
// isn't importable from the frontend (same reason HUB_ECOSYSTEM_ID is duplicated in
// ./admin.ts). The backend's migration 0158 seeds the row; this constant is only
// needed for the one case where it is absent and the console has to create it.
export const ENFORCEMENT_FLAG_KEY = "usage-enforcement";

/** What the console shows next to the switch, when it has to create the row itself. */
const ENFORCEMENT_FLAG_DESCRIPTION =
  "Master kill switch above every tier's quota_enforced flag: off means usage is recorded but never refused.";

type EnforcementWire = AdminSuccessBody<"/usage/enforcement", "get">;

/** The effective switch, the input that decided it, and the pricing knobs. */
export type UsageEnforcement = Snaked<EnforcementWire>;

function fromEnforcement(w: EnforcementWire): UsageEnforcement {
  return {
    enabled: w.enabled,
    source: w.source,
    env_override: w.envOverride,
    flag: w.flag === null ? null : { id: w.flag.id, enabled: w.flag.enabled },
    unknown_price_policy: w.unknownPricePolicy,
    unknown_price_input_micros_per_m_token: w.unknownPriceInputMicrosPerMToken,
    unknown_price_output_micros_per_m_token: w.unknownPriceOutputMicrosPerMToken,
    turn_token_reserve: w.turnTokenReserve,
    event_retention_days: w.eventRetentionDays,
    visitor_global_daily_token_budget: w.visitorGlobalDailyTokenBudget,
    visitor_global_daily_cost_micros: w.visitorGlobalDailyCostMicros,
    visitor_turn_token_reserve: w.visitorTurnTokenReserve,
  };
}

export function useUsageEnforcement() {
  return useQuery({
    queryKey: ["admin", "usage", "enforcement"],
    queryFn: async () =>
      fromEnforcement(await authedJson<EnforcementWire>("/api/usage/enforcement")),
  });
}

/**
 * Flip the global switch. There is no `PUT /usage/enforcement`: the switch IS a
 * `system.feature_flags` row, so the write reuses the flag store's own admin CRUD
 * (the hooks the Feature Flags page uses) rather than adding a second write path for
 * one authorization decision. `flagId: null` means the row doesn't exist yet — the
 * only case that needs a POST, and the reason the key is named here at all.
 *
 * Both queries are invalidated: the flag hooks refresh `["admin","flags"]`
 * themselves, and this adds the enforcement read, which is what the page renders.
 */
export function useSetEnforcement() {
  const qc = useQueryClient();
  const createFlag = useCreateFlag();
  const updateFlag = useUpdateFlag();
  return useMutation({
    mutationFn: async ({ flagId, enabled }: { flagId: number | null; enabled: boolean }) => {
      if (flagId === null) {
        await createFlag.mutateAsync({
          key: ENFORCEMENT_FLAG_KEY,
          enabled,
          description: ENFORCEMENT_FLAG_DESCRIPTION,
        });
        return;
      }
      await updateFlag.mutateAsync({ ref: { scope: "system", id: flagId }, changes: { enabled } });
    },
    onSuccess: () => qc.invalidateQueries({ queryKey: ["admin", "usage", "enforcement"] }),
  });
}

// ── Rate-limit tiers ──────────────────────────────────────────────────────
//
// Any signed-in caller reads the public `GET /api/v1/usage/rate_limit_tiers` (snake_case, a /v1
// list); admins write through the legacy `PUT /api/usage/rate-limit-tiers/{id}` (camelCase). One
// row per tier; principals without an explicit `principal_tiers` assignment fall to the
// `is_default` row.
//
// The tier editor works in camelCase, so the exported row and patch keep that shape and the
// explicit mappers below (`toTier` for the public list, `fromTierWrite` for the legacy write's
// answer, `toTierWire` for its body) are the only places that know the wire names.

type TierWire = SuccessBody<"/v1/usage/rate_limit_tiers", "get">["data"][number];
type TierWriteWire = AdminSuccessBody<"/usage/rate-limit-tiers/{id}", "put">;
type TierWireBody = AdminRequestBody<"/usage/rate-limit-tiers/{id}", "put">;

/** A `usage.rate_limit_tiers` row. */
export interface RateLimitTier {
  id: string;
  slug: string;
  name: string;
  rateCapacity: number;
  rateRefillTokens: number;
  rateRefillSeconds: number;
  quotaRequests: number | null;
  quotaBytes: number | null;
  quotaTokens: number | null;
  quotaCostMicros: number | null;
  quotaPeriodDays: number;
  quotaEnforced: boolean;
  isDefault: boolean;
  isActive: boolean;
  createdAt: string;
  updatedAt: string;
}
/** The partial update body (every column optional). */
export interface UpdateTierBody {
  slug?: string;
  name?: string;
  rateCapacity?: number;
  rateRefillTokens?: number;
  rateRefillSeconds?: number;
  quotaRequests?: number | null;
  quotaBytes?: number | null;
  quotaTokens?: number | null;
  quotaCostMicros?: number | null;
  quotaPeriodDays?: number;
  quotaEnforced?: boolean;
  isDefault?: boolean;
  isActive?: boolean;
}

function toTier(w: TierWire): RateLimitTier {
  return {
    id: w.id,
    slug: w.slug,
    name: w.name,
    rateCapacity: w.rate_capacity,
    rateRefillTokens: w.rate_refill_tokens,
    rateRefillSeconds: w.rate_refill_seconds,
    quotaRequests: w.quota_requests,
    quotaBytes: w.quota_bytes,
    quotaTokens: w.quota_tokens,
    quotaCostMicros: w.quota_cost_micros,
    quotaPeriodDays: w.quota_period_days,
    quotaEnforced: w.quota_enforced,
    isDefault: w.is_default,
    isActive: w.is_active,
    createdAt: unixToIso(w.created),
    updatedAt: unixToIso(w.updated),
  };
}

/** The legacy write answers the row in camelCase, its timestamps already ISO strings. */
function fromTierWrite(w: TierWriteWire): RateLimitTier {
  return {
    id: w.id,
    slug: w.slug,
    name: w.name,
    rateCapacity: w.rateCapacity,
    rateRefillTokens: w.rateRefillTokens,
    rateRefillSeconds: w.rateRefillSeconds,
    quotaRequests: w.quotaRequests,
    quotaBytes: w.quotaBytes,
    quotaTokens: w.quotaTokens,
    quotaCostMicros: w.quotaCostMicros,
    quotaPeriodDays: w.quotaPeriodDays,
    quotaEnforced: w.quotaEnforced,
    isDefault: w.isDefault,
    isActive: w.isActive,
    createdAt: w.createdAt,
    updatedAt: w.updatedAt,
  };
}

/** Only the fields the caller set — an absent field must never reach the wire as undefined/null. */
function toTierWire(b: UpdateTierBody): TierWireBody {
  const out: TierWireBody = {};
  if (b.slug !== undefined) out.slug = b.slug;
  if (b.name !== undefined) out.name = b.name;
  if (b.rateCapacity !== undefined) out.rateCapacity = b.rateCapacity;
  if (b.rateRefillTokens !== undefined) out.rateRefillTokens = b.rateRefillTokens;
  if (b.rateRefillSeconds !== undefined) out.rateRefillSeconds = b.rateRefillSeconds;
  if (b.quotaRequests !== undefined) out.quotaRequests = b.quotaRequests;
  if (b.quotaBytes !== undefined) out.quotaBytes = b.quotaBytes;
  if (b.quotaTokens !== undefined) out.quotaTokens = b.quotaTokens;
  if (b.quotaCostMicros !== undefined) out.quotaCostMicros = b.quotaCostMicros;
  if (b.quotaPeriodDays !== undefined) out.quotaPeriodDays = b.quotaPeriodDays;
  if (b.quotaEnforced !== undefined) out.quotaEnforced = b.quotaEnforced;
  if (b.isDefault !== undefined) out.isDefault = b.isDefault;
  if (b.isActive !== undefined) out.isActive = b.isActive;
  return out;
}

export function useRateLimitTiers() {
  return useQuery({
    queryKey: ["admin", "usage", "tiers"],
    queryFn: async (): Promise<RateLimitTier[]> =>
      (await listAllV1<TierWire>("/api/v1/usage/rate_limit_tiers")).map(toTier),
  });
}

export function useUpdateRateLimitTier() {
  const qc = useQueryClient();
  return useMutation({
    mutationFn: async ({
      id,
      changes,
    }: {
      id: string;
      changes: UpdateTierBody;
    }): Promise<RateLimitTier> =>
      fromTierWrite(
        await authedJson<TierWriteWire>(`/api/usage/rate-limit-tiers/${encodeURIComponent(id)}`, {
          method: "PUT",
          body: JSON.stringify(toTierWire(changes)),
        }),
      ),
    onSuccess: () => qc.invalidateQueries({ queryKey: ["admin", "usage", "tiers"] }),
  });
}
