// @vitest-environment jsdom
//
// The idle warmer writes the exact keys the research pane reads — built from the same
// `researchKeys` the pane uses and the data package's own `resourceListQueryKey` — and never
// throws on a failing loader.
import { afterEach, describe, expect, it, vi } from "vitest";

vi.mock("@adh-sdk/auth", () => ({ reportUnexpectedAuthError: vi.fn() }));
vi.mock("@adh-sdk/data/markdown", () => ({
  markdownApi: { list: vi.fn(), categoryTree: vi.fn(), categories: vi.fn(), tags: vi.fn() },
}));

import { resourceListQueryKey, type WorkspaceWarmContext } from "@adh-sdk/data";
import { reportUnexpectedAuthError } from "@adh-sdk/auth";
import { getToolkitQueryClient } from "@adh-sdk/data/query";
import { markdownApi } from "@adh-sdk/data/markdown";
import { loadResearchTags, researchKeys, warmResearch } from "./first-read";

const client = getToolkitQueryClient();
const ctx: WorkspaceWarmContext = {
  client,
  tenantId: "t1",
  slug: "acme",
  defaultEcosystemId: null,
  hubEcosystemId: null,
};
const read = (cacheKey: string) => client.getQueryData(resourceListQueryKey("t1", cacheKey));
const ROOT_LIST = researchKeys.list("acme", "", { q: "", category: "", tag: "" });

afterEach(() => {
  client.clear();
  vi.clearAllMocks();
});

describe("warmResearch", () => {
  it("writes the five keys the pane reads before any click", async () => {
    vi.mocked(markdownApi.categoryTree).mockResolvedValue([{ id: "c" }] as never);
    vi.mocked(markdownApi.list).mockResolvedValue([{ id: "d" }] as never);
    vi.mocked(markdownApi.categories).mockResolvedValue(["Cat"]);
    vi.mocked(markdownApi.tags).mockResolvedValue(["tag"]);

    await warmResearch(ctx);

    expect(read(researchKeys.categoryTree("acme"))).toEqual([{ id: "c" }]);
    expect(read(ROOT_LIST)).toEqual([{ id: "d" }]);
    expect(read(researchKeys.universe("acme"))).toEqual([{ id: "d" }]);
    expect(read(researchKeys.categories("acme"))).toEqual(["Cat"]);
    expect(read(researchKeys.tags("acme"))).toEqual(["tag"]);
    // The whole-list read (no category, no filters) and the universe read, both workspace-scoped.
    expect(markdownApi.list).toHaveBeenCalledWith(
      { q: "", tag: "", category: "" },
      { workspace: "acme" },
    );
    expect(markdownApi.list).toHaveBeenCalledWith({}, { workspace: "acme" });
  });

  it("never throws when the loaders fail, and leaves no failed entry behind", async () => {
    vi.mocked(markdownApi.categoryTree).mockRejectedValue(new Error("boom"));
    vi.mocked(markdownApi.list).mockRejectedValue(new Error("boom"));
    vi.mocked(markdownApi.categories).mockRejectedValue(new Error("boom"));
    vi.mocked(markdownApi.tags).mockRejectedValue(new Error("boom"));

    await expect(warmResearch(ctx)).resolves.toBeUndefined();
    expect(client.getQueryState(resourceListQueryKey("t1", ROOT_LIST))).toBeUndefined();
    // A failed guess no user saw is not an incident.
    expect(reportUnexpectedAuthError).not.toHaveBeenCalled();
  });

  it("leaves reporting on for the pane's path: the loaders report by default", async () => {
    vi.mocked(markdownApi.tags).mockRejectedValue(new Error("boom"));

    await expect(loadResearchTags("acme")).rejects.toThrow("boom");
    expect(reportUnexpectedAuthError).toHaveBeenCalledTimes(1);
  });
});
