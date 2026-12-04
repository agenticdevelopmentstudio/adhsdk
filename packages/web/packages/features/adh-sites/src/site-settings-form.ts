// The site settings form as plain data: the form a site opens with, the PATCH body a form sends,
// which carries only what changed, and which of the settings dialog's sections those changes sit
// in. No React, so the rules are tested without a render.

import type {
  AdhManagedSite,
  AdhManagedSiteUpdate,
  AdhSiteColorMode,
  AdhSiteLifespan,
  AdhSiteVisibility,
} from '@adh-sdk/data/adh-sites';
import type { SiteDocument } from '@adh-sdk/site-renderer';
import { cloneSiteDocument, emptySiteDocument } from './site-document-edit';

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
  /**
   * The layout's draft: a copy of the site's document. `null` while the site is known only from
   * its list row, which carries no document; the Layout section waits for the site's own read.
   */
  document: SiteDocument | null;
}

/**
 * The stored document as a starting draft: a copy, so editing never touches the cached site. A
 * site without a readable document starts empty.
 */
export function draftFromSite(site: Pick<AdhManagedSite, 'document'>): SiteDocument {
  const doc = site.document as Partial<SiteDocument> | null | undefined;
  const readable =
    typeof doc === 'object' &&
    doc !== null &&
    Array.isArray(doc.root) &&
    typeof doc.elements === 'object' &&
    doc.elements !== null;
  return readable ? cloneSiteDocument(doc as SiteDocument) : emptySiteDocument();
}

/** The form a site opens with. A list row (no `document` at all) opens with no layout draft. */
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
    document: site.document === undefined ? null : draftFromSite(site),
  };
}

/** The form's timers as the wire speaks them: a timer that is off is `null`. */
export function lifespanFromForm(form: SiteSettingsForm): AdhSiteLifespan {
  return {
    inactiveAfterMinutes: form.inactiveOn ? form.inactiveAfterMinutes : null,
    restartOnPush: form.restartOnPush,
    archiveAfterMinutes: form.archiveOn ? form.archiveAfterMinutes : null,
  };
}

/** The form with a wire lifespan written back. A timer turned off keeps its span in the form. */
export function formWithLifespan(form: SiteSettingsForm, next: AdhSiteLifespan): SiteSettingsForm {
  return {
    ...form,
    inactiveOn: next.inactiveAfterMinutes !== null,
    inactiveAfterMinutes: next.inactiveAfterMinutes ?? form.inactiveAfterMinutes,
    restartOnPush: next.restartOnPush,
    archiveOn: next.archiveAfterMinutes !== null,
    archiveAfterMinutes: next.archiveAfterMinutes ?? form.archiveAfterMinutes,
  };
}

/**
 * The PATCH body for a form: only the fields that differ from the site, or `undefined` when none
 * do (the backend refuses an empty body). Title and slug are trimmed. A theme change sends
 * `{ themeKey: 'fishlamp', colorMode }`; a timer turned off sends `null`; `lifespan` carries only
 * its changed fields; a changed layout sends `document`, leaving the template key alone.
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

  if (form.document !== null && JSON.stringify(form.document) !== JSON.stringify(draftFromSite(site))) {
    patch.document = form.document;
  }

  return Object.keys(patch).length > 0 ? patch : undefined;
}

/** The settings dialog's sections, in order. */
export type SiteSettingsSectionKey = 'general' | 'access' | 'lifespan' | 'layout' | 'danger';

/** The sections a patch's fields belong to: what the section list marks as unsaved. */
export function changedSections(patch: AdhManagedSiteUpdate | undefined): ReadonlySet<SiteSettingsSectionKey> {
  const changed = new Set<SiteSettingsSectionKey>();
  if (!patch) return changed;
  if (
    patch.title !== undefined ||
    patch.slug !== undefined ||
    patch.description !== undefined ||
    patch.colorMode !== undefined
  ) {
    changed.add('general');
  }
  if (patch.visibility !== undefined) changed.add('access');
  if (patch.lifespan !== undefined) changed.add('lifespan');
  if (patch.document !== undefined) changed.add('layout');
  return changed;
}

/** The spans a lifespan select offers: {@link SPAN_OPTIONS}, plus `current` in order when it is
 *  none of them (a span set from the command line or the API). */
export function spanOptionsFor(current: number | null): number[] {
  if (current === null || SPAN_OPTIONS.includes(current)) return [...SPAN_OPTIONS];
  return [...SPAN_OPTIONS, current].sort((a, b) => a - b);
}
