// The Sites feature's URL grammar: the segments below `/<workspace>/sites`, and the view they name.
// Plain functions, no React, so a host's server page can read the same grammar.

/** What the Sites feature is showing. */
export type SitesView =
  | { kind: 'list'; archived?: boolean }
  | { kind: 'site'; slug: string }
  | { kind: 'settings'; slug: string };

/** The segment that opens the list with its Archived section unfolded. */
const ARCHIVED_SEGMENT = 'archived';
/** The segment under a site that opens its settings. */
const SETTINGS_SEGMENT = 'settings';
/** The first segment the New-site wizard will take (the backend already reserves it). */
const NEW_SEGMENT = 'new';

/**
 * The first segments this grammar keeps for itself, so no site may take one as its slug: a site
 * slugged `archived` would open the list instead. `settings` is only ever a second segment, so a
 * site may be called that. The backend refuses these too (`422 slug_reserved`, adhbackend
 * `RESERVED_SITE_SLUGS`); checking here only fails faster.
 */
export const RESERVED_SITE_SLUGS: readonly string[] = [ARCHIVED_SEGMENT, NEW_SEGMENT];

/** True for a slug {@link RESERVED_SITE_SLUGS} keeps for the Sites paths. */
export function isReservedSiteSlug(slug: string): boolean {
  return RESERVED_SITE_SLUGS.includes(slug);
}

/**
 * The view a path names: `[]` the list, `["archived"]` the list with Archived open, `[slug]` the
 * site, `[slug, "settings"]` its settings. Empty segments are dropped, and anything past the second
 * segment is ignored, as is a second segment other than `settings` (and anything after `archived`).
 */
export function parseSitesPath(path: readonly string[]): SitesView {
  const segments = path.filter((segment) => segment.length > 0);
  const [first, second] = segments;
  if (first === undefined) return { kind: 'list' };
  // `archived` is the list's own segment, so no site is addressed by it.
  if (first === ARCHIVED_SEGMENT) return { kind: 'list', archived: true };
  if (second === SETTINGS_SEGMENT) return { kind: 'settings', slug: first };
  return { kind: 'site', slug: first };
}

/** The path that names a view: the inverse of {@link parseSitesPath}. */
export function sitesPathOf(view: SitesView): string[] {
  switch (view.kind) {
    case 'list':
      return view.archived ? [ARCHIVED_SEGMENT] : [];
    case 'site':
      return [view.slug];
    case 'settings':
      return [view.slug, SETTINGS_SEGMENT];
  }
}
