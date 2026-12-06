// @vitest-environment jsdom
// The reserved-identifiers client at the http boundary: the list walks the legacy
// `page`/`pageSize` paging to the end, the release POSTs the legacy body, and both answers come
// back in the camelCase domain types the page reads.
import { beforeEach, describe, expect, it, vi } from "vitest";
import { createElement, type ReactNode } from "react";
import { QueryClient, QueryClientProvider } from "@tanstack/react-query";
import { renderHook, waitFor } from "@testing-library/react";

const { authedJson } = vi.hoisted(() => ({ authedJson: vi.fn() }));
vi.mock("../http", async (importOriginal) => ({
  ...(await importOriginal<typeof import("../http")>()),
  authedJson,
}));

const { listAllReservedIdentifiers, useReleaseReservedIdentifier, useReservedIdentifiers } =
  await import("../reserved-identifiers");

const held = (rdid: string) => ({
  rdid,
  entityType: "ecosystem",
  entityId: `id-${rdid}`,
  reason: "orphan",
  heldSince: "2026-01-01T00:00:00Z",
  releasable: true,
  needsName: false,
});

const page = (items: unknown[], pageNo: number, total: number, pageSize = 200, truncated = false) => ({
  items,
  page: pageNo,
  pageSize,
  total,
  truncated,
});

function wrapper({ children }: { children: ReactNode }) {
  const client = new QueryClient({ defaultOptions: { queries: { retry: false } } });
  return createElement(QueryClientProvider, { client }, children);
}

beforeEach(() => {
  authedJson.mockReset();
});

describe("each admin call goes to its legacy route, with the legacy method", () => {
  it("the list GETs /system/reserved-identifiers by page", async () => {
    authedJson.mockResolvedValueOnce(page([held("a")], 1, 1));
    await listAllReservedIdentifiers();
    expect(authedJson).toHaveBeenCalledTimes(1);
    expect(authedJson).toHaveBeenCalledWith("/api/system/reserved-identifiers?page=1&pageSize=200");
  });

  it("the release POSTs the legacy body to /system/reserved-identifiers/release", async () => {
    authedJson.mockResolvedValue({
      rdid: "a",
      reason: "orphan",
      freed: true,
      aliasesRemoved: 0,
      stillHeldBy: [],
      renamedTo: null,
      children: [],
    });
    const { result } = renderHook(() => useReleaseReservedIdentifier(), { wrapper });
    await result.current.mutateAsync({
      rdid: "a",
      entityType: "ecosystem",
      entityId: "e1",
      reason: "orphan",
      heldSince: null,
      releasable: true,
    });
    expect(authedJson).toHaveBeenCalledWith("/api/system/reserved-identifiers/release", {
      method: "POST",
      body: JSON.stringify({ rdid: "a", entityType: "ecosystem", entityId: "e1" }),
    });
  });
});

describe("the list walks every page", () => {
  it("keeps asking until a short page", async () => {
    authedJson
      .mockResolvedValueOnce(page([held("a"), held("b")], 1, 3, 2))
      .mockResolvedValueOnce(page([held("c")], 2, 3, 2));
    const { rows } = await listAllReservedIdentifiers();
    expect(rows.map((r) => r.rdid)).toEqual(["a", "b", "c"]);
    expect(authedJson).toHaveBeenLastCalledWith(
      "/api/system/reserved-identifiers?page=2&pageSize=200",
    );
  });

  it("stops at the reported total even when the last page is full", async () => {
    authedJson.mockResolvedValueOnce(page([held("a"), held("b")], 1, 2, 2));
    await listAllReservedIdentifiers();
    expect(authedJson).toHaveBeenCalledTimes(1);
  });

  it("stops on an empty page", async () => {
    authedJson.mockResolvedValueOnce(page([], 1, 0));
    await expect(listAllReservedIdentifiers()).resolves.toEqual({ rows: [], truncated: false });
  });

  it("carries the route's truncated flag when any page sets it", async () => {
    authedJson
      .mockResolvedValueOnce(page([held("a"), held("b")], 1, 3, 2, true))
      .mockResolvedValueOnce(page([held("c")], 2, 3, 2));
    const { rows, truncated } = await listAllReservedIdentifiers();
    expect(rows.map((r) => r.rdid)).toEqual(["a", "b", "c"]);
    expect(truncated).toBe(true);
  });

  it("maps each row to the domain type", async () => {
    authedJson.mockResolvedValueOnce(page([held("a")], 1, 1));
    const { result } = renderHook(() => useReservedIdentifiers(), { wrapper });
    await waitFor(() => expect(result.current.isSuccess).toBe(true));
    expect(result.current.data).toEqual({
      rows: [
        {
          rdid: "a",
          entityType: "ecosystem",
          entityId: "id-a",
          reason: "orphan",
          heldSince: "2026-01-01T00:00:00Z",
          releasable: true,
        },
      ],
      truncated: false,
    });
  });
});

describe("the release answer", () => {
  it("maps renamedTo to placeholder and keeps the freed children", async () => {
    authedJson.mockResolvedValue({
      rdid: "a",
      reason: "deleted-entity",
      freed: true,
      aliasesRemoved: 2,
      stillHeldBy: [],
      renamedTo: "a-deleted-1",
      children: [
        {
          rdid: "a.b",
          reason: "deleted-entity",
          freed: true,
          aliasesRemoved: 0,
          stillHeldBy: ["x"],
          renamedTo: null,
        },
      ],
    });
    const { result } = renderHook(() => useReleaseReservedIdentifier(), { wrapper });
    const out = await result.current.mutateAsync({
      rdid: "a",
      entityType: "ecosystem",
      entityId: "e1",
      reason: "deleted-entity",
      heldSince: null,
      releasable: true,
    });
    expect(out).toEqual({
      rdid: "a",
      reason: "deleted-entity",
      freed: true,
      placeholder: "a-deleted-1",
      aliasesRemoved: 2,
      stillHeldBy: [],
      children: [
        {
          rdid: "a.b",
          reason: "deleted-entity",
          freed: true,
          aliasesRemoved: 0,
          stillHeldBy: ["x"],
          children: [],
        },
      ],
    });
  });
});
