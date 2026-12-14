import { describe, expect, it } from 'vitest';
import {
  catalogElement,
  elementName,
  propDefaults,
  siteCatalog,
  siteTemplates,
} from '../catalog';
import { SITE_TONE_TO_FAMILY, siteStatusTone } from '../tones';
import { bindingLiteral, isBinding, resolvePointer, siteBinding } from '../site-document';

describe('the catalog snapshot', () => {
  it('holds 30 elements, 9 templates and schema version 1', () => {
    expect(siteCatalog.schemaVersion).toBe(1);
    expect(siteCatalog.elements).toHaveLength(30);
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
