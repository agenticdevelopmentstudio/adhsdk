// The Sites feature's URL grammar: the segments below `/<workspace>/sites`, and the view they name.
// Plain functions, no React, so a host's server page can read the same grammar.

/** What the Sites feature is showing. */
export type SitesView =
  | { kind: 'list'; archived?: boolean }
  | { kind: 'new'; templateKey?: string }
  | { kind: 'site'; slug: string }
  | { kind: 'settings'; slug: string }
  | { kind: 'design'; slug: string }
  | { kind: 'data'; slug: string }
  | { kind: 'files'; slug: string }
  | { kind: 'cli'; slug: string };

/** The segment that opens the list with its Archived section unfolded. */
const ARCHIVED_SEGMENT = 'archived';
/** The segment that opens the new site wizard. */
const NEW_SEGMENT = 'new';
/** The segment under a site that opens its Settings topic. */
const SETTINGS_SEGMENT = 'settings';
/** The segment under a site that opens its Design topic. */
const DESIGN_SEGMENT = 'design';
/** The old segment for a site's layout, from when the layout was a section of the settings
 *  dialog: it still opens the Design topic, so an old hub URL keeps working. */
const LAYOUT_SEGMENT = 'layout';
/** The segment under a site that opens its CLI topic. */
const CLI_SEGMENT = 'cli';
/** The segment under a site that opens its Data topic. */
const DATA_SEGMENT = 'data';
/** The segment under a site that opens its Files topic. */
const FILES_SEGMENT = 'files';

/**
 * The first segments this grammar keeps for itself, so no site may take one as its slug: a site
 * slugged `archived` would open the list instead. This is only the path grammar's own list, not
 * every slug the backend refuses: adhbackend `RESERVED_SITE_SLUGS` also reserves `settings`,
 * `catalog`, `validate` and `address` for its routes (`422 slug_reserved`), and the full list a slug is
 * checked against is `RESERVED_SITE_SLUG_SET` in ./site-slug.ts. `design`, `layout`, `data`, `files`
 * and `cli` are only ever second segments here and the backend does not reserve them, so a site may
 * be called any of them.
 */
export const RESERVED_SITE_SLUGS: readonly string[] = [ARCHIVED_SEGMENT, NEW_SEGMENT];

/** True for a slug {@link RESERVED_SITE_SLUGS} keeps for the Sites paths. */
export function isReservedSiteSlug(slug: string): boolean {
  return RESERVED_SITE_SLUGS.includes(slug);
}

/**
 * The view a path names: `[]` the list, `["archived"]` the list with Archived open, `["new"]` the
 * new site wizard, `["new", key]` the wizard with template `key` chosen, `[slug]` the site,
 * `[slug, "settings"]` its Settings topic, `[slug, "design"]` its Design topic (and the old
 * `[slug, "layout"]` too), `[slug, "data"]` its Data topic, `[slug, "files"]` its Files topic and
 * `[slug, "cli"]` its CLI topic. Empty segments are dropped, and anything past the second
 * segment is ignored, as is any other second segment under a site (and anything after `archived`). `archived` and `new` are reserved by the
 * backend, so no site is addressed by either.
 */
export function parseSitesPath(path: readonly string[]): SitesView {
  const segments = path.filter((segment) => segment.length > 0);
  const [first, second] = segments;
  if (first === undefined) return { kind: 'list' };
  if (first === ARCHIVED_SEGMENT) return { kind: 'list', archived: true };
  if (first === NEW_SEGMENT) return second === undefined ? { kind: 'new' } : { kind: 'new', templateKey: second };
  if (second === SETTINGS_SEGMENT) return { kind: 'settings', slug: first };
  if (second === DESIGN_SEGMENT || second === LAYOUT_SEGMENT) return { kind: 'design', slug: first };
  if (second === DATA_SEGMENT) return { kind: 'data', slug: first };
  if (second === FILES_SEGMENT) return { kind: 'files', slug: first };
  if (second === CLI_SEGMENT) return { kind: 'cli', slug: first };
  return { kind: 'site', slug: first };
}

/** The path that names a view: the inverse of {@link parseSitesPath}. */
export function sitesPathOf(view: SitesView): string[] {
  switch (view.kind) {
    case 'list':
      return view.archived ? [ARCHIVED_SEGMENT] : [];
    case 'new':
      return view.templateKey ? [NEW_SEGMENT, view.templateKey] : [NEW_SEGMENT];
    case 'site':
      return [view.slug];
    case 'settings':
      return [view.slug, SETTINGS_SEGMENT];
    case 'design':
      return [view.slug, DESIGN_SEGMENT];
    case 'data':
      return [view.slug, DATA_SEGMENT];
    case 'files':
      return [view.slug, FILES_SEGMENT];
    case 'cli':
      return [view.slug, CLI_SEGMENT];
  }
}
