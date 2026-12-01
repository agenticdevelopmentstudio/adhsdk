import { describe, expect, it } from 'vitest';
import { parseSitesPath, sitesPathOf, type SitesView } from '../sites-path';

describe('sites path', () => {
  const cases: Array<[string[], SitesView]> = [
    [[], { kind: 'list' }],
    [['archived'], { kind: 'list', archived: true }],
    [['release-train'], { kind: 'site', slug: 'release-train' }],
    [['release-train', 'settings'], { kind: 'settings', slug: 'release-train' }],
  ];

  it.each(cases)('parses %j', (path, view) => {
    expect(parseSitesPath(path)).toEqual(view);
  });

  it.each(cases)('round-trips %j', (path, view) => {
    expect(sitesPathOf(view)).toEqual(path);
    expect(parseSitesPath(sitesPathOf(view))).toEqual(view);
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
