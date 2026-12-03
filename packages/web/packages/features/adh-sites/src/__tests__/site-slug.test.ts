import { describe, expect, it } from 'vitest';
import {
  RESERVED_SITE_SLUG_SET,
  SITE_SLUG_MAX,
  SITE_SLUG_PATTERN,
  siteSlugFromTitle,
  siteSlugProblem,
} from '../site-slug';

describe('siteSlugFromTitle', () => {
  it('lower-cases and hyphenates', () => {
    expect(siteSlugFromTitle('Narratives Run')).toBe('narratives-run');
  });

  it('turns each run of punctuation into one hyphen and trims the ends', () => {
    expect(siteSlugFromTitle('  Release -- train! (v2) ')).toBe('release-train-v2');
    expect(siteSlugFromTitle('...Hub, foundation: phase 4...')).toBe('hub-foundation-phase-4');
  });

  it('drops accented letters the way the backend does, without folding them', () => {
    expect(siteSlugFromTitle('Café menu')).toBe('caf-menu');
    expect(siteSlugFromTitle('Über status')).toBe('ber-status');
  });

  it('cuts an 80-character title to 64 with no trailing hyphen', () => {
    const title = `${'a'.repeat(63)} ${'b'.repeat(16)}`;
    expect(title).toHaveLength(80);
    const slug = siteSlugFromTitle(title);
    expect(slug).toBe('a'.repeat(63));
    expect(slug.length).toBeLessThanOrEqual(SITE_SLUG_MAX);
    expect(SITE_SLUG_PATTERN.test(slug)).toBe(true);

    const long = siteSlugFromTitle('x'.repeat(80));
    expect(long).toBe('x'.repeat(64));
  });

  it('gives site for an empty title or one of only symbols', () => {
    expect(siteSlugFromTitle('')).toBe('site');
    expect(siteSlugFromTitle('!!! ???')).toBe('site');
    expect(siteSlugFromTitle('日本語')).toBe('site');
  });
});

describe('siteSlugProblem', () => {
  const taken = new Set(['release-train', 'old-site']);

  it('accepts a free, well-formed slug', () => {
    expect(siteSlugProblem('narratives-run', taken)).toBeNull();
    expect(siteSlugProblem('a', taken)).toBeNull();
    expect(siteSlugProblem('x'.repeat(64), taken)).toBeNull();
  });

  it('refuses a slug the grammar refuses', () => {
    const message = 'Use lower-case letters, digits and hyphens.';
    expect(siteSlugProblem('', taken)).toBe(message);
    expect(siteSlugProblem('Release', taken)).toBe(message);
    expect(siteSlugProblem('-release', taken)).toBe(message);
    expect(siteSlugProblem('release-', taken)).toBe(message);
    expect(siteSlugProblem('release train', taken)).toBe(message);
    expect(siteSlugProblem('x'.repeat(65), taken)).toBe(message);
  });

  it('refuses every reserved slug', () => {
    expect([...RESERVED_SITE_SLUG_SET].sort()).toEqual(['address', 'archived', 'catalog', 'new', 'settings', 'validate']);
    for (const slug of RESERVED_SITE_SLUG_SET) {
      expect(siteSlugProblem(slug, taken)).toBe('That address is reserved.');
    }
  });

  it('refuses a slug a site already uses', () => {
    expect(siteSlugProblem('release-train', taken)).toBe('A site already uses that address.');
    expect(siteSlugProblem('old-site', taken)).toBe('A site already uses that address.');
  });
});
