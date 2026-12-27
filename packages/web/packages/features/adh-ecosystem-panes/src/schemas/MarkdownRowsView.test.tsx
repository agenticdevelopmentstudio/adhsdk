// @vitest-environment jsdom
import { act, cleanup, fireEvent, render, screen, waitFor, within } from "@testing-library/react";
import { afterEach, beforeEach, describe, expect, it, vi } from "vitest";

// The rows of a markdown-backed bucket table: each type lists through its own shelf's client, into
// the same `CrudTable` grid as every other bucket table, and a row opens in an editor dialog.

const { markdownApi } = vi.hoisted(() => ({
  markdownApi: { list: vi.fn(), get: vi.fn(), create: vi.fn(), update: vi.fn(), remove: vi.fn() },
}));
// Mocked at its SOURCE module, which the notes and docs shelf clients import it from — a mock of
// the barrel alone would leave those two reading the real one.
vi.mock("../../../../data/src/markdown/markdown", async (importOriginal) => ({
  ...(await importOriginal<typeof import("../../../../data/src/markdown/markdown")>()),
  markdownApi,
}));

const { bucketItemsApi } = vi.hoisted(() => ({
  bucketItemsApi: { newItems: vi.fn(), list: vi.fn(), place: vi.fn() },
}));
vi.mock("@adh-sdk/data/security", async (importOriginal) => ({
  ...(await importOriginal<typeof import("@adh-sdk/data/security")>()),
  bucketItemsApi,
}));

type Row = { id: string; title: string };
// The grid: its rows' titles, and the New / Edit / Delete a user would click.
vi.mock("@adh-sdk/crud", () => ({
  CrudTable: ({
    rows,
    canWrite,
    onNew,
    onEdit,
    onDelete,
  }: {
    rows: Row[];
    canWrite: boolean;
    onNew: () => void;
    onEdit: (row: Row) => void;
    onDelete: (row: Row) => void;
  }) => (
    <div>
      <span data-testid="row-titles">{rows.map((r) => r.title).join(", ")}</span>
      {canWrite && (
        <button type="button" onClick={onNew}>
          New
        </button>
      )}
      {rows.map((r) => (
        <span key={r.id}>
          <button type="button" onClick={() => onEdit(r)}>{`Edit ${r.title}`}</button>
          <button type="button" onClick={() => onDelete(r)}>{`Delete ${r.title}`}</button>
        </span>
      ))}
    </div>
  ),
}));

import { MarkdownRowsView } from "./MarkdownRowsView";

const doc = (id: string, title: string, visibility = "private") => ({
  id,
  title,
  tags: [],
  visibility,
});
const show = (type: string, ecosystemId = "eco-1") =>
  render(<MarkdownRowsView type={type} workspace="acme" ecosystemId={ecosystemId} />);
const SCOPE = { workspace: "acme", ecosystemId: "eco-1" };

beforeEach(() => {
  markdownApi.list.mockResolvedValue([]);
  markdownApi.get.mockResolvedValue({ content: "" });
  markdownApi.create.mockResolvedValue({});
  markdownApi.update.mockResolvedValue({});
  markdownApi.remove.mockResolvedValue(undefined);
});

afterEach(() => {
  cleanup();
  vi.clearAllMocks();
});

describe("MarkdownRowsView — which rows, and whose", () => {
  it.each([
    ["content.markdown", {}],
    ["content.papers", { visibility: "public" }],
    ["content.docs", { doc: true }],
    ["content.notes", { noted: true }],
  ])("%s lists through its shelf's own client, in the bucket's ecosystem", async (type, flags) => {
    show(type);
    await waitFor(() => expect(markdownApi.list).toHaveBeenCalledWith({}, { ...SCOPE, ...flags }));
  });

  it.each([
    ["content.markdown", {}],
    ["content.docs", { doc: true }],
    ["content.notes", { note: true }],
  ])("a new %s row is filed on its own shelf", async (type, marker) => {
    show(type);
    fireEvent.click(await screen.findByRole("button", { name: "New" }));
    const dialog = await screen.findByRole("dialog", { name: "New row" });
    fireEvent.change(within(dialog).getByRole("textbox", { name: "Markdown" }), {
      target: { value: "# Hello" },
    });
    await act(async () => {
      fireEvent.click(within(dialog).getByRole("button", { name: "Save" }));
    });
    expect(markdownApi.create).toHaveBeenCalledWith(
      { content: "# Hello", ...marker },
      SCOPE,
    );
  });

  // Papers are filtered by the SERVER: picking the public ones out of the first page of every
  // document hid any paper past that page (Mike, 2026-09-25). The view draws what it is sent.
  it("papers asks for the public rows and offers no New", async () => {
    markdownApi.list.mockResolvedValue([doc("d-2", "Paper", "public")]);
    show("content.papers");
    await waitFor(() => expect(screen.getByTestId("row-titles")).toHaveTextContent("Paper"));
    expect(screen.queryByRole("button", { name: "New" })).toBeNull();
  });

  // Two buckets never share one cache entry: a product's rows are that product's.
  it("a different bucket's ecosystem is a different request", async () => {
    markdownApi.list.mockResolvedValue([doc("d-1", "Mine")]);
    const view = show("content.markdown");
    await waitFor(() => expect(screen.getByTestId("row-titles")).toHaveTextContent("Mine"));
    markdownApi.list.mockResolvedValue([doc("d-9", "Theirs")]);
    view.rerender(<MarkdownRowsView type="content.markdown" workspace="acme" ecosystemId="eco-2" />);
    await waitFor(() => expect(screen.getByTestId("row-titles")).toHaveTextContent("Theirs"));
    expect(markdownApi.list).toHaveBeenLastCalledWith({}, { workspace: "acme", ecosystemId: "eco-2" });
  });
});

describe("MarkdownRowsView — editing a row", () => {
  it("an opened row stays read-only, and unsaveable, until its content arrives", async () => {
    markdownApi.list.mockResolvedValue([doc("d-1", "Draft")]);
    let land!: (loaded: { content: string }) => void;
    markdownApi.get.mockImplementationOnce(
      () =>
        new Promise((resolve) => {
          land = resolve;
        }),
    );
    show("content.markdown");
    fireEvent.click(await screen.findByRole("button", { name: "Edit Draft" }));
    const dialog = await screen.findByRole("dialog", { name: "Edit row" });
    const box = within(dialog).getByRole("textbox", { name: "Markdown" });
    const saveButton = within(dialog).getByRole("button", { name: "Save" });
    expect(box).toHaveAttribute("readonly");
    expect(box).toHaveAttribute("placeholder", "Loading…");
    // Even with text in the box, Save waits for the stored content.
    fireEvent.change(box, { target: { value: "# Mine" } });
    expect(saveButton).toBeDisabled();

    await act(async () => land({ content: "# Draft" }));
    expect(box).not.toHaveAttribute("readonly");
    expect(box).toHaveValue("# Draft");
    expect(saveButton).toBeEnabled();
    expect(markdownApi.get).toHaveBeenCalledWith("d-1", SCOPE);
  });

  it("a row that fails to load says why, and cannot be saved over", async () => {
    markdownApi.list.mockResolvedValue([doc("d-1", "Draft")]);
    markdownApi.get.mockRejectedValueOnce(new Error("Document not found."));
    show("content.markdown");
    fireEvent.click(await screen.findByRole("button", { name: "Edit Draft" }));
    const dialog = await screen.findByRole("dialog", { name: "Edit row" });
    expect(await within(dialog).findByText("Document not found.")).toBeInTheDocument();
    const box = within(dialog).getByRole("textbox", { name: "Markdown" });
    expect(box).toHaveAttribute("readonly");
    expect(box).not.toHaveAttribute("placeholder");
    fireEvent.change(box, { target: { value: "# Mine" } });
    expect(within(dialog).getByRole("button", { name: "Save" })).toBeDisabled();
  });
});

describe("MarkdownRowsView — deleting a row", () => {
  it("a refused delete says why in its confirm; a reopened confirm starts clean", async () => {
    markdownApi.list.mockResolvedValue([doc("d-1", "Draft")]);
    markdownApi.remove.mockRejectedValueOnce(new Error("The document is locked."));
    show("content.markdown");
    fireEvent.click(await screen.findByRole("button", { name: "Delete Draft" }));
    const confirm = await screen.findByRole("dialog", { name: /Delete “Draft”\?/ });
    await act(async () => {
      fireEvent.click(within(confirm).getByRole("button", { name: "Delete" }));
    });
    expect(await within(confirm).findByRole("alert")).toHaveTextContent("The document is locked.");
    expect(markdownApi.remove).toHaveBeenCalledWith("d-1", SCOPE);

    fireEvent.click(within(confirm).getByRole("button", { name: "Cancel" }));
    await waitFor(() => expect(screen.queryByRole("dialog")).toBeNull());
    fireEvent.click(screen.getByRole("button", { name: "Delete Draft" }));
    const reopened = await screen.findByRole("dialog", { name: /Delete “Draft”\?/ });
    expect(within(reopened).queryByRole("alert")).toBeNull();
    expect(markdownApi.remove).toHaveBeenCalledTimes(1);
  });

  // Without a Cancel label the confirm was a one-button alert, whose ✕ ran the delete.
  it("closing the delete confirm with ✕ deletes nothing", async () => {
    markdownApi.list.mockResolvedValue([doc("d-1", "Draft")]);
    show("content.markdown");
    fireEvent.click(await screen.findByRole("button", { name: "Delete Draft" }));
    const confirm = await screen.findByRole("dialog", { name: /Delete “Draft”\?/ });
    fireEvent.click(within(confirm).getByRole("button", { name: "Close" }));
    await waitFor(() => expect(screen.queryByRole("dialog")).toBeNull());
    expect(markdownApi.remove).not.toHaveBeenCalled();
  });
});

// In a bucket of the hub a new document is put in the bucket, with what new items get there or with less.
describe("MarkdownRowsView — a document made in a shared bucket", () => {
  let bucket = 0;
  const said = { permission: "R,U", from: "bucket", own: null, yours: "C,R" };
  async function write() {
    bucket += 1;
    render(
      <MarkdownRowsView type="content.markdown" workspace="acme" ecosystemId="hub" bucketId={`m${bucket}`} typeId="t1" />,
    );
    await waitFor(() => expect(bucketItemsApi.list).toHaveBeenCalled());
    fireEvent.click(await screen.findByRole("button", { name: "New" }));
    const dialog = await screen.findByRole("dialog", { name: "New row" });
    fireEvent.change(within(dialog).getByRole("textbox", { name: "Markdown" }), { target: { value: "# Hello" } });
    return dialog;
  }
  const save = (dialog: HTMLElement) =>
    act(async () => {
      fireEvent.click(within(dialog).getByRole("button", { name: "Save" }));
    });
  beforeEach(() => {
    bucketItemsApi.newItems.mockResolvedValue(said);
    bucketItemsApi.list.mockResolvedValue([]);
    bucketItemsApi.place.mockResolvedValue({});
    markdownApi.create.mockResolvedValue({ id: "d-9" });
  });

  it("offers what new items get and no more, and takes it when nothing is chosen", async () => {
    const dialog = await write();
    const choice = within(dialog).getByRole("group", { name: "What this item allows" });
    expect(within(choice).getAllByRole("button").map((b) => b.textContent)).toEqual(["R", "U"]);
    await save(dialog);
    expect(bucketItemsApi.place).toHaveBeenCalledWith(`m${bucket}`, "t1", "d-9", undefined);
  });

  it("sends less when its owner chooses less", async () => {
    const dialog = await write();
    const choice = within(dialog).getByRole("group", { name: "What this item allows" });
    fireEvent.click(within(choice).getByRole("button", { name: "U" }));
    await save(dialog);
    expect(bucketItemsApi.place).toHaveBeenCalledWith(`m${bucket}`, "t1", "d-9", "R");
  });

  it("says when a made document was not shared", async () => {
    bucketItemsApi.place.mockRejectedValue(new Error("join it first"));
    await save(await write());
    expect(await screen.findByText("join it first")).toBeTruthy();
    expect(screen.queryByRole("dialog")).toBeNull();
  });

  const open = async () => {
    bucket += 1;
    render(<MarkdownRowsView type="content.markdown" ecosystemId="hub" bucketId={`m${bucket}`} typeId="t1" />);
    fireEvent.click(await screen.findByRole("button", { name: "New" }));
    const dialog = await screen.findByRole("dialog", { name: "New row" });
    fireEvent.change(within(dialog).getByRole("textbox", { name: "Markdown" }), { target: { value: "# Hello" } });
    return dialog;
  };
  const button = (dialog: HTMLElement) =>
    within(dialog).getByRole<HTMLButtonElement>("button", { name: "Save" });

  it("waits to be saved until it is known what new items get", async () => {
    let answer: (value: unknown) => void = () => {};
    bucketItemsApi.newItems.mockReturnValue(new Promise((resolve) => (answer = resolve)));
    const dialog = await open();
    expect(within(dialog).getByRole("status").textContent).toMatch(/Checking what this bucket gives/);
    expect(button(dialog).disabled).toBe(true);
    await act(async () => answer(said));
    await waitFor(() => expect(button(dialog).disabled).toBe(false));
    await save(dialog);
    expect(bucketItemsApi.place).toHaveBeenCalledTimes(1);
  });

  it("says when that could not be read, and waits until it was on a second try", async () => {
    bucketItemsApi.newItems.mockRejectedValueOnce(new Error("offline"));
    const dialog = await open();
    expect(await within(dialog).findByText(/Could not read what this bucket gives new items: offline/)).toBeTruthy();
    expect(button(dialog).disabled).toBe(true);
    fireEvent.click(within(dialog).getByRole("button", { name: "Try again" }));
    await waitFor(() => expect(button(dialog).disabled).toBe(false));
    await save(dialog);
    expect(bucketItemsApi.place).toHaveBeenCalledTimes(1);
  });

  it("says that somebody who may not add to the bucket shares nothing", async () => {
    bucketItemsApi.newItems.mockResolvedValue({ ...said, yours: "R" });
    const dialog = await open();
    expect(await within(dialog).findByText(/You can’t add to this bucket/)).toBeTruthy();
    await save(dialog);
    expect(markdownApi.create).toHaveBeenCalled();
    expect(bucketItemsApi.place).not.toHaveBeenCalled();
  });

  it("asks nothing in a bucket that holds no items, or without a bucket", async () => {
    bucketItemsApi.newItems.mockResolvedValue(null);
    bucket += 1;
    render(<MarkdownRowsView type="content.markdown" ecosystemId="eco-1" bucketId={`m${bucket}`} typeId="t1" />);
    await waitFor(() => expect(bucketItemsApi.newItems).toHaveBeenCalled());
    fireEvent.click(await screen.findByRole("button", { name: "New" }));
    const dialog = await screen.findByRole("dialog", { name: "New row" });
    expect(within(dialog).queryByRole("group", { name: "What this item allows" })).toBeNull();
    fireEvent.change(within(dialog).getByRole("textbox", { name: "Markdown" }), { target: { value: "# Hello" } });
    await save(dialog);
    expect(bucketItemsApi.place).not.toHaveBeenCalled();
  });
});
