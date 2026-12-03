// A site's slug, checked in the browser before Create sends it: the backend's own rules
// (adhbackend `lib/sites/model.ts`: `SITE_SLUG_RE`, `RESERVED_SITE_SLUGS`, `deriveSlug`), so the
// wizard refuses what the server would. The server still checks. A slug is unique within its
// ecosystem (the address names the ecosystem), so another ecosystem's site never takes one.

import { RESERVED_SITE_SLUGS } from './sites-path';

/** The slug grammar: lower case, digits and interior hyphens, 1 to 64 (the backend's `SITE_SLUG_RE`). */
export const SITE_SLUG_PATTERN = /^[a-z0-9](?:[a-z0-9-]{0,62}[a-z0-9])?$/;

/** The longest slug the backend takes. */
export const SITE_SLUG_MAX = 64;

/**
 * The slugs the backend refuses because the Sites routes and paths use them: the path grammar's own
 * first segments (`RESERVED_SITE_SLUGS` in ./sites-path.ts, `archived` and `new`) plus the routes'
 * `settings`, `catalog`, `validate` and `address` (the ecosystem's address handle, migration 0341).
 */
export const RESERVED_SITE_SLUG_SET: ReadonlySet<string> = new Set([
  ...RESERVED_SITE_SLUGS,
  'settings',
  'catalog',
  'validate',
  'address',
]);

/** What a title of only symbols slugifies to. */
const SITE_SLUG_FALLBACK = 'site';

/**
 * The slug a title gives, as the backend's `deriveSlug` makes it: lower-cased, every run of
 * characters other than `a-z` and `0-9` turned into one hyphen, hyphens trimmed from both ends,
 * cut to 64 with no hyphen left at the cut, and `site` when nothing is left. Accented letters are
 * not folded, the same as the backend: `Café` gives `caf`.
 */
export function siteSlugFromTitle(title: string): string {
  const segment = title
    .toLowerCase()
    .replace(/[^a-z0-9]+/g, '-')
    .replace(/^-+|-+$/g, '');
  return segment.slice(0, SITE_SLUG_MAX).replace(/-+$/, '') || SITE_SLUG_FALLBACK;
}

/**
 * Why a slug cannot be used, as a sentence for the field, or null when it can. `taken` is the
 * slugs of the ecosystem's sites, active, inactive and archived.
 */
export function siteSlugProblem(slug: string, taken: ReadonlySet<string>): string | null {
  if (!SITE_SLUG_PATTERN.test(slug)) return 'Use lower-case letters, digits and hyphens.';
  if (RESERVED_SITE_SLUG_SET.has(slug)) return 'That address is reserved.';
  if (taken.has(slug)) return 'A site already uses that address.';
  return null;
}
