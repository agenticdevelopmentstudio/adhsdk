// The site settings form as plain data: the form a site opens with, and the PATCH body a form
// sends, which carries only what changed. No React, so the rules are tested without a render.

import type {
  AdhManagedSite,
  AdhManagedSiteUpdate,
  AdhSiteColorMode,
  AdhSiteLifespan,
  AdhSiteVisibility,
} from '@adh-sdk/data/adh-sites';

/** The theme picker's three choices: FishLamp dark, FishLamp light, or follow the visitor. */
export type SiteThemeChoice = AdhSiteColorMode;

/** The one theme the picker offers, in each of its colour modes. */
export const SITE_THEME_KEY = 'fishlamp';

/** The timer spans the lifespan selects offer, in minutes: 1 hour, 6 hours, 24 hours, 3 days,
 *  7 days and 30 days. */
export const SPAN_OPTIONS: readonly number[] = [60, 360, 1440, 4320, 10080, 43200];

/** The span a timer starts at when it is turned on from off: 24 hours. */
export const SITE_DEFAULT_SPAN_MINUTES = 1440;

/** What the settings form holds. A timer that is off keeps its span, so turning it on again
 *  restores the span it had. */
export interface SiteSettingsForm {
  title: string;
  slug: string;
  description: string;
  theme: SiteThemeChoice;
  visibility: AdhSiteVisibility;
  inactiveOn: boolean;
  inactiveAfterMinutes: number;
  restartOnPush: boolean;
  archiveOn: boolean;
  archiveAfterMinutes: number;
}

/** The form a site opens with. */
export function formFromSite(site: AdhManagedSite): SiteSettingsForm {
  const { inactiveAfterMinutes, restartOnPush, archiveAfterMinutes } = site.lifespan;
  return {
    title: site.title,
    slug: site.slug,
    description: site.description,
    theme: site.colorMode,
    visibility: site.visibility,
    inactiveOn: inactiveAfterMinutes !== null,
    inactiveAfterMinutes: inactiveAfterMinutes ?? SITE_DEFAULT_SPAN_MINUTES,
    restartOnPush,
    archiveOn: archiveAfterMinutes !== null,
    archiveAfterMinutes: archiveAfterMinutes ?? SITE_DEFAULT_SPAN_MINUTES,
  };
}

/**
 * The PATCH body for a form: only the fields that differ from the site, or `undefined` when none
 * do (the backend refuses an empty body). Title and slug are trimmed. A theme change sends
 * `{ themeKey: 'fishlamp', colorMode }`; a timer turned off sends `null`; `lifespan` carries only
 * its changed fields.
 */
export function patchFromForm(
  site: AdhManagedSite,
  form: SiteSettingsForm,
): AdhManagedSiteUpdate | undefined {
  const patch: AdhManagedSiteUpdate = {};
  const title = form.title.trim();
  const slug = form.slug.trim();
  if (title !== site.title) patch.title = title;
  if (slug !== site.slug) patch.slug = slug;
  if (form.description !== site.description) patch.description = form.description;
  if (form.theme !== site.colorMode) {
    patch.themeKey = SITE_THEME_KEY;
    patch.colorMode = form.theme;
  }
  if (form.visibility !== site.visibility) patch.visibility = form.visibility;

  const lifespan: Partial<AdhSiteLifespan> = {};
  const inactiveAfterMinutes = form.inactiveOn ? form.inactiveAfterMinutes : null;
  const archiveAfterMinutes = form.archiveOn ? form.archiveAfterMinutes : null;
  if (inactiveAfterMinutes !== site.lifespan.inactiveAfterMinutes) {
    lifespan.inactiveAfterMinutes = inactiveAfterMinutes;
  }
  if (form.restartOnPush !== site.lifespan.restartOnPush) lifespan.restartOnPush = form.restartOnPush;
  if (archiveAfterMinutes !== site.lifespan.archiveAfterMinutes) {
    lifespan.archiveAfterMinutes = archiveAfterMinutes;
  }
  if (Object.keys(lifespan).length > 0) patch.lifespan = lifespan;

  return Object.keys(patch).length > 0 ? patch : undefined;
}

/** The spans a lifespan select offers: {@link SPAN_OPTIONS}, plus `current` in order when it is
 *  none of them (a span set from the command line or the API). */
export function spanOptionsFor(current: number | null): number[] {
  if (current === null || SPAN_OPTIONS.includes(current)) return [...SPAN_OPTIONS];
  return [...SPAN_OPTIONS, current].sort((a, b) => a - b);
}
