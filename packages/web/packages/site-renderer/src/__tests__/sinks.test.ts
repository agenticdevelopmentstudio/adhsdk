import { describe, expect, it } from 'vitest';
import { markdownIsSafe, resolveFileRef, siteFileContentUrl, siteSafeHref } from '../sinks';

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

describe('siteFileContentUrl (7.2.1)', () => {
  it('builds <base>/files/<id>/content with the id encoded', () => {
    expect(siteFileContentUrl('https://api.example/api/public/sites/acme/status', 'file_1')).toBe(
      'https://api.example/api/public/sites/acme/status/files/file_1/content',
    );
    expect(siteFileContentUrl('/api/sites/acme/status', 'a/b c')).toBe('/api/sites/acme/status/files/a%2Fb%20c/content');
  });
});

describe('resolveFileRef (7.2.1)', () => {
  const BASE = 'https://api.example/api/public/sites/acme/status';
  const files = { '/files/a.png': 'file_a' };

  it("maps a /files/ path through files to the file's content address", () => {
    expect(resolveFileRef('/files/a.png', files, BASE)).toEqual({
      url: `${BASE}/files/file_a/content`,
      fileId: 'file_a',
      refused: false,
      missing: false,
    });
  });

  it('maps a /files/ path by its name too', () => {
    expect(resolveFileRef('/files/a.png', { 'a.png': 'file_n' }, BASE).url).toBe(`${BASE}/files/file_n/content`);
  });

  it("prefers the file's blob URL in fileUrls over the content address", () => {
    expect(resolveFileRef('/files/a.png', files, BASE, { file_a: 'blob:hub/1' }).url).toBe('blob:hub/1');
    expect(resolveFileRef('/files/a.png', files, null, { file_a: 'blob:hub/1' }).url).toBe('blob:hub/1');
  });

  it('is unresolved, with the file id, when fileBase is null and no blob URL exists', () => {
    expect(resolveFileRef('/files/a.png', files, null)).toEqual({ fileId: 'file_a', refused: false, missing: false });
    expect(resolveFileRef('/files/a.png', files, null, { other: 'blob:hub/2' }).url).toBeUndefined();
  });

  it('refuses /files/../x', () => {
    expect(resolveFileRef('/files/../x', files, BASE)).toEqual({ refused: true, missing: false });
  });

  it('reports a file the site does not hold as missing', () => {
    expect(resolveFileRef('/files/b.png', files, BASE)).toEqual({ refused: false, missing: true });
  });

  it('passes an https URL as is, and refuses other schemes', () => {
    expect(resolveFileRef('https://cdn.example/x.png', files, BASE).url).toBe('https://cdn.example/x.png');
    expect(resolveFileRef('https://cdn.example/x.png', files, null).url).toBe('https://cdn.example/x.png');
    expect(resolveFileRef('data:image/png;base64,AAAA', files, BASE).refused).toBe(true);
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
