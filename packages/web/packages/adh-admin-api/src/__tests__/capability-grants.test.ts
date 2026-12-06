// The users page reads its Roles column from the admin route `GET /api/auth/capabilities`, which
// answers one bare array of camelCase `{userId, capability}`; the join reads `{user_id, capability}`,
// so the client copies each grant across.
import { beforeEach, describe, expect, it, vi } from "vitest";

const { authedJson } = vi.hoisted(() => ({ authedJson: vi.fn() }));
vi.mock("../http", async (importOriginal) => ({
  ...(await importOriginal<typeof import("../http")>()),
  authedJson,
}));

const { fetchCapabilityGrants, toUserRows } = await import("../admin");

describe("fetchCapabilityGrants", () => {
  beforeEach(() => {
    authedJson.mockReset();
  });

  it("reads the whole array from the legacy route and hands toUserRows the grants", async () => {
    authedJson.mockResolvedValue([{ userId: "u1", capability: "admin" }]);
    const caps = await fetchCapabilityGrants();
    expect(authedJson).toHaveBeenCalledWith("/api/auth/capabilities");
    expect(caps).toEqual([{ user_id: "u1", capability: "admin" }]);
    const rows = toUserRows([{ id: "u1", created: 0 } as never], caps);
    expect(rows[0]?.capabilities).toEqual(["admin"]);
  });

  it("drops a bare capability name, which only a ?userId read answers", async () => {
    authedJson.mockResolvedValue(["admin", { userId: "u2", capability: "developer" }]);
    expect(await fetchCapabilityGrants()).toEqual([{ user_id: "u2", capability: "developer" }]);
  });

  it("fails when the read fails, rather than showing a Roles column with no grants", async () => {
    authedJson.mockRejectedValue(new Error("forbidden"));
    await expect(fetchCapabilityGrants()).rejects.toThrow(/forbidden/);
  });
});
