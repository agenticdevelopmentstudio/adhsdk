// @vitest-environment jsdom
import { cleanup, fireEvent, render, screen, waitFor, within } from "@testing-library/react";
import { afterEach, beforeEach, describe, expect, it, vi } from "vitest";
import type { NewItemPermission } from "@adh-sdk/data/security";

// The access screen's "New items": what a bucket and each of its types give new items, set by whoever may
// change its permissions and read by everybody else.

const { api } = vi.hoisted(() => ({ api: { newItems: vi.fn(), setNewItems: vi.fn() } }));
vi.mock("@adh-sdk/data/security", async (importOriginal) => ({
  ...(await importOriginal<typeof import("@adh-sdk/data/security")>()),
  bucketItemsApi: api,
}));

import { NewItemsSection } from "./NewItemsSection";

const unset: NewItemPermission = { permission: "R", from: "unset", own: null, yours: "C,R,U,D" };
/** What the backend holds, by type id; "" is the bucket. */
let held: Record<string, NewItemPermission>;
let bucket = 0;
const show = () => {
  // A bucket of its own each time, since the reads are cached by it.
  bucket += 1;
  render(<NewItemsSection bucketId={`b${bucket}`} bucketTypes={[{ id: "t1", name: "links" }]} />);
};
const toggles = (name: string) => screen.findByRole("group", { name: `New items: ${name}` });
const on = (group: HTMLElement) =>
  within(group)
    .getAllByRole("button", { pressed: true })
    .map((b) => b.textContent)
    .join("");

beforeEach(() => {
  held = { "": { ...unset }, t1: { ...unset } };
  api.newItems.mockImplementation(async (_b: string, t: string | null) => held[t ?? ""] ?? null);
  api.setNewItems.mockImplementation(async (_b: string, t: string | null, p: string | null) => {
    held[t ?? ""] =
      p === null ? { ...unset } : { permission: p, from: t ? "bucket_type" : "bucket", own: p, yours: "C,R,U,D" };
  });
});
afterEach(() => {
  cleanup();
  vi.clearAllMocks();
});

describe("NewItemsSection", () => {
  it("shows a bucket nobody has set one for as read only, and its types", async () => {
    show();
    expect(on(await toggles("Whole bucket"))).toBe("R");
    expect(on(await toggles("links"))).toBe("R");
    expect(screen.getAllByText("Not set: read only")).toHaveLength(2);
  });

  it("lets whoever may change its permissions set it, for the bucket and for one type, and clear it", async () => {
    show();
    fireEvent.click(within(await toggles("Whole bucket")).getByRole("button", { name: "U" }));
    await waitFor(() => expect(api.setNewItems).toHaveBeenCalledWith(`b${bucket}`, null, "R,U"));
    await waitFor(async () => expect(on(await toggles("Whole bucket"))).toBe("RU"));
    fireEvent.click(within(await toggles("links")).getByRole("button", { name: "R" }));
    await waitFor(() => expect(api.setNewItems).toHaveBeenLastCalledWith(`b${bucket}`, "t1", ""));
    expect(await screen.findByText("Set here: nothing")).toBeTruthy();
    fireEvent.click(await screen.findByRole("button", { name: "Clear new items: links" }));
    await waitFor(() => expect(api.setNewItems).toHaveBeenLastCalledWith(`b${bucket}`, "t1", null));
  });

  it("saves no more than the caller holds where it is set to more", async () => {
    held[""] = { permission: "R,U,D", from: "bucket", own: "R,U,D", yours: "C,R,U" };
    show();
    const whole = await toggles("Whole bucket");
    expect(on(whole)).toBe("RU");
    fireEvent.click(within(whole).getByRole("button", { name: "U" }));
    await waitFor(() => expect(api.setNewItems).toHaveBeenCalledWith(`b${bucket}`, null, "R"));
  });

  it("offers no more than the caller holds", async () => {
    held[""] = { ...unset, yours: "C,R,U" };
    show();
    const group = await toggles("Whole bucket");
    expect(within(group).getByRole("button", { name: "D" })).toHaveProperty("disabled", true);
    expect(within(group).getByRole("button", { name: "U" })).toHaveProperty("disabled", false);
  });

  it("is read, and not changed, by somebody who may not change permissions", async () => {
    held = { "": { ...unset, yours: "R" }, t1: { ...unset, yours: "R", permission: "R,U", from: "bucket_type", own: "R,U" } };
    show();
    expect(on(await toggles("links"))).toBe("RU");
    for (const name of ["Whole bucket", "links"])
      for (const b of within(await toggles(name)).getAllByRole("button")) expect(b).toHaveProperty("disabled", true);
    expect(screen.queryByRole("button", { name: /^Clear/ })).toBeNull();
  });

  it("says a failed save, and keeps the value", async () => {
    api.setNewItems.mockRejectedValue(new Error("not yours to set"));
    show();
    fireEvent.click(within(await toggles("Whole bucket")).getByRole("button", { name: "U" }));
    expect(await screen.findByText("not yours to set")).toBeTruthy();
    expect(on(await toggles("Whole bucket"))).toBe("R");
  });

  it("draws nothing for a bucket that holds no items", async () => {
    held = {};
    show();
    await waitFor(() => expect(api.newItems).toHaveBeenCalled());
    await waitFor(() => expect(screen.queryByText("New items")).toBeNull());
  });
});
