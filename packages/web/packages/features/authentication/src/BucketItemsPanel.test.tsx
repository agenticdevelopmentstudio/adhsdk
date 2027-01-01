// @vitest-environment jsdom
import { cleanup, fireEvent, render, screen, waitFor, within } from "@testing-library/react";
import { afterEach, beforeEach, describe, expect, it, vi } from "vitest";
import type { BucketItem, NewItemPermission } from "@adh-sdk/data/security";

// The items in a bucket's type: each with what it allows, which its owner alone changes, up to what new items
// get and no further; and the caller's own rows put in with that or less.

const { api } = vi.hoisted(() => ({
  api: { newItems: vi.fn(), list: vi.fn(), place: vi.fn(), setPermission: vi.fn(), takeOut: vi.fn() },
}));
vi.mock("@adh-sdk/data/security", async (importOriginal) => ({
  ...(await importOriginal<typeof import("@adh-sdk/data/security")>()),
  bucketItemsApi: api,
}));

import { BucketItemsPanel } from "./BucketItemsPanel";

let said: NewItemPermission | null;
let items: BucketItem[];
let bucket = 0;
const item = (id: string, more: Partial<BucketItem> = {}): BucketItem => ({
  id,
  permission: "R",
  mine: false,
  placedByMe: false,
  byKind: false,
  placedAt: null,
  ...more,
});
const show = (candidates?: { id: string; label: string }[]) => {
  bucket += 1;
  render(<BucketItemsPanel bucketId={`p${bucket}`} typeId="t1" candidates={candidates} />);
};
const letters = (group: HTMLElement) =>
  within(group)
    .getAllByRole("button")
    .map((b) => b.textContent)
    .join("");
const allows = (id: string) => screen.findByRole("group", { name: `What ${id} allows` });

beforeEach(() => {
  said = { permission: "R,U", from: "bucket", own: null, yours: "C,R" };
  items = [];
  api.newItems.mockImplementation(async () => said);
  api.list.mockImplementation(async () => items);
  api.place.mockResolvedValue(item("x"));
  api.setPermission.mockResolvedValue(item("x"));
  api.takeOut.mockResolvedValue(undefined);
});
afterEach(() => {
  cleanup();
  vi.clearAllMocks();
});

describe("BucketItemsPanel", () => {
  it("shows what each item allows, and only its owner changes it", async () => {
    items = [item("mine", { mine: true }), item("theirs", { permission: "R,U" })];
    show();
    expect(letters(await allows("mine"))).toBe("RU");
    for (const b of within(await allows("theirs")).getAllByRole("button")) expect(b).toHaveProperty("disabled", true);
    fireEvent.click(within(await allows("mine")).getByRole("button", { name: "R" }));
    await waitFor(() => expect(api.setPermission).toHaveBeenCalledWith(`p${bucket}`, "t1", "mine", ""));
  });

  it("offers its owner no letter above what new items get, but one it has already", async () => {
    said = { ...said!, permission: "R" };
    items = [item("plain", { mine: true }), item("older", { mine: true, permission: "R,D" })];
    show();
    expect(letters(await allows("plain"))).toBe("R");
    expect(letters(await allows("older"))).toBe("RD");
  });

  it("takes out one’s own, one that oneself placed, and with D anybody’s", async () => {
    items = [item("mine", { mine: true }), item("placed", { placedByMe: true }), item("theirs")];
    show();
    const out = (id: string) => screen.queryByRole("button", { name: `Take ${id} out of the bucket` });
    await allows("mine");
    expect([!!out("mine"), !!out("placed"), !!out("theirs")]).toEqual([true, true, false]);
    fireEvent.click(out("mine")!);
    await waitFor(() => expect(api.takeOut).toHaveBeenCalledWith(`p${bucket}`, "t1", "mine"));
    cleanup();
    said = { ...said!, yours: "R,D" };
    show();
    await allows("theirs");
    expect(out("theirs")).not.toBeNull();
  });

  it("puts a row in with what new items get, or with less, and offers no more", async () => {
    show([{ id: "r1", label: "Plan" }]);
    fireEvent.change(await screen.findByRole("combobox"), { target: { value: "r1" } });
    const choice = screen.getByRole("group", { name: "What this item allows" });
    expect(letters(choice)).toBe("RU");
    fireEvent.click(screen.getByRole("button", { name: "Share" }));
    await waitFor(() => expect(api.place).toHaveBeenCalledWith(`p${bucket}`, "t1", "r1", undefined));
    await waitFor(() => expect(screen.getByRole("combobox")).toHaveProperty("value", ""));
    fireEvent.change(screen.getByRole("combobox"), { target: { value: "r1" } });
    fireEvent.click(within(choice).getByRole("button", { name: "U" }));
    fireEvent.click(screen.getByRole("button", { name: "Share" }));
    await waitFor(() => expect(api.place).toHaveBeenLastCalledWith(`p${bucket}`, "t1", "r1", "R"));
  });

  it("names its letters each by itself, and a click on the caption switches none", async () => {
    show();
    const choice = await screen.findByRole("group", { name: "What this item allows" });
    fireEvent.click(screen.getByText("People on the bucket may"));
    fireEvent.click(screen.getByText(/Allow less if you like/));
    for (const name of ["R", "U"])
      expect(within(choice).getByRole("button", { name }).getAttribute("aria-pressed")).toBe("true");
  });

  it("says why a row was not put in, and keeps what was chosen", async () => {
    api.place.mockRejectedValue(new Error("only its owner puts a row in a bucket"));
    show([{ id: "r1", label: "Plan" }]);
    fireEvent.change(await screen.findByRole("combobox"), { target: { value: "r1" } });
    fireEvent.click(screen.getByRole("button", { name: "Share" }));
    expect(await screen.findByText("only its owner puts a row in a bucket")).toBeTruthy();
    expect(screen.getByRole("combobox")).toHaveProperty("value", "r1");
  });

  it("shows somebody who adds and does not read what they share there, to close or take out", async () => {
    said = { ...said!, yours: "C" };
    items = [item("mine", { mine: true, placedByMe: true })];
    show();
    expect(letters(await allows("mine"))).toBe("RU");
    fireEvent.click(screen.getByRole("button", { name: "Take mine out of the bucket" }));
    await waitFor(() => expect(api.takeOut).toHaveBeenCalledWith(`p${bucket}`, "t1", "mine"));
    cleanup();
    items = [];
    show();
    expect(await screen.findByText("You share nothing here yet.")).toBeTruthy();
    cleanup();
    said = { ...said!, yours: "" };
    api.list.mockClear();
    show();
    await screen.findByText("You share nothing here yet.");
    expect(api.list).not.toHaveBeenCalled();
  });

  it("offers nothing to add without C, and draws nothing where a bucket holds no items", async () => {
    said = { ...said!, yours: "R" };
    show();
    expect(await screen.findByText("Nothing is shared here yet.")).toBeTruthy();
    expect(screen.queryByRole("button", { name: "Share" })).toBeNull();
    cleanup();
    said = null;
    show();
    await waitFor(() => expect(api.newItems).toHaveBeenCalledTimes(2));
    expect(screen.queryByText("Shared in this bucket")).toBeNull();
  });
});
