import { describe, expect, it } from 'vitest';
import { markdownIsSafe, resolveFileRef, siteSafeHref } from '../sinks';

describe('siteSafeHref', () => {
  it('refuses javascript: links', () => {
    expect(siteSafeHref('javascript:alert(1)')).toBeUndefined();
    expect(siteSafeHref(' java\tscript:alert(1)')).toBeUndefined();
  });

  it('passes allowed links as written', () => {
    expect(siteSafeHref('https://example.com/a')).toBe('https://example.com/a');
    expect(siteSafeHref('#top')).toBe('#top');
    expect(siteSafeHref(42)).toBeUndefined();
  });
});

describe('resolveFileRef', () => {
  const files = { '/files/a.png': 'https://bucket.example/a.png?sig=1' };

  it('maps a /files/ path through files', () => {
    expect(resolveFileRef('/files/a.png', files)).toEqual({
      url: 'https://bucket.example/a.png?sig=1',
      refused: false,
      missing: false,
    });
  });

  it('maps a /files/ path by its name too', () => {
    expect(resolveFileRef('/files/a.png', { 'a.png': 'https://bucket.example/n' }).url).toBe(
      'https://bucket.example/n',
    );
  });

  it('refuses /files/../x', () => {
    expect(resolveFileRef('/files/../x', files)).toEqual({ refused: true, missing: false });
  });

  it('reports a file the site does not hold as missing', () => {
    expect(resolveFileRef('/files/b.png', files)).toEqual({ refused: false, missing: true });
  });

  it('passes an https URL as is, and refuses other schemes', () => {
    expect(resolveFileRef('https://cdn.example/x.png', files).url).toBe('https://cdn.example/x.png');
    expect(resolveFileRef('data:image/png;base64,AAAA', files).refused).toBe(true);
  });
});

describe('markdownIsSafe', () => {
  it('finds markdown holding <script> unsafe', () => {
    expect(markdownIsSafe('Hello <script>alert(1)</script>')).toBe(false);
  });

  it('finds plain markdown safe', () => {
    expect(markdownIsSafe('# Title\n\n[docs](https://example.com) and `<b>` in code')).toBe(true);
  });
});
