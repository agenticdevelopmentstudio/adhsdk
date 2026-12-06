// @vitest-environment jsdom
// The membership client at the http boundary: the lookup, the add and the removal go to the legacy
// `/customer/memberships` routes with the legacy method and camelCase names, and the lookup's bare
// array is grouped per user with each ecosystem's address resolved.
import { beforeEach, describe, expect, it, vi } from "vitest";
import { createElement, type ReactNode } from "react";
import { QueryClient, QueryClientProvider } from "@tanstack/react-query";
import { renderHook } from "@testing-library/react";

const { authedJson, authedRequest, listIdentifiers } = vi.hoisted(() => ({
  authedJson: vi.fn(),
  authedRequest: vi.fn(),
  listIdentifiers: vi.fn(),
}));
vi.mock("../http", async (importOriginal) => ({
  ...(await importOriginal<typeof import("../http")>()),
  authedJson,
  authedRequest,
}));
vi.mock("../admin", () => ({ listIdentifiers }));

const {
  fetchMemberships,
  previewCustomerTransfer,
  transferCustomer,
  useAddToEcosystem,
  useRemoveFromEcosystem,
} = await import(
  "../memberships"
);

const HUB = "00000000-0000-4000-8000-00000000a001";

function wrapper({ children }: { children: ReactNode }) {
  const client = new QueryClient({ defaultOptions: { queries: { retry: false } } });
  return createElement(QueryClientProvider, { client }, children);
}

beforeEach(() => {
  authedJson.mockReset();
  authedRequest.mockReset();
  listIdentifiers.mockReset();
  listIdentifiers.mockResolvedValue([]);
});

describe("each admin call goes to its legacy route, with the legacy method", () => {
  it("the lookup GETs /customer/memberships?userIds=", async () => {
    authedJson.mockResolvedValue([]);
    await fetchMemberships(["u1", "u2"]);
    expect(authedJson).toHaveBeenCalledWith("/api/customer/memberships?userIds=u1%2Cu2");
  });

  it("the add POSTs { userId, ecosystemId } to /customer/memberships", async () => {
    authedJson.mockResolvedValue({ userId: "u1", customerId: "c9", ecosystemId: "e1", created: true });
    const { result } = renderHook(() => useAddToEcosystem(), { wrapper });
    const out = await result.current.mutateAsync({ userId: "u1", ecosystemId: "e1" });
    expect(authedJson).toHaveBeenCalledWith("/api/customer/memberships", {
      method: "POST",
      body: JSON.stringify({ userId: "u1", ecosystemId: "e1" }),
    });
    expect(out).toEqual({ user_id: "u1", customer_id: "c9", ecosystem_id: "e1", created: true });
  });

  it("the add refuses an answer with no customerId rather than inventing an empty one", async () => {
    authedJson.mockResolvedValue({ userId: "u1", ecosystemId: "e1", created: true });
    const { result } = renderHook(() => useAddToEcosystem(), { wrapper });
    await expect(result.current.mutateAsync({ userId: "u1", ecosystemId: "e1" })).rejects.toThrow(
      /no customerId/,
    );
  });

  it("the removal DELETEs /customer/memberships/{customerId}", async () => {
    authedRequest.mockResolvedValue(new Response("{}"));
    const { result } = renderHook(() => useRemoveFromEcosystem(), { wrapper });
    await result.current.mutateAsync("c/9");
    expect(authedRequest).toHaveBeenCalledWith("/api/customer/memberships/c%2F9", {
      method: "DELETE",
    });
  });
});

describe("the lookup", () => {
  it("chunks the ids at 200 per call", async () => {
    authedJson.mockResolvedValue([]);
    const ids = Array.from({ length: 201 }, (_, i) => `u${i}`);
    await fetchMemberships(ids);
    expect(authedJson).toHaveBeenCalledTimes(2);
    expect(authedJson.mock.calls[1][0]).toBe("/api/customer/memberships?userIds=u200");
  });

  it("groups the rows per user, hub first, with each address resolved", async () => {
    authedJson.mockResolvedValue([
      { userId: "u1", customerId: "c2", ecosystemId: "e2" },
      { userId: "u1", customerId: "c1", ecosystemId: HUB },
      { userId: "u2", customerId: "c3", ecosystemId: "e2" },
    ]);
    listIdentifiers.mockResolvedValue([{ entityId: "e2", rdid: "acme" }]);
    const out = await fetchMemberships(["u1", "u2"]);
    expect(out.get("u1")).toEqual([
      { customerId: "c1", ecosystemId: HUB, rdid: null, isHub: true },
      { customerId: "c2", ecosystemId: "e2", rdid: "acme", isHub: false },
    ]);
    expect(out.get("u2")).toEqual([{ customerId: "c3", ecosystemId: "e2", rdid: "acme", isHub: false }]);
  });

  it("drops a row missing a field rather than placing it under undefined", async () => {
    authedJson.mockResolvedValue([{ userId: "u1", ecosystemId: "e2" }]);
    const out = await fetchMemberships(["u1"]);
    expect(out.size).toBe(0);
  });

  it("a failing chunk costs only that chunk", async () => {
    const warn = vi.spyOn(console, "warn").mockImplementation(() => {});
    authedJson.mockRejectedValue(new Error("500"));
    await expect(fetchMemberships(["u1"])).resolves.toEqual(new Map());
    warn.mockRestore();
  });
});

describe("customer transfer", () => {
  it("the transfer preview and transfer go to their legacy routes", async () => {
    authedJson.mockResolvedValueOnce({
      target: "eco-b",
      conflicts: [{ userId: "u1", constraint: "accounts_email_key", detail: "email taken" }],
    });
    const conflicts = await previewCustomerTransfer(["u1", "u2"], "eco-b");
    const [previewUrl] = authedJson.mock.calls[0] as [string];
    const u = new URL(previewUrl, "https://x.test");
    expect(u.pathname).toBe("/api/customer/transfer/preview");
    expect(Object.fromEntries(u.searchParams)).toEqual({ userIds: "u1,u2", target: "eco-b" });
    expect(conflicts).toEqual([
      { userId: "u1", constraint: "accounts_email_key", detail: "email taken" },
    ]);

    authedJson.mockResolvedValueOnce({ userId: "u1", from: "hub", to: "eco-b", moved: {} });
    await transferCustomer("u1", "eco-b");
    const [url, init] = authedJson.mock.calls[1] as [string, RequestInit];
    expect(url).toBe("/api/customer/transfer");
    expect(init.method).toBe("POST");
    expect(JSON.parse(String(init.body))).toEqual({ userId: "u1", target: "eco-b" });
  });

  it("a preview with no conflicts answers an empty list", async () => {
    authedJson.mockResolvedValueOnce({ target: "eco-b" });
    expect(await previewCustomerTransfer(["u1"], "eco-b")).toEqual([]);
  });
});
