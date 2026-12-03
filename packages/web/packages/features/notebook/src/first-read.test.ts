// @vitest-environment jsdom
//
// The idle warmers write the exact keys the notebook pane reads — the keys come from the same
// builders the pane uses (first-read.ts) and the data package's own `resourceListQueryKey` — and
// never throw on a failing loader.
import { afterEach, describe, expect, it, vi } from "vitest";

vi.mock("@adh-sdk/auth", () => ({ reportUnexpectedAuthError: vi.fn() }));
vi.mock("@adh-sdk/data/notes", () => ({
  notesApi: { list: vi.fn(), categories: vi.fn(), tagSet: vi.fn() },
}));
vi.mock("@adh-sdk/data/docs", () => ({
  docsApi: { list: vi.fn(), categories: vi.fn(), tagSet: vi.fn() },
}));

import { resourceListQueryKey, type WorkspaceWarmContext } from "@adh-sdk/data";
import { reportUnexpectedAuthError } from "@adh-sdk/auth";
import { getToolkitQueryClient } from "@adh-sdk/data/query";
import { notesApi } from "@adh-sdk/data/notes";
import { docsApi } from "@adh-sdk/data/docs";
import { DOCS_CORPUS, NOTES_CORPUS } from "./corpus";
import {
  loadNotebookTags,
  notebookCategoriesKey,
  notebookListKey,
  notebookTagsKey,
  warmDocs,
  warmNotebook,
} from "./first-read";

const client = getToolkitQueryClient();
const ctx: WorkspaceWarmContext = {
  client,
  tenantId: "t1",
  slug: "acme",
  defaultEcosystemId: null,
  hubEcosystemId: null,
};
const NO_FILTERS = { q: "", category: "", tag: "" };

afterEach(() => {
  client.clear();
  vi.clearAllMocks();
});

describe.each([
  ["warmNotebook", warmNotebook, NOTES_CORPUS, notesApi],
  ["warmDocs", warmDocs, DOCS_CORPUS, docsApi],
] as const)("%s", (_name, warm, corpus, api) => {
  it("writes the categories, tags and whole-shelf list keys the pane reads", async () => {
    vi.mocked(api.categories).mockResolvedValue([{ id: "c1" }] as never);
    vi.mocked(api.tagSet).mockResolvedValue([{ id: "g1", label: "x" }] as never);
    vi.mocked(api.list).mockResolvedValue([{ id: "n1" }] as never);

    await warm(ctx);

    expect(client.getQueryData(resourceListQueryKey("t1", notebookCategoriesKey(corpus, "acme"))))
      .toEqual([{ id: "c1" }]);
    expect(client.getQueryData(resourceListQueryKey("t1", notebookTagsKey(corpus, "acme"))))
      .toEqual([{ id: "g1", label: "x" }]);
    expect(
      client.getQueryData(
        resourceListQueryKey("t1", notebookListKey(corpus, "acme", "", NO_FILTERS)),
      ),
    ).toEqual([{ id: "n1" }]);
    // The whole-shelf read: no category, no filters, scoped to the workspace.
    expect(api.list).toHaveBeenCalledWith(
      { q: "", tag: "", category: "" },
      { workspace: "acme" },
    );
  });

  it("never throws when a loader fails, and leaves no failed entry behind", async () => {
    vi.mocked(api.categories).mockRejectedValue(new Error("boom"));
    vi.mocked(api.tagSet).mockRejectedValue(new Error("boom"));
    vi.mocked(api.list).mockRejectedValue(new Error("boom"));

    await expect(warm(ctx)).resolves.toBeUndefined();
    expect(
      client.getQueryState(
        resourceListQueryKey("t1", notebookListKey(corpus, "acme", "", NO_FILTERS)),
      ),
    ).toBeUndefined();
    // A failed guess no user saw is not an incident.
    expect(reportUnexpectedAuthError).not.toHaveBeenCalled();
  });

  it("leaves reporting on for the pane's path: the loaders report by default", async () => {
    vi.mocked(api.tagSet).mockRejectedValue(new Error("boom"));

    await expect(loadNotebookTags(corpus, "acme")).rejects.toThrow("boom");
    expect(reportUnexpectedAuthError).toHaveBeenCalledTimes(1);
  });
});
