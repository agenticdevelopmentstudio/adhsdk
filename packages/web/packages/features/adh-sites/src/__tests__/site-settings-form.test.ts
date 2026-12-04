// site-settings-form: an unchanged form sends nothing, each field alone sends only itself, the
// theme choice maps to the FishLamp theme with a colour mode, a timer turned off sends null, and a
// span the standard list lacks is still offered.
import { describe, expect, it } from 'vitest';
import type { AdhManagedSite } from '@adh-sdk/data/adh-sites';
import {
  changedSections,
  formFromSite,
  formWithLifespan,
  lifespanFromForm,
  patchFromForm,
  spanOptionsFor,
  SPAN_OPTIONS,
} from '../site-settings-form';

function site(over: Partial<AdhManagedSite> = {}): AdhManagedSite {
  return {
    id: 's1',
    ecosystemId: 'eco-1',
    owner: { kind: 'customer', id: 'c1' },
    address: { ecosystem: 'mikefullerton', site: 'narratives-run', path: '/mikefullerton/sites/narratives-run' },
    slug: 'narratives-run',
    title: 'Narratives run',
    description: 'Extracting facts',
    templateKey: 'run-monitor',
    themeKey: 'fishlamp',
    colorMode: 'dark',
    visibility: 'ecosystem',
    state: 'active',
    revision: 1,
    lifespan: { inactiveAfterMinutes: 1440, restartOnPush: true, archiveAfterMinutes: 1440 },
    lastActivityAt: null,
    stateChangedAt: null,
    schedule: { inactivatesAt: null, archivesAt: null, deletesAt: null },
    createdBy: 'u1',
    createdAt: null,
    updatedAt: null,
    ...over,
  };
}

describe('patchFromForm', () => {
  it('gives undefined for an unchanged form', () => {
    const s = site();
    expect(patchFromForm(s, formFromSite(s))).toBeUndefined();
  });

  it('sends each changed field alone', () => {
    const s = site();
    const form = formFromSite(s);
    expect(patchFromForm(s, { ...form, title: 'Renamed' })).toEqual({ title: 'Renamed' });
    expect(patchFromForm(s, { ...form, slug: 'renamed' })).toEqual({ slug: 'renamed' });
    expect(patchFromForm(s, { ...form, description: 'New' })).toEqual({ description: 'New' });
    expect(patchFromForm(s, { ...form, visibility: 'public' })).toEqual({ visibility: 'public' });
    expect(patchFromForm(s, { ...form, restartOnPush: false })).toEqual({
      lifespan: { restartOnPush: false },
    });
    expect(patchFromForm(s, { ...form, inactiveAfterMinutes: 60 })).toEqual({
      lifespan: { inactiveAfterMinutes: 60 },
    });
    expect(patchFromForm(s, { ...form, archiveAfterMinutes: 4320 })).toEqual({
      lifespan: { archiveAfterMinutes: 4320 },
    });
  });

  it('trims the title and the slug, so surrounding spaces alone change nothing', () => {
    const s = site();
    const form = formFromSite(s);
    expect(patchFromForm(s, { ...form, title: ' Narratives run ', slug: 'narratives-run ' })).toBeUndefined();
  });

  it('maps a theme choice to the FishLamp theme and a colour mode', () => {
    const s = site();
    const form = formFromSite(s);
    expect(form.theme).toBe('dark');
    expect(patchFromForm(s, { ...form, theme: 'light' })).toEqual({ themeKey: 'fishlamp', colorMode: 'light' });
    expect(patchFromForm(s, { ...form, theme: 'system' })).toEqual({ themeKey: 'fishlamp', colorMode: 'system' });
  });

  it('sends null for a timer turned off, and its span when turned back on', () => {
    const s = site();
    const form = formFromSite(s);
    expect(patchFromForm(s, { ...form, inactiveOn: false })).toEqual({
      lifespan: { inactiveAfterMinutes: null },
    });
    expect(patchFromForm(s, { ...form, archiveOn: false })).toEqual({
      lifespan: { archiveAfterMinutes: null },
    });

    const off = site({ lifespan: { inactiveAfterMinutes: null, restartOnPush: false, archiveAfterMinutes: null } });
    const offForm = formFromSite(off);
    expect(offForm.inactiveOn).toBe(false);
    expect(patchFromForm(off, offForm)).toBeUndefined();
    expect(patchFromForm(off, { ...offForm, inactiveOn: true })).toEqual({
      lifespan: { inactiveAfterMinutes: 1440 },
    });
  });
});

describe('spanOptionsFor', () => {
  it('offers the standard spans', () => {
    expect(spanOptionsFor(1440)).toEqual([60, 360, 1440, 4320, 10080, 43200]);
    expect(spanOptionsFor(null)).toEqual([...SPAN_OPTIONS]);
  });

  it('offers an off-list span in order', () => {
    expect(spanOptionsFor(90)).toEqual([60, 90, 360, 1440, 4320, 10080, 43200]);
  });
});

describe('the layout in the form', () => {
  const doc = { version: 1, root: ['h1'], elements: { h1: { type: 'heading', props: {} } } };

  it('opens a list row (no document) with no layout draft, and sends no document', () => {
    const s = site();
    const form = formFromSite(s);
    expect(form.document).toBeNull();
    expect(patchFromForm(s, form)).toBeUndefined();
  });

  it('opens a read site with a copy of its document, unchanged until edited', () => {
    const s = site({ document: doc });
    const form = formFromSite(s);
    expect(form.document).toEqual(doc);
    expect(form.document).not.toBe(doc);
    expect(patchFromForm(s, form)).toBeUndefined();
  });

  it('opens a site with an unreadable document as an empty one', () => {
    const form = formFromSite(site({ document: null }));
    expect(form.document?.root).toEqual([]);
  });

  it('sends a changed document alone, leaving the template key', () => {
    const s = site({ document: doc });
    const form = formFromSite(s);
    const next = { ...form, document: { ...form.document!, root: [] } };
    expect(patchFromForm(s, next)).toEqual({ document: next.document });
  });
});

describe('changedSections', () => {
  it('names the section each changed field sits in', () => {
    expect([...changedSections(undefined)]).toEqual([]);
    expect([...changedSections({ title: 'x', colorMode: 'light' })]).toEqual(['general']);
    expect([...changedSections({ visibility: 'public' })]).toEqual(['access']);
    expect([...changedSections({ lifespan: { restartOnPush: false } })]).toEqual(['lifespan']);
    expect([...changedSections({ document: {} })]).toEqual(['layout']);
  });
});

describe('the lifespan adapter', () => {
  it('speaks null for a timer that is off, and keeps its span in the form', () => {
    const form = formFromSite(site({ lifespan: { inactiveAfterMinutes: 360, restartOnPush: true, archiveAfterMinutes: null } }));
    expect(lifespanFromForm(form)).toEqual({ inactiveAfterMinutes: 360, restartOnPush: true, archiveAfterMinutes: null });
    const off = formWithLifespan(form, { inactiveAfterMinutes: null, restartOnPush: true, archiveAfterMinutes: null });
    expect(off.inactiveOn).toBe(false);
    expect(off.inactiveAfterMinutes).toBe(360);
  });
});
