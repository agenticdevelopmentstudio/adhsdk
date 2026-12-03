// The research pane's list reads — their cache keys and loaders — in one place, so the pane and
// the idle warmer read the same definition and cannot drift apart. (dry)
//
// The pane's FIRST read, before any click, is five lists: the category tree (the rail's rows),
// the whole-list documents (no category chain, no filters), the unfiltered universe (the gear's
// option source), and the flat category and tag vocabularies (the editor's autocomplete).
// `warmResearch` fetches all five into the toolkit cache, so the first click paints from cache.
//
// Each loader reports its unexpected failures through its `report` parameter, the auth reporter by
// default — the pane's path. The warmer passes `null`: a failed speculative read is not an incident.

import { reportUnexpectedAuthError } from "@adh-sdk/auth";
import { prefetchResourceList, type WorkspaceWarmer } from "@adh-sdk/data";
import {
  markdownApi,
  type MarkdownCategoryNode,
  type ResearchSummary,
} from "@adh-sdk/data/markdown";
import type { ListCategoryQuery } from "@adh-sdk/categories";

const FEATURE = "research-pane";

/** The filter triple a documents list is read under (the gear and the pop-over search). */
export interface ResearchListFilters {
  q: string;
  category: string;
  tag: string;
}

const NO_FILTERS: ResearchListFilters = { q: "", category: "", tag: "" };
const WHOLE_LIST: ListCategoryQuery = { query: "", uncategorizedOnly: false, empty: false };

const base = (workspaceSlug?: string) => `research:${workspaceSlug ?? ""}`;

/** The cache keys of the pane's workspace-wide lists. */
export const researchKeys = {
  categoryTree: (workspaceSlug?: string) => `${base(workspaceSlug)}:category-tree`,
  universe: (workspaceSlug?: string) => `${base(workspaceSlug)}:universe`,
  categories: (workspaceSlug?: string) => `${base(workspaceSlug)}:categories`,
  tags: (workspaceSlug?: string) => `${base(workspaceSlug)}:tags`,
  /** The prefix every documents-list key shares (the pane revalidates siblings by it). */
  listPrefix: (workspaceSlug?: string) => `${base(workspaceSlug)}:list:`,
  /** One documents list, keyed by the rail's SCOPE (`""` for the whole list, a category name, or
   *  the uncategorized slug) as well as the applied filters. */
  list: (workspaceSlug: string | undefined, scopeKey: string, filters: ResearchListFilters) =>
    `${base(workspaceSlug)}:list:${scopeKey}|${filters.q}|${filters.category}|${filters.tag}`,
};

/** The account's category TREE — the rail's rows. Reports under the pane's step and rethrows. */
export async function loadResearchCategoryTree(
  workspaceSlug?: string,
  report: typeof reportUnexpectedAuthError | null = reportUnexpectedAuthError,
): Promise<MarkdownCategoryNode[]> {
  try {
    return await markdownApi.categoryTree({ workspace: workspaceSlug });
  } catch (err) {
    report?.(err, { feature: FEATURE, step: "taxonomy" });
    throw err instanceof Error ? err : new Error("Failed to load categories.");
  }
}

/**
 * One documents list. `plan` is `resolveListCategory`'s answer for the rail scope and the gear's
 * category filter; a contradictory plan reads nothing and answers an empty list (under a cache
 * the rows ARE the answer, so "no request" still has to produce one).
 */
export async function loadResearchDocs(
  workspaceSlug: string | undefined,
  plan: ListCategoryQuery,
  filters: ResearchListFilters,
  report: typeof reportUnexpectedAuthError | null = reportUnexpectedAuthError,
): Promise<ResearchSummary[]> {
  if (plan.empty) return [];
  try {
    // `category` is an EXACT name match on the backend, which is what makes a category hold
    // only its own documents; the subcategories are their own levels.
    const rows = await markdownApi.list(
      { q: filters.q, tag: filters.tag, category: plan.query },
      { workspace: workspaceSlug },
    );
    return plan.uncategorizedOnly ? rows.filter((row) => !row.category) : rows;
  } catch (err) {
    report?.(err, { feature: FEATURE, step: "list" });
    throw err instanceof Error ? err : new Error("Failed to load documents.");
  }
}

/** The unfiltered universe — the gear's category/tag option source. */
export async function loadResearchUniverse(
  workspaceSlug?: string,
  report: typeof reportUnexpectedAuthError | null = reportUnexpectedAuthError,
): Promise<ResearchSummary[]> {
  try {
    return await markdownApi.list({}, { workspace: workspaceSlug });
  } catch (err) {
    report?.(err, { feature: FEATURE, step: "universe" });
    throw err;
  }
}

/** The account's flat category names — the editor's autocomplete source. */
export async function loadResearchCategories(
  workspaceSlug?: string,
  report: typeof reportUnexpectedAuthError | null = reportUnexpectedAuthError,
): Promise<string[]> {
  try {
    return await markdownApi.categories({ workspace: workspaceSlug });
  } catch (err) {
    report?.(err, { feature: FEATURE, step: "taxonomy" });
    throw err;
  }
}

/** The account's tags — the editor's autocomplete source. */
export async function loadResearchTags(
  workspaceSlug?: string,
  report: typeof reportUnexpectedAuthError | null = reportUnexpectedAuthError,
): Promise<string[]> {
  try {
    return await markdownApi.tags({ workspace: workspaceSlug });
  } catch (err) {
    report?.(err, { feature: FEATURE, step: "taxonomy" });
    throw err;
  }
}

/** Idle warmer for the research rail item: the pane's five first reads, through the pane's loaders
 *  with reporting off. Never throws. */
export const warmResearch: WorkspaceWarmer = async ({ client, tenantId, slug }) => {
  await Promise.all([
    prefetchResourceList(client, tenantId, researchKeys.categoryTree(slug), () =>
      loadResearchCategoryTree(slug, null),
    ),
    prefetchResourceList(client, tenantId, researchKeys.list(slug, "", NO_FILTERS), () =>
      loadResearchDocs(slug, WHOLE_LIST, NO_FILTERS, null),
    ),
    prefetchResourceList(client, tenantId, researchKeys.universe(slug), () =>
      loadResearchUniverse(slug, null),
    ),
    prefetchResourceList(client, tenantId, researchKeys.categories(slug), () =>
      loadResearchCategories(slug, null),
    ),
    prefetchResourceList(client, tenantId, researchKeys.tags(slug), () =>
      loadResearchTags(slug, null),
    ),
  ]);
};
