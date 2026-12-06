// @vitest-environment jsdom
// Recipe: adhsdk ecosystem-config, sync-tables topic (vector ecosystem-config-036).
import { type ReactNode } from "react";
import { act, renderHook, waitFor } from "@testing-library/react";
import { QueryClient, QueryClientProvider } from "@tanstack/react-query";
import { describe, expect, it, vi } from "vitest";

const { setOverride, clearOverride, get } = vi.hoisted(() => ({
  setOverride: vi.fn(),
  clearOverride: vi.fn(),
  get: vi.fn(),
}));
vi.mock("@adh-sdk/data/ecosystem-config", () => ({
  syncTablesApi: { get, setOverride, clearOverride },
}));

import {
  syncTablesKey,
  useClearSyncOverride,
  useSetSyncOverride,
  useSyncTables,
} from "./sync-tables-hooks";

const row = (resource: string, enabled: boolean) => ({
  resource,
  scope: "owner",
  pushMode: "generic",
  defaultEnabled: true,
  enabled,
  overridden: true,
});

const newClient = () =>
  new QueryClient({ defaultOptions: { queries: { retry: false }, mutations: { retry: false } } });

const wrapperFor =
  (qc: QueryClient) =>
  ({ children }: { children: ReactNode }) => (
    <QueryClientProvider client={qc}>{children}</QueryClientProvider>
  );

describe("the sync-tables hooks (4.2.18)", () => {
  it("the hooks take only an ecosystem id", async () => {
    // One parameter each: the ecosystem id. No route family.
    expect(useSyncTables.length).toBe(1);
    expect(useSetSyncOverride.length).toBe(1);
    expect(useClearSyncOverride.length).toBe(1);
    expect(syncTablesKey.length).toBe(1);

    const qc = newClient();
    const catalog = [row("content.notes", true)];
    get.mockResolvedValueOnce(catalog);
    const { result } = renderHook(() => useSyncTables("eco-1"), { wrapper: wrapperFor(qc) });
    await waitFor(() => expect(result.current.data).toEqual(catalog));
    expect(get).toHaveBeenCalledWith("eco-1");
    // The catalog is cached under the ecosystem alone.
    expect(qc.getQueryData(["ecosystem-config", "sync-tables", "eco-1"])).toEqual(catalog);
  });
});

describe("a sync-tables write", () => {
  it("ecosystem-config-036: replaces the cached catalog with the one the write returned, then refetches once it settles", async () => {
    const qc = newClient();
    const key = syncTablesKey("eco-1");
    qc.setQueryData(key, [row("content.notes", false)]);
    const returned = [row("content.notes", true), row("content.feed", true)];
    setOverride.mockResolvedValueOnce(returned);
    const order: string[] = [];
    const setData = vi.spyOn(qc, "setQueryData");
    const invalidate = vi.spyOn(qc, "invalidateQueries").mockImplementation((async () => {
      // By the time the refetch is requested, the returned catalog is already in the cache.
      order.push("invalidate");
      expect(qc.getQueryData(key)).toEqual(returned);
    }) as never);
    setData.mockImplementation(((k: unknown, d: unknown) => {
      order.push("set");
      return QueryClient.prototype.setQueryData.call(qc, k as never, d as never);
    }) as never);
    const { result } = renderHook(() => useSetSyncOverride("eco-1"), { wrapper: wrapperFor(qc) });
    await act(async () => {
      await result.current.mutateAsync({ resource: "content.notes", enabled: true });
    });
    expect(setOverride).toHaveBeenCalledWith("eco-1", "content.notes", true);
    expect(setData).toHaveBeenCalledWith(key, returned);
    expect(invalidate).toHaveBeenCalledTimes(1);
    expect(invalidate).toHaveBeenCalledWith({ queryKey: key });
    expect(order).toEqual(["set", "invalidate"]);
  });
});
