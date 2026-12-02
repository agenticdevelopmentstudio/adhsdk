// siteTemplateName: the one template-name lookup the list, the Archived card, the empty state and
// the feature's rail all share (phase 8 review fix f9). Read against the renderer's own catalog.
import { describe, expect, it } from 'vitest';
import { siteTemplates } from '@adh-sdk/site-renderer';
import { siteTemplateName } from '../site-badges';

describe('siteTemplateName', () => {
  it('names each starter template', () => {
    expect(siteTemplateName('progress')).toBe('Progress');
    expect(siteTemplateName('checklist')).toBe('Checklist');
    expect(siteTemplateName('run-monitor')).toBe('Run monitor');
    expect(siteTemplateName('status-page')).toBe('Status page');
  });

  it('names every template in the catalog by its catalog name', () => {
    expect(siteTemplates.length).toBeGreaterThan(0);
    for (const template of siteTemplates) {
      expect(siteTemplateName(template.key)).toBe(template.name);
    }
  });

  it('reads no template, an empty key or an unknown one as Custom', () => {
    expect(siteTemplateName(null)).toBe('Custom');
    expect(siteTemplateName('')).toBe('Custom');
    expect(siteTemplateName('no-such-template')).toBe('Custom');
  });
});
