// The notebook pane's reads — their cache keys and loaders — in one place, so the pane and the
// idle warmer read the same definition and cannot drift apart. (dry)
//
// The pane's FIRST read, before any click, is three lists: the corpus's categories, its tags,
// and the whole-shelf notes list (no category chain, no filters). `warmNotebook` / `warmDocs`
// fetch exactly those three into the toolkit cache, so the first click on the rail item paints
// from cache.
//
// Each loader reports its unexpected failures through its `report` parameter, the auth reporter by
// default — the pane's path. The warmer passes `null`: a failed speculative read is not an incident.

import { reportUnexpectedAuthError } from "@adh-sdk/auth";
import { prefetchResourceList, type WorkspaceWarmer } from "@adh-sdk/data";
import type { NoteCategory, NoteSummary, NoteTag } from "@adh-sdk/data/notes";
import type { ListCategoryQuery } from "@adh-sdk/categories";
import { DOCS_CORPUS, NOTES_CORPUS, type NotebookCorpus } from "./corpus";

/** The filter triple a notes list is read under (the gear and the pop-over search). */
export interface NotebookListFilters {
  q: string;
  category: string;
  tag: string;
}

const NO_FILTERS: NotebookListFilters = { q: "", category: "", tag: "" };
const WHOLE_SHELF: ListCategoryQuery = { query: "", uncategorizedOnly: false, empty: false };

/** The cache key of the corpus's category vocabulary in a workspace. */
export function notebookCategoriesKey(corpus: NotebookCorpus, workspaceSlug?: string): string {
  return `${corpus.cacheKey}:${workspaceSlug ?? ""}:categories`;
}

/** The cache key of the corpus's tag vocabulary in a workspace. */
export function notebookTagsKey(corpus: NotebookCorpus, workspaceSlug?: string): string {
  return `${corpus.cacheKey}:${workspaceSlug ?? ""}:tags`;
}

/** The prefix every notes-list key in a workspace shares (the pane revalidates siblings by it). */
export function notebookListPrefix(corpus: NotebookCorpus, workspaceSlug?: string): string {
  return `${corpus.cacheKey}:${workspaceSlug ?? ""}:list:`;
}

/**
 * The cache key of one notes list: keyed by the rail's SCOPE (`""` for the whole shelf, a
 * category name, or the uncategorized slug) as well as the applied filters, so two scopes never
 * share a key.
 */
export function notebookListKey(
  corpus: NotebookCorpus,
  workspaceSlug: string | undefined,
  scopeKey: string,
  filters: NotebookListFilters,
): string {
  return `${notebookListPrefix(corpus, workspaceSlug)}${scopeKey}|${filters.q}|${filters.category}|${filters.tag}`;
}

/** Read the corpus's categories; reports under the pane's own step and rethrows. */
export async function loadNotebookCategories(
  corpus: NotebookCorpus,
  workspaceSlug?: string,
  report: typeof reportUnexpectedAuthError | null = reportUnexpectedAuthError,
): Promise<NoteCategory[]> {
  try {
    return await corpus.api.categories({ workspace: workspaceSlug });
  } catch (err) {
    report?.(err, { feature: corpus.feature, step: "taxonomy" });
    throw err instanceof Error ? err : new Error("Failed to load categories.");
  }
}

/** Read the corpus's tags; reports under the pane's own step and rethrows. */
export async function loadNotebookTags(
  corpus: NotebookCorpus,
  workspaceSlug?: string,
  report: typeof reportUnexpectedAuthError | null = reportUnexpectedAuthError,
): Promise<NoteTag[]> {
  try {
    return await corpus.api.tagSet({ workspace: workspaceSlug });
  } catch (err) {
    report?.(err, { feature: corpus.feature, step: "taxonomy" });
    throw err;
  }
}

/**
 * Read one notes list. `plan` is `resolveListCategory`'s answer for the rail scope and the
 * gear's category filter; a contradictory plan reads nothing and answers an empty list (under a
 * cache the rows ARE the answer, so "no request" still has to produce one).
 */
export async function loadNotebookNotes(
  corpus: NotebookCorpus,
  workspaceSlug: string | undefined,
  plan: ListCategoryQuery,
  filters: NotebookListFilters,
  report: typeof reportUnexpectedAuthError | null = reportUnexpectedAuthError,
): Promise<NoteSummary[]> {
  if (plan.empty) return [];
  try {
    // `category` is an EXACT name match on the backend, which is what makes a category hold
    // only its own notes; the subcategories are their own levels.
    const rows = await corpus.api.list(
      { q: filters.q, tag: filters.tag, category: plan.query },
      { workspace: workspaceSlug },
    );
    return plan.uncategorizedOnly ? rows.filter((row) => !row.category) : rows;
  } catch (err) {
    report?.(err, { feature: corpus.feature, step: "list" });
    // `errorText`'s wording, raised here so it survives the hook's own generic fallback.
    throw err instanceof Error ? err : new Error(`Failed to load ${corpus.noun.many}.`);
  }
}

/** The warmer for one corpus: its categories, its tags and the whole-shelf list, through the
 *  pane's loaders with reporting off. Never throws. */
export function notebookCorpusWarmer(corpus: NotebookCorpus): WorkspaceWarmer {
  return async ({ client, tenantId, slug }) => {
    await Promise.all([
      prefetchResourceList(client, tenantId, notebookCategoriesKey(corpus, slug), () =>
        loadNotebookCategories(corpus, slug, null),
      ),
      prefetchResourceList(client, tenantId, notebookTagsKey(corpus, slug), () =>
        loadNotebookTags(corpus, slug, null),
      ),
      prefetchResourceList(client, tenantId, notebookListKey(corpus, slug, "", NO_FILTERS), () =>
        loadNotebookNotes(corpus, slug, WHOLE_SHELF, NO_FILTERS, null),
      ),
    ]);
  };
}

/** Idle warmer for the notebook rail item (the NOTES corpus). */
export const warmNotebook: WorkspaceWarmer = notebookCorpusWarmer(NOTES_CORPUS);

/** Idle warmer for the docs rail item (the DOCS corpus). */
export const warmDocs: WorkspaceWarmer = notebookCorpusWarmer(DOCS_CORPUS);
