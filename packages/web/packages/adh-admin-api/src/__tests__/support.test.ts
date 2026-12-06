// The operator's side of consented support access, moved here from @adh-sdk/data/support. It
// calls the legacy admin routes (camelCase bodies, `{ items, hasMore }` pages), so only the
// transport is stubbed and the path, method, query and body each call puts on the wire are
// asserted, along with the mapping into data's `SupportAdminGrant` and read-log rows.
import { beforeEach, describe, expect, it, vi } from "vitest";

const authedJson = vi.fn();
const authedRequest = vi.fn();
vi.mock("../http", async (importOriginal) => ({
  ...(await importOriginal<typeof import("../http")>()),
  authedJson,
  authedRequest,
}));

const { operatorSupportApi, SUPPORT_OPERATOR_KEY } = await import("../support");

const ECO = "0b9c4a52-6c3e-4d7e-9a1f-2f4c1d2e3a4b";
const GRANT = "5f0e1d2c-3b4a-4958-8776-655443322110";

const legacyGrant = (over: Record<string, unknown> = {}) => ({
  id: GRANT,
  ecosystemId: ECO,
  target: { kind: "customer", id: "cust-1", displayName: "Sam" },
  grantee: { kind: "operator", displayName: "Ana", roleLabel: "Operator" },
  reason: "Your export failed and I need to see the notes it skipped.",
  scope: "read_all",
  consent: "customer",
  status: "pending",
  requestedHours: 24,
  requestedAt: "2026-11-20T10:00:00.000Z",
  decision: null,
  decidedAt: null,
  expiresAt: null,
  revokedAt: null,
  revokedByKind: null,
  ...over,
});

const call = (m: typeof authedJson, i = 0) => {
  const [url, init] = m.mock.calls[i] as [string, RequestInit | undefined];
  const u = new URL(url, "https://x.test");
  return { path: u.pathname, params: Object.fromEntries(u.searchParams), init };
};

beforeEach(() => {
  authedJson.mockReset();
  authedRequest.mockReset();
  authedRequest.mockResolvedValue(undefined);
});

describe("operatorSupportApi", () => {
  it("lists with the status, consent and cursor filters on the legacy route", async () => {
    authedJson.mockResolvedValueOnce({ items: [legacyGrant({ id: "g1" })], hasMore: true });
    const page = await operatorSupportApi.list({ status: "live", consent: "break_glass", cursor: "g0" });
    const c = call(authedJson);
    expect(c.path).toBe("/api/system/support-grants");
    expect(c.params).toEqual({ status: "live", consent: "break_glass", cursor: "g0", limit: "50" });
    expect(page.nextCursor).toBe("g1");
    expect(page.items[0]).toEqual(
      expect.objectContaining({ id: "g1", ecosystemId: ECO, granteeName: "Ana", granteeRole: "Operator",
        requestedFor: 24, targetId: "cust-1", targetName: "Sam", status: "pending" }),
    );
  });

  it("has no next cursor on the last page", async () => {
    authedJson.mockResolvedValueOnce({ items: [legacyGrant()], hasMore: false });
    expect((await operatorSupportApi.list()).nextCursor).toBeNull();
  });

  it("POSTs a request naming the target's kind, in the legacy field names", async () => {
    authedJson.mockResolvedValueOnce({
      grant: legacyGrant({ target: { kind: "account", id: "acc-1", displayName: null } }),
    });
    const grant = await operatorSupportApi.request({ targetKind: "account", targetId: "acc-1", reason: "Because." });
    const c = call(authedJson);
    expect(c.path).toBe("/api/system/support-grants");
    expect(c.init?.method).toBe("POST");
    expect(JSON.parse(String(c.init?.body))).toEqual({ targetKind: "account", targetId: "acc-1", reason: "Because." });
    expect(grant.targetId).toBe("acc-1");
    expect(grant.targetName).toBeNull();
  });

  it("POSTs break glass with the attestation and its reference", async () => {
    authedJson.mockResolvedValueOnce({ grant: legacyGrant({ consent: "break_glass" }) });
    await operatorSupportApi.breakGlass({
      targetKind: "customer",
      targetId: "cust-1",
      ecosystemId: ECO,
      reason: "Data loss in progress.",
      hours: 2,
      attestation: "I attest that this access is needed to stop an active loss of data.",
      attestationRef: "INC-42",
    });
    const c = call(authedJson);
    expect(c.path).toBe("/api/system/support-grants/break-glass");
    expect(c.init?.method).toBe("POST");
    expect(JSON.parse(String(c.init?.body))).toEqual({
      targetKind: "customer",
      targetId: "cust-1",
      ecosystemId: ECO,
      reason: "Data loss in progress.",
      hours: 2,
      attestation: "I attest that this access is needed to stop an active loss of data.",
      attestationRef: "INC-42",
    });
  });

  it("revokes by id on the legacy route", async () => {
    await operatorSupportApi.revoke(GRANT);
    const [url, init] = authedRequest.mock.calls[0] as [string, RequestInit];
    expect(url).toBe(`/api/system/support-grants/${GRANT}/revoke`);
    expect(init.method).toBe("POST");
  });

  it("reads one grant's log with the actor's method, by grantId", async () => {
    authedJson.mockResolvedValueOnce({
      items: [
        {
          id: "a1",
          grantId: GRANT,
          actorId: "op-1",
          method: "GET",
          path: `/v1/support/grants/${GRANT}/data/content/notes`,
          route: null,
          requestId: "req-1",
          at: "2026-11-20T12:00:00.000Z",
        },
      ],
      hasMore: false,
    });
    const page = await operatorSupportApi.access({ grantId: GRANT });
    const c = call(authedJson);
    expect(c.path).toBe("/api/system/support-access");
    expect(c.params).toEqual({ grantId: GRANT, limit: "50" });
    expect(page.items[0]).toEqual(expect.objectContaining({ grantId: GRANT, method: "GET", granteeName: null }));
    expect(page.nextCursor).toBeNull();
  });

  it("keeps the operator query key, so caches and invalidations still match", () => {
    expect(SUPPORT_OPERATOR_KEY).toEqual(["support", "operator"]);
  });
});
