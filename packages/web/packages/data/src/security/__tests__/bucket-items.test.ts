import { beforeEach, describe, expect, it, vi } from "vitest";
import { bucketItemsApi } from "../bucket-items";

// What people share through a bucket of the hub, on the wire: the routes, the bodies, and a bucket that holds
// no items.

const fetchMock = vi.fn();
function reply(status: number, body?: unknown) {
  fetchMock.mockReset();
  fetchMock.mockImplementation(async () => ({
    ok: status < 300,
    status,
    json: async () => body,
    text: async () => JSON.stringify(body),
  }));
}
const sent = () => {
  const [url, init = {}] = fetchMock.mock.calls[0] as [string, RequestInit?];
  return { url: String(url), method: init.method, body: init.body ? JSON.parse(String(init.body)) : undefined };
};
const item = {
  id: "r1",
  object: "item",
  permission: "R",
  mine: true,
  placed_by_me: true,
  by_kind: false,
  placed_at: "2026-12-26T18:00:00.000Z",
};
const said = { permission: "R,U", from: "bucket", own: "R,U", yours: "C,R,U,D" };

beforeEach(() => {
  localStorage.clear();
  localStorage.setItem("auth_tokens", JSON.stringify({ accessToken: "tok-1", refreshToken: "" }));
  vi.stubGlobal("fetch", fetchMock);
});

describe("bucketItemsApi", () => {
  it("reads what new items get, of a bucket and of one type", async () => {
    reply(200, said);
    await expect(bucketItemsApi.newItems("b1")).resolves.toEqual(said);
    expect(sent().url).toBe("/api/v1/buckets/b1/new_item_permission");
    reply(200, said);
    await bucketItemsApi.newItems("b1", "t1");
    expect(sent().url).toBe("/api/v1/data/t1/new_item_permission?bucket=b1");
  });

  it("answers null where a bucket holds no items, and any other refusal as itself", async () => {
    reply(409, { error: { message: "no_items_here: …" } });
    await expect(bucketItemsApi.newItems("b1")).resolves.toBeNull();
    reply(403, { error: { message: "forbidden" } });
    await expect(bucketItemsApi.newItems("b1")).rejects.toMatchObject({ status: 403 });
  });

  it("sets it, the empty set included, and takes it off", async () => {
    reply(200, said);
    await bucketItemsApi.setNewItems("b1", "t1", "");
    expect(sent()).toEqual({
      url: "/api/v1/data/t1/new_item_permission",
      method: "POST",
      body: { bucket: "b1", permission: "" },
    });
    reply(200, {});
    await bucketItemsApi.setNewItems("b1", null, null);
    expect(sent()).toMatchObject({ url: "/api/v1/buckets/b1/new_item_permission", method: "DELETE" });
  });

  it("places a row, with a permission only when one is chosen", async () => {
    reply(200, item);
    await expect(bucketItemsApi.place("b1", "t1", "r1")).resolves.toEqual({
      id: "r1",
      permission: "R",
      mine: true,
      placedByMe: true,
      byKind: false,
      placedAt: "2026-12-26T18:00:00.000Z",
    });
    expect(sent()).toEqual({ url: "/api/v1/data/t1/items/r1", method: "POST", body: { bucket: "b1" } });
    reply(200, item);
    await bucketItemsApi.place("b1", "t1", "r1", "");
    expect(sent().body).toEqual({ bucket: "b1", permission: "" });
  });

  it("changes what an item allows, and takes it out", async () => {
    reply(200, item);
    await bucketItemsApi.setPermission("b1", "t1", "r1", "R");
    expect(sent()).toEqual({
      url: "/api/v1/data/t1/items/r1/permission",
      method: "POST",
      body: { bucket: "b1", permission: "R" },
    });
    reply(200, {});
    await bucketItemsApi.takeOut("b1", "t1", "r1");
    expect(sent()).toMatchObject({ url: "/api/v1/data/t1/items/r1?bucket=b1", method: "DELETE" });
  });
});
