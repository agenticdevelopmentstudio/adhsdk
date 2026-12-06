// The admin move route: only the transport is stubbed, and the path, method and body are asserted.
import { beforeEach, describe, expect, it, vi } from "vitest";

const authedJson = vi.fn();
vi.mock("../http", async (importOriginal) => ({
  ...(await importOriginal<typeof import("../http")>()),
  authedJson,
}));

const { moveRowToEcosystem } = await import("../move");

beforeEach(() => authedJson.mockReset());

describe("moveRowToEcosystem", () => {
  it("moveRowToEcosystem posts to /api/ecosystem/move", async () => {
    authedJson.mockResolvedValueOnce({
      schema: "personas",
      table: "personas",
      id: "p1",
      from: "eco-a",
      to: "eco-b",
      dryRun: true,
      moved: { "personas.personas": 1, "personas.memories": 3 },
    });
    const res = await moveRowToEcosystem({
      schema: "personas",
      table: "personas",
      id: "p1",
      target: "eco-b",
      dryRun: true,
    });
    const [url, init] = authedJson.mock.calls[0] as [string, RequestInit];
    expect(url).toBe("/api/ecosystem/move");
    expect(init.method).toBe("POST");
    // The admin document names the flag `dryRun`, not the /v1 route's `dry_run`.
    expect(JSON.parse(String(init.body))).toEqual({
      schema: "personas",
      table: "personas",
      id: "p1",
      target: "eco-b",
      dryRun: true,
    });
    expect(res).toEqual({ moved: { "personas.personas": 1, "personas.memories": 3 } });
  });
});
