"use client";

// Consented support access, the operator's side: list every grant, ask for one, break the glass,
// revoke, and read one grant's log. These are admin routes of the backend's admin document, so
// they live here and not in @adh-sdk/data/support, which keeps the person's, the product admin's
// and the emailed link's sides and the types and helpers this module builds on.
//
// Routes (legacy admin routes, camelCase, all 404 while the `support-consented-access` switch is off):
//   GET  /api/system/support-grants?status=&consent=&cursor=&limit=   list, newest first
//   POST /api/system/support-grants                                   ask
//   POST /api/system/support-grants/break-glass                       no consent, an emergency
//   POST /api/system/support-grants/{id}/revoke                       204
//   GET  /api/system/support-access?grantId=&cursor=&limit=           one grant's read log
//
// Both lists page by the legacy `cursor` (the last row's id) and answer `{ items, hasMore }`.

import { useMutation, useQuery, useQueryClient, type UseMutationResult, type UseQueryResult } from "@tanstack/react-query";
import {
  accessPage,
  SUPPORT_PAGE_SIZE,
  type SupportAccess,
  type SupportAccessPage,
  type SupportAdminGrant,
  type SupportGrantStatus,
} from "@adh-sdk/data/support";
import { authedJson, authedRequest, withV1Query } from "./http";
import type { AdminRequestBody, AdminSuccessBody } from "./types";

type GrantPageBody = AdminSuccessBody<"/system/support-grants", "get">;
type GrantBody = GrantPageBody["items"][number];
type GrantCreatedBody = AdminSuccessBody<"/system/support-grants", "post", 201>;
type AccessPageBody = AdminSuccessBody<"/system/support-access", "get">;
type AccessRowBody = AccessPageBody["items"][number];

export interface OperatorGrantFilters {
  status?: SupportGrantStatus;
  consent?: "customer" | "break_glass";
  cursor?: string;
}

export interface OperatorGrantPage {
  items: SupportAdminGrant[];
  nextCursor: string | null;
}

export interface OperatorGrantRequest {
  targetKind: "customer" | "account";
  targetId: string;
  /** Required for a customer; a hub user's grant names no product. */
  ecosystemId?: string;
  reason: string;
  hours?: number;
}

export interface BreakGlassRequest extends OperatorGrantRequest {
  /** At least 40 characters; the pane checks, the backend refuses a shorter one. */
  attestation: string;
  /** The case or ticket reference. */
  attestationRef: string;
}

export interface OperatorSupportAccessFilters {
  grantId: string;
  cursor?: string;
}

/** A legacy grant as the operator's panes read it (data's `SupportAdminGrant`). */
const toOperatorGrant = (g: GrantBody): SupportAdminGrant => ({
  id: g.id,
  ecosystemId: g.ecosystemId,
  granteeKind: g.grantee.kind,
  granteeName: g.grantee.displayName,
  granteeRole: g.grantee.roleLabel,
  reason: g.reason,
  consent: g.consent,
  requestedFor: g.requestedHours,
  requestedAt: g.requestedAt,
  decision: g.decision ?? null,
  decidedAt: g.decidedAt ?? null,
  expiresAt: g.expiresAt ?? null,
  revokedAt: g.revokedAt ?? null,
  status: g.status,
  targetId: g.target.id,
  targetName: g.target.displayName ?? null,
});

/** One logged read, as an operator sees it: the actor's method, no grantee name. */
const toOperatorRead = (r: AccessRowBody): SupportAccess => ({
  id: r.id,
  grantId: r.grantId,
  granteeName: null,
  route: r.route ?? null,
  path: r.path,
  method: r.method,
  at: r.at,
});

/** The request body both asks share. The legacy route refuses unknown fields, so absent ones stay out. */
const operatorBody = (b: OperatorGrantRequest): AdminRequestBody<"/system/support-grants", "post"> => ({
  targetKind: b.targetKind,
  targetId: b.targetId,
  ...(b.ecosystemId !== undefined ? { ecosystemId: b.ecosystemId } : {}),
  reason: b.reason,
  ...(b.hours !== undefined ? { hours: b.hours } : {}),
});

export const operatorSupportApi = {
  async list(filters: OperatorGrantFilters = {}): Promise<OperatorGrantPage> {
    const page = await authedJson<GrantPageBody>(
      withV1Query("/api/system/support-grants", {
        status: filters.status || undefined,
        consent: filters.consent || undefined,
        cursor: filters.cursor || undefined,
        limit: SUPPORT_PAGE_SIZE,
      }),
    );
    const items = page.items.map(toOperatorGrant);
    return { items, nextCursor: page.hasMore && items.length > 0 ? items[items.length - 1]!.id : null };
  },

  async request(body: OperatorGrantRequest): Promise<SupportAdminGrant> {
    const created = await authedJson<GrantCreatedBody>("/api/system/support-grants", {
      method: "POST",
      body: JSON.stringify(operatorBody(body)),
    });
    return toOperatorGrant(created.grant);
  },

  /** A grant with no consent, for an emergency: 1 to 4 hours, an attestation and a reference. */
  async breakGlass(body: BreakGlassRequest): Promise<SupportAdminGrant> {
    const payload: AdminRequestBody<"/system/support-grants/break-glass", "post"> = {
      ...operatorBody(body),
      attestation: body.attestation,
      attestationRef: body.attestationRef,
    };
    const created = await authedJson<AdminSuccessBody<"/system/support-grants/break-glass", "post", 201>>(
      "/api/system/support-grants/break-glass",
      { method: "POST", body: JSON.stringify(payload) },
    );
    return toOperatorGrant(created.grant);
  },

  async revoke(id: string): Promise<void> {
    await authedRequest(`/api/system/support-grants/${encodeURIComponent(id)}/revoke`, { method: "POST" });
  },

  /** One page of one grant's read log, newest first. */
  async access(filters: OperatorSupportAccessFilters): Promise<SupportAccessPage> {
    const page = await authedJson<AccessPageBody>(
      withV1Query("/api/system/support-access", {
        grantId: filters.grantId,
        cursor: filters.cursor || undefined,
        limit: SUPPORT_PAGE_SIZE,
      }),
    );
    return accessPage(page.items.map(toOperatorRead), page.hasMore);
  },
};

/** The operator's query key. Every operator query sits under it, so one invalidation refreshes them all. */
export const SUPPORT_OPERATOR_KEY = ["support", "operator"] as const;

export function useOperatorSupportGrants(
  filters: OperatorGrantFilters = {},
): UseQueryResult<OperatorGrantPage, Error> {
  return useQuery({
    queryKey: [...SUPPORT_OPERATOR_KEY, "grants", filters.status ?? "", filters.consent ?? "", filters.cursor ?? ""],
    queryFn: () => operatorSupportApi.list(filters),
  });
}

export function useOperatorSupportAccess(
  filters: Partial<OperatorSupportAccessFilters>,
): UseQueryResult<SupportAccessPage, Error> {
  return useQuery({
    queryKey: [...SUPPORT_OPERATOR_KEY, "access", filters.grantId ?? "", filters.cursor ?? ""],
    queryFn: () => operatorSupportApi.access(filters as OperatorSupportAccessFilters),
    enabled: Boolean(filters.grantId),
  });
}

function useOperatorMutation<V, R>(fn: (v: V) => Promise<R>): UseMutationResult<R, Error, V> {
  const qc = useQueryClient();
  return useMutation({
    mutationFn: fn,
    onSuccess: () => {
      void qc.invalidateQueries({ queryKey: SUPPORT_OPERATOR_KEY });
    },
  });
}

export const useOperatorRequestGrant = (): UseMutationResult<SupportAdminGrant, Error, OperatorGrantRequest> =>
  useOperatorMutation((body: OperatorGrantRequest) => operatorSupportApi.request(body));

export const useOperatorRevokeGrant = (): UseMutationResult<void, Error, string> =>
  useOperatorMutation((id: string) => operatorSupportApi.revoke(id));

export const useBreakGlass = (): UseMutationResult<SupportAdminGrant, Error, BreakGlassRequest> =>
  useOperatorMutation((body: BreakGlassRequest) => operatorSupportApi.breakGlass(body));
