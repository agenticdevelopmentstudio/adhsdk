// @vitest-environment jsdom
// Each admin call in admin.ts goes to its legacy route, with the legacy method, and the route's
// camelCase answer reaches the caller in the shape the function always returned.
//
// Covered here: the capabilities list, grant and revoke, the operators list, the identifier
// registry and the access audit. The messaging providers' five routes are covered in
// messaging-providers.test.ts and the operator log in operator-access.test.ts.
import { createElement, type ReactNode } from "react";
import { beforeEach, describe, expect, it, vi } from "vitest";
import { QueryClient, QueryClientProvider } from "@tanstack/react-query";
import { renderHook } from "@testing-library/react";

const { authedJson, authedRequest, listAllV1 } = vi.hoisted(() => ({
  authedJson: vi.fn(),
  authedRequest: vi.fn(),
  listAllV1: vi.fn(),
}));
// `withV1Query` is pure, so the real one builds the URLs under test; only the network is replaced.
vi.mock("../http", async (importOriginal) => ({
  ...(await importOriginal<typeof import("../http")>()),
  authedJson,
  authedRequest,
  listAllV1,
}));

const {
  fetchAccessAuditPage,
  fetchCapabilityGrants,
  listIdentifiers,
  listOperators,
  useGrantRole,
  useRevokeRole,
} = await import("../admin");

function wrapper({ children }: { children: ReactNode }) {
  const client = new QueryClient({ defaultOptions: { queries: { retry: false } } });
  return createElement(QueryClientProvider, { client }, children);
}

/** The path and the query of a URL the client asked for. */
function split(url: unknown): { path: string; q: URLSearchParams } {
  const s = String(url);
  const at = s.indexOf("?");
  return {
    path: at >= 0 ? s.slice(0, at) : s,
    q: new URLSearchParams(at >= 0 ? s.slice(at + 1) : ""),
  };
}

const auditRow = (id: string, over: Record<string, unknown> = {}) => ({
  id,
  ownerKind: "customer",
  ownerId: "owner-1",
  actorKind: "customer",
  actorId: "actor-1",
  actorEmail: "a@example.com",
  action: "role.assign",
  subjectKind: null,
  subjectId: null,
  targetFeature: null,
  targetItemId: null,
  roleId: null,
  before: null,
  after: { role: "editor" },
  at: "2026-11-21 10:00:00+00",
  ...over,
});

beforeEach(() => {
  authedJson.mockReset();
  authedRequest.mockReset();
  listAllV1.mockReset();
  authedRequest.mockResolvedValue(undefined);
});

describe("each admin call goes to its legacy route, with the legacy method", () => {
  it("GET /api/auth/capabilities", async () => {
    authedJson.mockResolvedValue([]);
    await fetchCapabilityGrants();
    expect(authedJson).toHaveBeenCalledWith("/api/auth/capabilities");
  });

  it("POST /api/auth/capabilities/grant, with the camelCase body", async () => {
    authedJson.mockResolvedValue({ userId: "u1", capability: "admin", granted: true });
    const { result } = renderHook(() => useGrantRole(), { wrapper });
    await result.current.mutateAsync({ userId: "u1", capability: "admin" });
    expect(authedJson).toHaveBeenCalledWith("/api/auth/capabilities/grant", {
      method: "POST",
      body: JSON.stringify({ userId: "u1", capability: "admin" }),
    });
  });

  it("POST /api/auth/capabilities/grant takes the older `role` spelling too", async () => {
    authedJson.mockResolvedValue({ userId: "u1", capability: "admin", granted: false });
    const { result } = renderHook(() => useGrantRole(), { wrapper });
    await result.current.mutateAsync({ userId: "u1", role: "admin" });
    expect(authedJson).toHaveBeenCalledWith("/api/auth/capabilities/grant", {
      method: "POST",
      body: JSON.stringify({ userId: "u1", capability: "admin" }),
    });
  });

  it("POST /api/auth/capabilities/revoke, read as a 204 request rather than JSON", async () => {
    const { result } = renderHook(() => useRevokeRole(), { wrapper });
    await result.current.mutateAsync({ userId: "u1", role: "admin" });
    expect(authedRequest).toHaveBeenCalledWith("/api/auth/capabilities/revoke", {
      method: "POST",
      body: JSON.stringify({ userId: "u1", capability: "admin" }),
    });
    expect(authedJson).not.toHaveBeenCalled();
  });

  it("GET /api/auth/capabilities/operators", async () => {
    authedJson.mockResolvedValue({ operators: [] });
    await listOperators();
    expect(authedJson).toHaveBeenCalledWith("/api/auth/capabilities/operators");
  });

  it("GET /api/registry/identifiers", async () => {
    authedJson.mockResolvedValue([]);
    await listIdentifiers({ entity_type: "ecosystem" });
    expect(split(authedJson.mock.calls[0]?.[0]).path).toBe("/api/registry/identifiers");
    // A GET: the only init is the caller's abort signal.
    expect(authedJson.mock.calls[0]?.[1]).toEqual({ signal: undefined });
  });

  it("GET /api/system/access-audit", async () => {
    authedJson.mockResolvedValue({ items: [], page: 1, pageSize: 100, total: 0 });
    await fetchAccessAuditPage(undefined, 100);
    expect(split(authedJson.mock.calls[0]?.[0]).path).toBe("/api/system/access-audit");
    expect(authedJson.mock.calls[0]?.[1]).toBeUndefined();
  });

  it("no admin call reaches a /v1 list walker", async () => {
    authedJson.mockResolvedValueOnce([]);
    authedJson.mockResolvedValueOnce({ operators: [] });
    authedJson.mockResolvedValueOnce([]);
    await fetchCapabilityGrants();
    await listOperators();
    await listIdentifiers({ q: "com." });
    expect(listAllV1).not.toHaveBeenCalled();
  });
});

describe("listOperators", () => {
  it("unwraps `operators` and keeps each row's camelCase fields", async () => {
    authedJson.mockResolvedValue({
      operators: [
        {
          id: "op-1",
          email: "op@example.com",
          name: "Op",
          createdAt: "2026-11-01T00:00:00.000Z",
          holdsAdmin: true,
        },
      ],
    });
    expect(await listOperators()).toEqual([
      {
        id: "op-1",
        email: "op@example.com",
        name: "Op",
        createdAt: "2026-11-01T00:00:00.000Z",
        holdsAdmin: true,
      },
    ]);
  });
});

describe("listIdentifiers", () => {
  it("sends each snake_case filter under the route's camelCase name", async () => {
    authedJson.mockResolvedValue([]);
    await listIdentifiers({ entity_type: "customer", entity_ids: "a,b" });
    const { q } = split(authedJson.mock.calls[0]?.[0]);
    expect(q.get("entityType")).toBe("customer");
    expect(q.get("entityIds")).toBe("a,b");
    expect(q.has("entity_type")).toBe(false);
    expect(q.has("entity_ids")).toBe(false);
  });

  it("passes camelCase filters, `q` and `limit` through, and leaves undefined ones off", async () => {
    authedJson.mockResolvedValue([]);
    await listIdentifiers({ q: "com.acme", limit: 20, entityType: "namespace", entityIds: undefined });
    const { q } = split(authedJson.mock.calls[0]?.[0]);
    expect(q.get("q")).toBe("com.acme");
    expect(q.get("limit")).toBe("20");
    expect(q.get("entityType")).toBe("namespace");
    expect(q.has("entityIds")).toBe(false);
  });

  it("maps the bare array onto RdidMapping, dropping createdBy", async () => {
    authedJson.mockResolvedValue([
      { rdid: "com.acme", entityType: "ecosystem", entityId: "e1", createdBy: null },
    ]);
    expect(await listIdentifiers({ entity_type: "ecosystem", entity_ids: "e1" })).toEqual([
      { rdid: "com.acme", entityType: "ecosystem", entityId: "e1" },
    ]);
  });
});

describe("fetchAccessAuditPage", () => {
  it("asks for page 1 by number, and maps camelCase rows onto the event", async () => {
    authedJson.mockResolvedValue({
      items: [auditRow("r1", { targetItemId: "item-1", roleId: "role-1" })],
      page: 1,
      pageSize: 100,
      total: 1,
    });
    const page = await fetchAccessAuditPage(undefined, 100);
    const { q } = split(authedJson.mock.calls[0]?.[0]);
    expect(q.get("page")).toBe("1");
    expect(q.get("pageSize")).toBe("100");
    expect(q.has("starting_after")).toBe(false);
    expect(page.hasMore).toBe(false);
    expect(page.items).toEqual([
      {
        id: "r1",
        ownerKind: "customer",
        ownerId: "owner-1",
        actorKind: "customer",
        actorId: "actor-1",
        actorEmail: "a@example.com",
        action: "role.assign",
        subjectKind: "",
        subjectId: "",
        targetFeature: "",
        targetItemId: "item-1",
        roleId: "role-1",
        before: "",
        after: JSON.stringify({ role: "editor" }),
        at: "2026-11-21 10:00:00+00",
      },
    ]);
  });

  it("hands back the next page's number as the cursor, and asks for that page by it", async () => {
    authedJson.mockResolvedValueOnce({
      items: [auditRow("p1-a"), auditRow("p1-b")],
      page: 1,
      pageSize: 2,
      total: 5,
    });
    authedJson.mockResolvedValueOnce({
      items: [auditRow("p2-a"), auditRow("p2-b")],
      page: 2,
      pageSize: 2,
      total: 5,
    });
    const first = await fetchAccessAuditPage(undefined, 2);
    expect(first.hasMore).toBe(true);
    expect(first.next).toBe("2");
    const second = await fetchAccessAuditPage("2", 2);
    expect(split(authedJson.mock.calls[1]?.[0]).q.get("page")).toBe("2");
    expect(second.hasMore).toBe(true);
    expect(second.next).toBe("3");
  });

  it("resolves a cursor with nothing remembered from earlier fetches", async () => {
    // A cursor from a hydrated cache or before a reload: no fetch in this module handed it out.
    authedJson.mockResolvedValueOnce({ items: [auditRow("p7-a")], page: 7, pageSize: 2, total: 13 });
    const page = await fetchAccessAuditPage("7", 2);
    expect(split(authedJson.mock.calls[0]?.[0]).q.get("page")).toBe("7");
    expect(page.hasMore).toBe(false);
  });

  it("ends the window when the last page is reached", async () => {
    authedJson.mockResolvedValueOnce({
      items: [auditRow("e1-a"), auditRow("e1-b")],
      page: 1,
      pageSize: 2,
      total: 3,
    });
    expect((await fetchAccessAuditPage(undefined, 2)).hasMore).toBe(true);
    authedJson.mockResolvedValueOnce({
      items: [auditRow("e2-a")],
      page: 2,
      pageSize: 2,
      total: 3,
    });
    const last = await fetchAccessAuditPage("2", 2);
    expect(last.hasMore).toBe(false);
    expect(last.next).toBeUndefined();
  });

  it("goes on past a saturated total while pages come back full", async () => {
    // `total` stops counting at 10,000, but the route still serves the rows after it.
    authedJson.mockResolvedValueOnce({
      items: [auditRow("c-a"), auditRow("c-b")],
      page: 5000,
      pageSize: 2,
      total: 10_000,
    });
    const atCap = await fetchAccessAuditPage("5000", 2);
    expect(atCap.hasMore).toBe(true);
    expect(atCap.next).toBe("5001");
    authedJson.mockResolvedValueOnce({
      items: [auditRow("c-c")],
      page: 5001,
      pageSize: 2,
      total: 10_000,
    });
    expect((await fetchAccessAuditPage("5001", 2)).hasMore).toBe(false);
  });

  it("refuses a cursor that is not a page number rather than restarting at page 1", async () => {
    await expect(fetchAccessAuditPage("never-seen", 100)).rejects.toThrow(/not a page cursor/);
    expect(authedJson).not.toHaveBeenCalled();
  });
});
