// @vitest-environment jsdom
//
// The idle warmer writes the exact keys the Projects feature reads — built from the same
// definitions the feature uses (first-read.ts) and the data package's `resourceListQueryKey` —
// and never throws on a failing loader.
import { afterEach, describe, expect, it, vi } from "vitest";

vi.mock("@adh-sdk/data/projects", () => ({
  projectsApi: { list: vi.fn() },
  projectTemplatesApi: { list: vi.fn() },
}));

import { resourceListQueryKey, type WorkspaceWarmContext } from "@adh-sdk/data";
import { getToolkitQueryClient } from "@adh-sdk/data/query";
import { projectTemplatesApi, projectsApi } from "@adh-sdk/data/projects";
import { projectsListKey, warmProjects, workspaceTemplatesKey } from "./first-read";

const client = getToolkitQueryClient();
const ctx: WorkspaceWarmContext = {
  client,
  tenantId: "t1",
  slug: "acme",
  defaultEcosystemId: null,
  hubEcosystemId: null,
};
const read = (cacheKey: string) => client.getQueryData(resourceListQueryKey("t1", cacheKey));

afterEach(() => {
  client.clear();
  vi.clearAllMocks();
});

describe("warmProjects", () => {
  it("writes the projects list under the hub's base path and the workspace templates", async () => {
    vi.mocked(projectsApi.list).mockResolvedValue([{ id: "p1" }] as never);
    vi.mocked(projectTemplatesApi.list).mockResolvedValue([{ id: "t1" }] as never);

    await warmProjects(ctx);

    expect(read(projectsListKey("/acme/projects"))).toEqual([{ id: "p1" }]);
    expect(read(workspaceTemplatesKey("acme"))).toEqual([{ id: "t1" }]);
    expect(projectsApi.list).toHaveBeenCalledWith({ workspace: "acme" });
    expect(projectTemplatesApi.list).toHaveBeenCalledWith({ workspace: "acme" });
  });

  it("keys the projects list by the host's route root when the context names one", async () => {
    vi.mocked(projectsApi.list).mockResolvedValue([{ id: "p1" }] as never);
    vi.mocked(projectTemplatesApi.list).mockResolvedValue([] as never);

    await warmProjects({ ...ctx, basePath: "/admin/acme" });

    expect(read(projectsListKey("/admin/acme/projects"))).toEqual([{ id: "p1" }]);
    expect(read(projectsListKey("/acme/projects"))).toBeUndefined();
  });

  it("never throws when the loaders fail, and leaves no failed entry behind", async () => {
    vi.mocked(projectsApi.list).mockRejectedValue(new Error("boom"));
    vi.mocked(projectTemplatesApi.list).mockRejectedValue(new Error("boom"));

    await expect(warmProjects(ctx)).resolves.toBeUndefined();
    expect(
      client.getQueryState(resourceListQueryKey("t1", projectsListKey("/acme/projects"))),
    ).toBeUndefined();
  });
});
