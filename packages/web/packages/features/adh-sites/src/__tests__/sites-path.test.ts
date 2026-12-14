import { describe, expect, it } from 'vitest';
import {
  isReservedSiteSlug,
  parseSitesPath,
  RESERVED_SITE_SLUGS,
  sitesPathOf,
  type SitesView,
} from '../sites-path';

describe('sites path', () => {
  const cases: Array<[string[], SitesView]> = [
    [[], { kind: 'list' }],
    [['archived'], { kind: 'list', archived: true }],
    [['release-train'], { kind: 'site', slug: 'release-train' }],
    [['release-train', 'settings'], { kind: 'settings', slug: 'release-train' }],
    [['release-train', 'design'], { kind: 'design', slug: 'release-train' }],
    [['release-train', 'data'], { kind: 'data', slug: 'release-train' }],
    [['release-train', 'files'], { kind: 'files', slug: 'release-train' }],
    [['release-train', 'cli'], { kind: 'cli', slug: 'release-train' }],
    [['new'], { kind: 'new' }],
    [['new', 'run-monitor'], { kind: 'new', templateKey: 'run-monitor' }],
  ];

  it('writes the plain wizard for a new view with an empty template key', () => {
    expect(sitesPathOf({ kind: 'new', templateKey: '' })).toEqual(['new']);
  });

  it('ignores segments past the template key', () => {
    expect(parseSitesPath(['new', 'run-monitor', 'extra'])).toEqual({ kind: 'new', templateKey: 'run-monitor' });
    expect(parseSitesPath(['release-train', 'design', 'extra'])).toEqual({ kind: 'design', slug: 'release-train' });
  });

  it.each(cases)('parses %j', (path, view) => {
    expect(parseSitesPath(path)).toEqual(view);
  });

  it.each(cases)('round-trips %j', (path, view) => {
    expect(sitesPathOf(view)).toEqual(path);
    expect(parseSitesPath(sitesPathOf(view))).toEqual(view);
  });

  // 3.1(c): a hub URL from before the topics still lands on the topic that holds its view.
  it('3.1(c) opens the Settings topic for the old settings view', () => {
    expect(parseSitesPath(['release-train', 'settings'])).toEqual({ kind: 'settings', slug: 'release-train' });
  });

  it('3.1(c) opens the Design topic for the old layout view', () => {
    expect(parseSitesPath(['release-train', 'layout'])).toEqual({ kind: 'design', slug: 'release-train' });
    expect(sitesPathOf(parseSitesPath(['release-train', 'layout']))).toEqual(['release-train', 'design']);
  });

  it('writes the plain list for a list view without archived', () => {
    expect(sitesPathOf({ kind: 'list', archived: false })).toEqual([]);
  });

  it('ignores segments past the second', () => {
    expect(parseSitesPath(['release-train', 'settings', 'extra'])).toEqual({
      kind: 'settings',
      slug: 'release-train',
    });
    expect(parseSitesPath(['archived', 'extra'])).toEqual({ kind: 'list', archived: true });
  });

  it('reads a second segment other than settings as the site', () => {
    expect(parseSitesPath(['release-train', 'logs'])).toEqual({ kind: 'site', slug: 'release-train' });
  });

  it('drops empty segments', () => {
    expect(parseSitesPath(['', 'release-train', ''])).toEqual({ kind: 'site', slug: 'release-train' });
    expect(parseSitesPath([''])).toEqual({ kind: 'list' });
  });
});

// adh-sites-028: the first segments the grammar keeps for itself, so the settings form refuses them.
describe('reserved slugs', () => {
  it('reserves archived and new, and nothing else', () => {
    expect(RESERVED_SITE_SLUGS).toEqual(['archived', 'new']);
  });

  it('is true only for a reserved slug', () => {
    expect(isReservedSiteSlug('archived')).toBe(true);
    expect(isReservedSiteSlug('new')).toBe(true);
    expect(isReservedSiteSlug('settings')).toBe(false);
    expect(isReservedSiteSlug('release-train')).toBe(false);
  });

  it('matches the whole slug, case and all', () => {
    expect(isReservedSiteSlug('Archived')).toBe(false);
    expect(isReservedSiteSlug('archived-2')).toBe(false);
    expect(isReservedSiteSlug('')).toBe(false);
  });

  it('would make a site slugged archived unreachable, which is why it is reserved', () => {
    expect(parseSitesPath(sitesPathOf({ kind: 'site', slug: 'archived' }))).toEqual({
      kind: 'list',
      archived: true,
    });
  });
});
