import { describe, expect, it } from 'vitest';
import {
  catalogElement,
  elementName,
  propDefaults,
  siteCatalog,
  siteTemplates,
} from '../catalog';
import { isSafeFileRef, isSiteFilePath, siteFileName } from '../catalog/safety';
import { SITE_TONE_TO_FAMILY, siteStatusTone } from '../tones';
import { bindingLiteral, isBinding, resolvePointer, siteBinding } from '../site-document';

describe('the catalog snapshot', () => {
  it('holds 31 elements, 9 templates and schema version 1', () => {
    expect(siteCatalog.schemaVersion).toBe(1);
    expect(siteCatalog.elements).toHaveLength(31);
    expect(siteTemplates).toHaveLength(9);
  });

  it('gives each prop its default, skipping null defaults', () => {
    const defaults = propDefaults('log-stream');
    expect(defaults).toMatchObject({ stream: 'main' });
    expect(Object.hasOwn(defaults, 'title')).toBe(false);
    expect(propDefaults('gauge')).toEqual({});
  });

  it('looks elements up by type', () => {
    expect(catalogElement('chart')?.type).toBe('chart');
    expect(elementName('chart')).toBe('Chart');
    expect(catalogElement('gauge')).toBeUndefined();
  });

  it('maps failed to danger in the status-pill tones', () => {
    expect(siteCatalog.rules.statusPillTones.failed).toBe('danger');
    expect(siteStatusTone('FAILED')).toBe('danger');
    expect(siteStatusTone('Shipping', { shipping: 'info' })).toBe('info');
    expect(siteStatusTone('unheard-of')).toBe('neutral');
  });

  it('maps every site tone to a family tone', () => {
    expect(SITE_TONE_TO_FAMILY).toEqual({
      neutral: 'neutral',
      info: 'blue',
      success: 'success',
      warning: 'orange',
      danger: 'error',
    });
  });
});

describe('bindings', () => {
  it('is a binding only as an object holding $data as a string and at most a $literal beside it', () => {
    expect(isBinding({ $data: '/a' })).toBe(true);
    expect(isBinding({ $data: '/a', $literal: 'Typed text' })).toBe(true);
    expect(isBinding({ $data: '/a', $literal: ['one', 'two'] })).toBe(true);
    expect(isBinding({ $data: 1 })).toBe(false);
    expect(isBinding({ $literal: 'only' })).toBe(false);
    expect(isBinding({ $data: '/a', extra: 1 })).toBe(false);
    expect(isBinding({ $data: '/a', $literal: 'x', extra: 1 })).toBe(false);
    expect(isBinding([{ $data: '/a' }])).toBe(false);
    expect(isBinding(null)).toBe(false);
  });

  it('reads and writes the literal a binding carries', () => {
    expect(bindingLiteral({ $data: '/a', $literal: 'Typed text' })).toBe('Typed text');
    expect(bindingLiteral({ $data: '/a' })).toBeUndefined();
    expect(siteBinding('/a', 'Typed text')).toEqual({ $data: '/a', $literal: 'Typed text' });
    expect(siteBinding('/a', undefined)).toEqual({ $data: '/a' });
    expect(Object.hasOwn(siteBinding('/a', undefined), '$literal')).toBe(false);
  });

  it('keeps a binding with a literal through a save and load as JSON (2.5.7)', () => {
    const saved = JSON.parse(JSON.stringify({ text: siteBinding('/description', 'Typed text') })) as {
      text: unknown;
    };
    expect(isBinding(saved.text)).toBe(true);
    expect(saved.text).toEqual({ $data: '/description', $literal: 'Typed text' });
  });

  it('resolves a pointer through objects and arrays, unescaping ~1 and ~0', () => {
    const data = { 'a/b': { 'c~d': [10, 20] } };
    expect(resolvePointer(data, '/a~1b/c~0d/1')).toBe(20);
    expect(resolvePointer(data, '')).toBe(data);
    expect(resolvePointer(data, '/a~1b/c~0d/2')).toBeUndefined();
    expect(resolvePointer(data, '/missing')).toBeUndefined();
    expect(resolvePointer(data, 'no-slash')).toBeUndefined();
  });
});

describe('the file-list kind in the snapshot (adh-sites-ux-fixes 4.2)', () => {
  it('8.1 the synced snapshot puts no cap on how many files a file list holds', () => {
    const files = catalogElement('file-list')!.props.find((prop) => prop.name === 'files')!;
    expect(files.schema).not.toHaveProperty('maxItems');
    expect(files.description).not.toMatch(/up to \d+/);
    // The document schema's copy of the prop, which the JSON-schema readers see, is uncapped too.
    expect(JSON.stringify(siteCatalog)).not.toContain('files to list, up to');
  });

  it('4.2.16 the adhsdk catalog snapshot knows file-list, with files (required) and title, neither bindable', () => {
    const fileList = catalogElement('file-list');
    expect(fileList).toBeDefined();
    expect(fileList?.group).toBe('media');
    expect(fileList?.name).toBe('File list');
    expect(fileList?.container).toBeNull();
    expect(fileList?.props.map((prop) => prop.name)).toEqual(['files', 'title']);
    const [files, title] = fileList!.props;
    expect(files).toMatchObject({ name: 'files', required: true, bindable: false });
    expect(files!.schema).toMatchObject({ type: 'array', items: { type: 'string' } });
    expect(files!.schema).not.toHaveProperty('maxItems');
    expect(title).toMatchObject({ name: 'title', required: false, bindable: false });
    expect(title!.schema).toMatchObject({ type: 'string' });
    const types = siteCatalog.elements.map((element) => element.type);
    expect(types.indexOf('file-list')).toBe(types.indexOf('link-list') + 1);
  });
});

// The synced file rule (safety.ts, from adhbackend): the names a person's files really carry are
// site file paths now, and a path still never steps outside /files/.
describe('the synced site file path rule (adh-sites-ux-fixes 4.1)', () => {
  const NNBSP = '\u202f';
  it.each<[string, string]>([
    ['4.1.1', `/files/Screenshot 2026-05-18 at 3.49.36${NNBSP}PM.png`],
    ['4.1.2', '/files/what?.pdf'],
    ['4.1.3', '/files/notes #3.txt'],
    ['4.1.4', '/files/100% done.txt'],
    ['4.1.5', '/files/Q&A.md'],
    ['4.1.6', '/files/résumé café.pdf'],
    ['4.1.7', '/files/party 🎉.png'],
    ['4.1.8', '/files/.env.example'],
    ['4.1.9', `/files/${'a'.repeat(251)}.txt`],
  ])('%s accepts %s as a site file path and a file reference', (_id, path) => {
    expect(isSiteFilePath(path)).toBe(true);
    expect(isSafeFileRef(path)).toBe(true);
  });

  it('4.1.9 a name of 255 characters is one the rule holds whole', () => {
    const path = `/files/${'a'.repeat(251)}.txt`;
    expect(siteFileName(path)).toHaveLength(255);
  });

  it.each<[string, string]>([
    ['4.1.16', '/files/.'],
    ['4.1.16', '/files/a/./b.txt'],
    ['4.1.17', '/files/..'],
    ['4.1.17', '/files/../secret.txt'],
    ['4.1.17', '/files/%2e%2e'],
    ['4.1.18', '/files/a%2fb.txt'],
    ['4.1.18', '/files/a%2Fb.txt'],
    ['4.1.18', '/files/a%5cb.txt'],
  ])('%s refuses %s', (_id, path) => {
    expect(isSiteFilePath(path)).toBe(false);
    expect(isSafeFileRef(path)).toBe(false);
  });

  it.each<[string, string]>([
    ['a C1 control (U+0085)', '/files/a\u0085b.txt'],
    ['a bidirectional override (U+202E)', '/files/invoice‮fdp.exe'],
    ['the Arabic letter mark (U+061C)', '/files/a؜b.txt'],
    ['the left-to-right mark (U+200E)', '/files/a‎b.txt'],
    ['the right-to-left mark (U+200F)', '/files/a‏b.txt'],
  ])('refuses a name holding %s (site-renderer-101)', (_what, path) => {
    expect(isSiteFilePath(path)).toBe(false);
    expect(isSafeFileRef(path)).toBe(false);
  });

  it('counts a name in characters (code points): 256 😀 are accepted, 257 refused (site-renderer-101)', () => {
    expect(isSiteFilePath(`/files/${'😀'.repeat(256)}`)).toBe(true);
    expect(isSafeFileRef(`/files/${'😀'.repeat(256)}`)).toBe(true);
    expect(isSiteFilePath(`/files/${'😀'.repeat(257)}`)).toBe(false);
    expect(isSafeFileRef(`/files/${'😀'.repeat(257)}`)).toBe(false);
  });
});
