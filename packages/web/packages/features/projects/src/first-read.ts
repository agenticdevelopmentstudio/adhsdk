// The Projects feature's first reads — their cache keys and loaders — in one place, so the
// feature's panes and the idle warmer read the same definition and cannot drift apart. (dry)
//
// What the feature reads before any click is two lists: the workspace's projects (the rail) and
// the workspace's templates (the create dialog's picker, shared with the Templates pane and the
// work-item create dialog). `warmProjects` fetches both into the toolkit cache.

import { prefetchResourceList, workspaceFeaturePath, type WorkspaceWarmer } from "@adh-sdk/data";
import { projectTemplatesApi, projectsApi, type Project, type Template } from "@adh-sdk/data/projects";

/**
 * The projects list's cache key: the feature's URL base itself, WORKSPACE INCLUDED, so switching
 * workspace can never show the previous one's projects. Spelled as a function so every reader
 * names the same rule.
 */
export function projectsListKey(basePath: string): string {
  return basePath;
}

/** The workspace's projects (owned and participating when no workspace is named). */
export function loadProjects(workspaceSlug?: string): Promise<Project[]> {
  return projectsApi.list({ workspace: workspaceSlug });
}

/** The cache key of the workspace's templates — both kinds; one key means one list. */
export function workspaceTemplatesKey(workspaceSlug?: string): string {
  return `workspace:${workspaceSlug ?? ""}:templates`;
}

/** The workspace's templates, both kinds (callers select the kind they need out). */
export function loadWorkspaceTemplates(workspaceSlug?: string): Promise<Template[]> {
  return projectTemplatesApi.list({ workspace: workspaceSlug });
}

/**
 * Idle warmer for the projects rail item. The projects list is keyed by the base path the host
 * mounts the feature at: the context's route root (the hub's `/<slug>` by default, so
 * `FleetSiteRoute`'s `scopedBase`) plus `/projects`. Never throws.
 */
export const warmProjects: WorkspaceWarmer = async (ctx) => {
  const { client, tenantId, slug } = ctx;
  await Promise.all([
    prefetchResourceList(client, tenantId, projectsListKey(workspaceFeaturePath(ctx, "projects")), () =>
      loadProjects(slug),
    ),
    prefetchResourceList(client, tenantId, workspaceTemplatesKey(slug), () =>
      loadWorkspaceTemplates(slug),
    ),
  ]);
};
