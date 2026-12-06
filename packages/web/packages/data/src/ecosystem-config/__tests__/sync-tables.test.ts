// Recipe: adhsdk ecosystem-config, sync-tables topic (vectors ecosystem-config-024..028).
// The http boundary is mocked so each test asserts the exact request the client sends and the
// camelCase rows it hands back. The client has one route family, /v1/ecosystems/{id}/sync_tables.
import { describe, expect, it, vi, beforeEach } from "vitest";

const { authedJson, listAllV1 } = vi.hoisted(() => ({ authedJson: vi.fn(), listAllV1: vi.fn() }));
vi.mock("../../http", () => ({ authedJson, listAllV1 }));

import { enrollmentCursor, schemaOf, syncTablesApi } from "../sync-tables";

interface Wire {
  id: string;
  resource: string;
  scope: string;
  push_mode: string;
  default_enabled: boolean;
  enabled: boolean;
  overridden: boolean;
}

const wire = (o: Partial<Wire> & { resource: string }): Wire => ({
  id: o.resource,
  scope: "owner",
  push_mode: "generic",
  default_enabled: true,
  enabled: true,
  overridden: false,
  ...o,
});

/** Every path the client asked for, list reads and writes alike. */
const calledPaths = (): string[] => [
  ...listAllV1.mock.calls.map((c) => c[0] as string),
  ...authedJson.mock.calls.map((c) => c[0] as string),
];

beforeEach(() => {
  authedJson.mockReset();
  listAllV1.mockReset();
});

describe("schemaOf (ecosystem-config-028)", () => {
  it("ecosystem-config-028: reads the schema off the prefix before the first dot", () => {
    expect(schemaOf({ resource: "content.feed" })).toBe("content");
    expect(schemaOf({ resource: "persona_memory.links" })).toBe("persona_memory");
    expect(schemaOf({ resource: "content.feed.items" })).toBe("content");
  });
});

describe("the one route family (4.2.17, 4.2.18, 4.4.9)", () => {
  it("every call is to /api/v1/ecosystems/{id}/sync_tables", async () => {
    listAllV1.mockResolvedValue([wire({ resource: "content.notes" })]);
    authedJson
      .mockResolvedValueOnce({ tables: [wire({ resource: "content.notes", overridden: true })] })
      .mockResolvedValueOnce({ id: "content.notes", object: "resource", deleted: true });

    await syncTablesApi.get("eco-1");
    await syncTablesApi.setOverride("eco-1", "content.notes", true);
    await syncTablesApi.clearOverride("eco-1", "content.notes");

    expect(listAllV1).toHaveBeenNthCalledWith(1, "/api/v1/ecosystems/eco-1/sync_tables", {}, {
      cursorOf: enrollmentCursor,
    });
    expect(authedJson).toHaveBeenNthCalledWith(
      1,
      "/api/v1/ecosystems/eco-1/sync_tables/content.notes",
      { method: "POST", body: JSON.stringify({ enabled: true }) },
    );
    expect(authedJson).toHaveBeenNthCalledWith(
      2,
      "/api/v1/ecosystems/eco-1/sync_tables/content.notes",
      { method: "DELETE" },
    );
    const paths = calledPaths();
    expect(paths).toHaveLength(4);
    for (const path of paths) {
      expect(path.startsWith("/api/v1/ecosystems/eco-1/sync_tables")).toBe(true);
    }
  });

  // Vector ecosystem-config-025.
  it("has no admin family: syncTablesApi takes no family and no call reaches /sync/tables", async () => {
    // A client object, not a factory over a family.
    expect(typeof syncTablesApi).toBe("object");
    expect(Object.keys(syncTablesApi).sort()).toEqual(["clearOverride", "get", "setOverride"]);

    listAllV1.mockResolvedValue([]);
    authedJson
      .mockResolvedValueOnce({ tables: [] })
      .mockResolvedValueOnce({ id: "content.notes", object: "resource", deleted: true });
    await syncTablesApi.get("eco-1");
    await syncTablesApi.setOverride("eco-1", "content.notes", false);
    await syncTablesApi.clearOverride("eco-1", "content.notes");

    for (const path of calledPaths()) {
      expect(path).not.toContain("/sync/tables");
      expect(path).not.toContain("/resources/");
    }
  });
});

describe("reading the catalog (ecosystem-config-026)", () => {
  it("ecosystem-config-026: drains the list and maps snake_case to camelCase", async () => {
    listAllV1.mockResolvedValueOnce([
      wire({ resource: "content.feed", push_mode: "route", default_enabled: false }),
    ]);
    await expect(syncTablesApi.get("eco-1")).resolves.toEqual([
      {
        resource: "content.feed",
        scope: "owner",
        pushMode: "route",
        defaultEnabled: false,
        enabled: true,
        overridden: false,
      },
    ]);
    expect(listAllV1).toHaveBeenCalledWith("/api/v1/ecosystems/eco-1/sync_tables", {}, {
      cursorOf: enrollmentCursor,
    });
  });

  it("ecosystem-config-038: pages by the row's id, which is its resource", () => {
    expect(enrollmentCursor(wire({ resource: "content.feed" }))).toBe("content.feed");
    expect(enrollmentCursor({ resource: "content.feed" })).toBeUndefined();
  });

  it("encodes the ecosystem id", async () => {
    listAllV1.mockResolvedValueOnce([]);
    await syncTablesApi.get("a/b");
    expect(listAllV1).toHaveBeenCalledWith("/api/v1/ecosystems/a%2Fb/sync_tables", {}, { cursorOf: enrollmentCursor });
  });
});

describe("setting an override (ecosystem-config-024)", () => {
  it("ecosystem-config-024: POSTs to /ecosystems/{id}/sync_tables/{resource}", async () => {
    authedJson.mockResolvedValueOnce({
      tables: [wire({ resource: "content.notes", enabled: true, overridden: true })],
    });
    const tables = await syncTablesApi.setOverride("eco-1", "content.notes", true);
    expect(authedJson).toHaveBeenCalledWith("/api/v1/ecosystems/eco-1/sync_tables/content.notes", {
      method: "POST",
      body: JSON.stringify({ enabled: true }),
    });
    expect(tables[0]).toMatchObject({ enabled: true, overridden: true, defaultEnabled: true });
  });
});

describe("the refreshed catalog a write returns (ecosystem-config-033)", () => {
  it("ecosystem-config-033: setOverride returns the whole catalog mapped from `tables`, not one row", async () => {
    authedJson.mockResolvedValueOnce({
      tables: [
        wire({ resource: "content.notes", enabled: true, overridden: true }),
        wire({ resource: "content.feed", enabled: false, overridden: true, default_enabled: true }),
        wire({ resource: "mail.threads" }),
      ],
    });
    const tables = await syncTablesApi.setOverride("eco-1", "content.notes", true);
    expect(tables.map((t) => t.resource)).toEqual(["content.notes", "content.feed", "mail.threads"]);
    expect(tables[1]).toMatchObject({ pushMode: "generic", defaultEnabled: true, enabled: false });
  });
});

describe("clearing an override (ecosystem-config-027)", () => {
  it("ecosystem-config-027: DELETEs, then re-reads the catalog because /v1 answers a tombstone", async () => {
    authedJson.mockResolvedValueOnce({ id: "content.notes", object: "resource", deleted: true });
    listAllV1.mockResolvedValueOnce([wire({ resource: "content.notes" })]);
    const tables = await syncTablesApi.clearOverride("eco-1", "content.notes");
    expect(authedJson).toHaveBeenCalledWith("/api/v1/ecosystems/eco-1/sync_tables/content.notes", {
      method: "DELETE",
    });
    expect(listAllV1).toHaveBeenCalledWith("/api/v1/ecosystems/eco-1/sync_tables", {}, { cursorOf: enrollmentCursor });
    expect(tables).toHaveLength(1);
    expect(tables[0]!.overridden).toBe(false);
  });
});

describe("errors propagate", () => {
  it("a failed load rejects", async () => {
    listAllV1.mockRejectedValueOnce(new Error("HTTP 403 Forbidden"));
    await expect(syncTablesApi.get("eco-1")).rejects.toThrow("HTTP 403 Forbidden");
  });

  it("a failed write rejects", async () => {
    authedJson.mockRejectedValueOnce(new Error("HTTP 500"));
    await expect(
      syncTablesApi.setOverride("eco-1", "content.feed", false),
    ).rejects.toThrow("HTTP 500");
  });
});
