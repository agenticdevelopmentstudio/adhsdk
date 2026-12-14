import { cleanup, render, screen } from '@testing-library/react';
import { afterEach, beforeEach, describe, expect, it, vi } from 'vitest';
import type { LogTailLine } from '@adh-sdk/ui/blocks/log-tail';
import { siteCatalog, siteTemplates, type SiteTemplate } from '../catalog';
import { SiteRenderer } from '../renderer';

// The real renderer runs shiki asynchronously; these tests only need to know what was drawn.
vi.mock('@adh-sdk/markdown', () => ({
  MarkdownRenderer: ({ content }: { content: string }) => <div data-testid="markdown">{content}</div>,
}));

// How many times each element type's adapter ran in the current render. The renderer calls an
// adapter once for each element it draws (a repeat draws the placeholder instead), so with no
// placeholder on the page, these counts are how many elements of each type were drawn.
const drawnByType = vi.hoisted(() => new Map<string, number>());

vi.mock('../elements', async (importOriginal) => {
  const original = await importOriginal<typeof import('../elements')>();
  const counted: typeof original.ELEMENT_ADAPTERS = {};
  for (const [type, adapter] of Object.entries(original.ELEMENT_ADAPTERS)) {
    counted[type] = (props, ctx) => {
      drawnByType.set(type, (drawnByType.get(type) ?? 0) + 1);
      return adapter(props, ctx);
    };
  }
  return { ...original, ELEMENT_ADAPTERS: counted };
});

const MAIN_LOG: LogTailLine[] = [
  { seq: 410, kind: 'error', text: 'extract a.md · provider timeout', at: '2026-12-01T14:02:11Z' },
  { seq: 411, kind: 'start', text: 'extract b.md', at: '2026-12-01T14:02:12Z' },
  { seq: 412, kind: 'ok', text: 'extract b.md · 14 facts', at: '2026-12-01T14:02:19Z' },
];

function logsFor(template: SiteTemplate): Record<string, LogTailLine[]> {
  return template.key === 'run-monitor' ? { main: MAIN_LOG } : {};
}

/** How many elements of each type the document holds. */
function typeCounts(template: SiteTemplate): Map<string, number> {
  const counts = new Map<string, number>();
  for (const element of Object.values(template.document.elements)) {
    counts.set(element.type, (counts.get(element.type) ?? 0) + 1);
  }
  return counts;
}

/** Whether the template's document holds an element of `type`. */
function holds(template: SiteTemplate, type: string): boolean {
  return Object.values(template.document.elements).some((element) => element.type === type);
}

describe('every template renders with its sample data', () => {
  beforeEach(() => {
    drawnByType.clear();
  });
  afterEach(() => {
    cleanup();
  });

  it.each(siteTemplates.map((template) => [template.key, template] as const))('%s', (_key, template) => {
    const { container } = render(
      <SiteRenderer
        document={template.document}
        data={template.sampleData}
        logs={logsFor(template)}
        site={template.sampleSite}
      />,
    );

    const placeholders = Array.from(container.querySelectorAll('[data-site-placeholder]')).map(
      (el) => el.textContent ?? '',
    );
    expect(placeholders).toEqual([]);

    // Every element id draws exactly once: each type's adapter ran once per element of that type,
    // and none drew a placeholder (an id placed twice, or never reached, would change the count).
    expect(Object.fromEntries(drawnByType)).toEqual(Object.fromEntries(typeCounts(template)));

    // The title and subtitle carry no text: they draw the sample site's, as the gallery shows them.
    if (template.key !== 'custom') expect(holds(template, 'title')).toBe(true);
    if (holds(template, 'title')) {
      expect(screen.getByRole('heading', { level: 1 })).toHaveTextContent(template.sampleSite.title);
    }
    const description = template.sampleSite.description;
    if (holds(template, 'subtitle') && description !== null) {
      expect(screen.getAllByText(description).length).toBeGreaterThan(0);
    }
  });

  it.each(siteTemplates.map((template) => [template.key, template] as const))(
    '%s draws no heading and no placeholder without a site',
    (_key, template) => {
      const { container } = render(
        <SiteRenderer document={template.document} data={template.sampleData} logs={logsFor(template)} />,
      );
      expect(container.querySelector('[data-site-placeholder]')).toBeNull();
      expect(container.querySelector('h1')).toBeNull();
    },
  );
});

// The 30 card titles in the planning repo's
// docs/planning/2026-12-01-adh-sites-checklist-mockups/elements.html, in the mockup's order.
const MOCKUP_CARD_TITLES = [
  'Title',
  'Subtitle',
  'Description',
  'Heading',
  'Markdown',
  'Callout',
  'Code',
  'List',
  'Divider',
  'Image',
  'File link',
  'Link list',
  'Stat tile',
  'Table',
  'Key/value',
  'Badge',
  'Timeline',
  'Chart',
  'Progress bar',
  'Checklist',
  'Phase card',
  'Status pill',
  'Log stream',
  'Steps',
  'Alert',
  'Card',
  'Section',
  'Columns',
  'Accordion',
  'Footer',
] as const;

// Kinds added to the catalog after the mockup, each with the change that added it.
const ADDED_AFTER_MOCKUP = [
  'File list', // adh-sites-ux-fixes 4.2
] as const;

describe('the catalog matches the elements mockup', () => {
  it('names every element with one of the mockup card titles, or a kind added since', () => {
    expect(MOCKUP_CARD_TITLES).toHaveLength(30);
    const titles: ReadonlySet<string> = new Set([...MOCKUP_CARD_TITLES, ...ADDED_AFTER_MOCKUP]);
    for (const element of siteCatalog.elements) {
      expect(titles.has(element.name), `${element.type} is named "${element.name}"`).toBe(true);
    }
  });
});
