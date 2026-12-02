// sitePropKind over every prop in the catalog snapshot: each gets a kind, enums list their values,
// and the props whose field matters most are sorted to the field the arranger should draw.
import { describe, expect, it } from 'vitest';
import { catalogElement, siteCatalog, type SiteCatalogProp } from '@adh-sdk/site-renderer';
import { sitePropEnum, sitePropKind } from '../site-prop-kind';

const KINDS = ['text', 'longText', 'enum', 'boolean', 'number', 'json'];

function prop(type: string, name: string): SiteCatalogProp {
  const found = catalogElement(type)?.props.find((p) => p.name === name);
  if (!found) throw new Error(`no prop ${type}.${name}`);
  return found;
}

describe('sitePropKind', () => {
  const every = siteCatalog.elements.flatMap((element) =>
    element.props.map((p) => [`${element.type}.${p.name}`, p] as const),
  );

  it.each(every)('%s gets a kind, and an enum its values', (_name, p) => {
    const kind = sitePropKind(p);
    expect(KINDS).toContain(kind);
    if (kind === 'enum') {
      expect(sitePropEnum(p).length).toBeGreaterThan(0);
      expect(sitePropEnum(p)).toEqual(p.schema.enum);
    } else {
      expect(sitePropEnum(p)).toEqual([]);
    }
  });

  it('draws one-line strings as text fields', () => {
    expect(sitePropKind(prop('title', 'text'))).toBe('text');
    expect(sitePropKind(prop('progress-bar', 'label'))).toBe('text');
    expect(sitePropKind(prop('code', 'language'))).toBe('text');
    expect(sitePropKind(prop('log-stream', 'stream'))).toBe('text');
  });

  it('draws paragraphs, Markdown and code as text areas', () => {
    expect(sitePropKind(prop('description', 'text'))).toBe('longText');
    expect(sitePropKind(prop('markdown', 'content'))).toBe('longText');
    expect(sitePropKind(prop('callout', 'text'))).toBe('longText');
    expect(sitePropKind(prop('code', 'code'))).toBe('longText');
    expect(sitePropKind(prop('footer', 'text'))).toBe('longText');
  });

  it('draws a string-or-number choice as a text field', () => {
    expect(sitePropKind(prop('stat-tile', 'value'))).toBe('text');
    expect(sitePropKind(prop('steps', 'current'))).toBe('text');
  });

  it('draws enums, booleans and numbers by their own fields', () => {
    expect(sitePropKind(prop('callout', 'tone'))).toBe('enum');
    expect(sitePropEnum(prop('callout', 'tone'))).toEqual(['info', 'success', 'warning']);
    expect(sitePropKind(prop('chart', 'kind'))).toBe('enum');
    expect(sitePropKind(prop('progress-bar', 'showPercent'))).toBe('boolean');
    expect(sitePropKind(prop('heading', 'level'))).toBe('number');
    expect(sitePropKind(prop('log-stream', 'maxLines'))).toBe('number');
  });

  it('draws arrays, objects and choices that admit one as JSON', () => {
    expect(sitePropKind(prop('list', 'items'))).toBe('json');
    expect(sitePropKind(prop('progress-bar', 'progress'))).toBe('json');
    expect(sitePropKind(prop('key-value', 'items'))).toBe('json');
    expect(sitePropKind(prop('status-pill', 'tones'))).toBe('json');
  });
});
