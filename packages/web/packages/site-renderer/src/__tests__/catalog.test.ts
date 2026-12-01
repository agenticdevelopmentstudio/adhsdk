import { describe, expect, it } from 'vitest';
import {
  catalogElement,
  elementName,
  propDefaults,
  siteCatalog,
  siteTemplates,
} from '../catalog';
import { SITE_TONE_TO_FAMILY, siteStatusTone } from '../tones';
import { isBinding, resolvePointer } from '../site-document';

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
  it('is a binding only as an object whose only key is $data, holding a string', () => {
    expect(isBinding({ $data: '/a' })).toBe(true);
    expect(isBinding({ $data: 1 })).toBe(false);
    expect(isBinding({ $data: '/a', extra: 1 })).toBe(false);
    expect(isBinding([{ $data: '/a' }])).toBe(false);
    expect(isBinding(null)).toBe(false);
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
