"use client";

import { useMutation, useQuery, useQueryClient } from "@tanstack/react-query";
import { authedJson } from "./http";
import type { AdminRequestBody, AdminSuccessBody } from "./types";

/**
 * The reserved-identifiers surface, on the legacy admin routes `/system/reserved-identifiers` and
 * `/system/reserved-identifiers/release`: rdids that are held with nothing using them, and the
 * action that gives one back.
 *
 * These shapes are the domain types the page works in, and the mappers below (`toReserved`,
 * `toRelease`) are the only place that knows the wire names the admin document gives.
 */

/** Why a name is being held. Mirrors `ReservedReason` in backend lib/reserved-identifiers.ts. */
export type ReservedReason = "rename-leftover" | "orphan" | "deleted-entity";

export type ReservedIdentifier = {
  rdid: string;
  entityType: string;
  entityId: string;
  reason: ReservedReason;
  heldSince: string | null;
  /**
   * May this one be released? False for the names the surface can only REPORT — a revoked token's
   * slug, reserved by policy, and legacy reverse-domain handles. Sent per row rather than re-derived
   * here from `entityType`: the policy is the backend's, and a second copy of it in the UI is a copy
   * that goes stale into a button that answers 403.
   */
  releasable: boolean;
};


export type ReleaseResult = {
  rdid: string;
  reason: ReservedReason;
  freed: boolean;
  placeholder?: string;
  aliasesRemoved: number;
  stillHeldBy: string[];
  /** The held names UNDERNEATH this one that the same call freed, deepest first. */
  children: ReleaseResult[];
};

type ReservedPage = AdminSuccessBody<"/system/reserved-identifiers", "get">;
type ReservedWire = ReservedPage["items"][number];
type ReleaseBody = AdminSuccessBody<"/system/reserved-identifiers/release", "post">;
/** A released name; the top-level one carries `children`, the names under it do not. */
type ReleaseWire = Omit<ReleaseBody, "children"> & { children?: ReleaseWire[] };

const toReserved = (w: ReservedWire): ReservedIdentifier => ({
  rdid: w.rdid,
  entityType: w.entityType,
  entityId: w.entityId,
  reason: w.reason,
  heldSince: w.heldSince,
  releasable: w.releasable,
});

const toRelease = (w: ReleaseWire): ReleaseResult => ({
  rdid: w.rdid,
  reason: w.reason,
  freed: w.freed,
  ...(w.renamedTo ? { placeholder: w.renamedTo } : {}),
  aliasesRemoved: w.aliasesRemoved,
  stillHeldBy: w.stillHeldBy,
  children: (w.children ?? []).map(toRelease),
});

/**
 * The page size asked of the legacy list. The route clamps it (the document says to 200), and
 * answers the size it used, so the walk below reads the echoed size rather than trusting this.
 */
const RESERVED_PAGE_SIZE = 200;

/** Every held name the route answered, and whether it said some are missing. */
export type ReservedIdentifierList = {
  rows: ReservedIdentifier[];
  /**
   * The route's own `truncated`: a held name is missing from `rows`, because a source scan came
   * back at its cap or the merged list passed the overall 2,000-row one. When it is set, an empty
   * search is not evidence that a name is free, and the page has to say so.
   */
  truncated: boolean;
};

/**
 * Every held name, walked page by page through the legacy `page`/`pageSize` paging until a short
 * page or the reported `total` ends it. `truncated` is set when any page the walk read set it.
 */
export async function listAllReservedIdentifiers(): Promise<ReservedIdentifierList> {
  const rows: ReservedIdentifier[] = [];
  let truncated = false;
  for (let page = 1; ; page += 1) {
    const body = await authedJson<ReservedPage>(
      `/api/system/reserved-identifiers?page=${page}&pageSize=${RESERVED_PAGE_SIZE}`,
    );
    rows.push(...body.items.map(toReserved));
    truncated ||= body.truncated;
    if (body.items.length === 0 || body.items.length < body.pageSize || rows.length >= body.total) {
      return { rows, truncated };
    }
  }
}

const KEYS = {
  list: () => ["system", "reserved-identifiers"] as const,
};

export function useReservedIdentifiers() {
  return useQuery({
    queryKey: KEYS.list(),
    // EVERY HELD NAME, walked page by page. The list filters, sorts and selects in the browser and
    // every one of those is a question about the WHOLE population: a type filter over page one
    // answers "which of these twenty-five", and an empty search over a slice reads as "that name
    // is free". The legacy route caps its merged list at 2,000 rows and says so with `truncated`,
    // which the hook hands on beside the rows so the page can warn that the list is incomplete.
    queryFn: listAllReservedIdentifiers,
  });
}

export function useReleaseReservedIdentifier() {
  const qc = useQueryClient();
  return useMutation({
    mutationFn: async (item: ReservedIdentifier): Promise<ReleaseResult> => {
      const body: AdminRequestBody<"/system/reserved-identifiers/release", "post"> = {
        rdid: item.rdid,
        entityType: item.entityType,
        entityId: item.entityId,
      };
      return toRelease(
        await authedJson<ReleaseBody>("/api/system/reserved-identifiers/release", {
          method: "POST",
          body: JSON.stringify(body),
        }),
      );
    },
    onSuccess: () => {
      // Every page, not just the current one: releasing an ecosystem re-homes its whole subtree, so
      // rows on other pages change too.
      void qc.invalidateQueries({ queryKey: ["system", "reserved-identifiers"] });
    },
  });
}
