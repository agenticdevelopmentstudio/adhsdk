// site-data-edit: the Data topic's pure rules. Which props hold content and which elements get a
// row (3.4 a, g), the editor each shape gets (3.4 d), where a value is written and how a bound
// sub-path is set inside its key's value (3.4 b, c), the keys no element reads (3.4 h), and the
// sentence that refuses a value that is not JSON or does not fit its element (3.4 e).
import { describe, expect, it } from 'vitest';
import { catalogElement, type SiteCatalogProp, type SiteDocument } from '@adh-sdk/site-renderer';
import {
  NOT_JSON,
  isSiteContentProp,
  parseSiteJson,
  siteContentRows,
  siteContentValue,
  siteContentWrites,
  siteDataEditorKind,
  siteKeyValueWith,
  UNWRITABLE,
  siteTextValue,
  siteValueFault,
  unreadSiteDataKeys,
} from '../site-data-edit';

function prop(type: string, name: string): SiteCatalogProp {
  const found = catalogElement(type)?.props.find((p) => p.name === name);
  if (!found) throw new Error(`no prop ${type}.${name}`);
  return found;
}

function page(elements: SiteDocument['elements'], root = Object.keys(elements)): SiteDocument {
  return { schemaVersion: 1, root, elements };
}

describe('isSiteContentProp', () => {
  it('3.4(g) counts what an element shows as content, and style and layout props as not', () => {
    expect(isSiteContentProp(prop('heading', 'text'), 'Hi')).toBe(true);
    expect(isSiteContentProp(prop('table', 'rows'), [])).toBe(true);
    expect(isSiteContentProp(prop('divider', 'label'), 'Or')).toBe(true);
    expect(isSiteContentProp(prop('heading', 'level'), 2)).toBe(false);
    expect(isSiteContentProp(prop('callout', 'tone'), 'info')).toBe(false);
    expect(isSiteContentProp(prop('columns', 'split'), 'equal')).toBe(false);
    expect(isSiteContentProp(prop('accordion', 'openFirst'), true)).toBe(false);
    expect(isSiteContentProp(prop('status-pill', 'tones'), {})).toBe(false);
    expect(isSiteContentProp(prop('code', 'language'), 'bash')).toBe(false);
  });

  it('3.4(g) counts any prop bound to data as content, whatever its kind', () => {
    expect(isSiteContentProp(prop('badge', 'tone'), { $data: '/status/tone' })).toBe(true);
  });
});

describe('siteContentRows', () => {
  const doc = page(
    {
      'heading-1': { type: 'heading', props: { text: 'Overview', level: 2 } },
      'badge-1': { type: 'badge', props: { text: { $data: '/status/phase' }, tone: 'info' } },
      'divider-1': { type: 'divider', props: {} },
      'divider-2': { type: 'divider', props: { label: 'Later' } },
      'columns-1': { type: 'columns', props: { split: 'equal' }, children: ['card-1', 'card-2'] },
      'card-1': { type: 'card', props: {}, children: [] },
      'card-2': { type: 'card', props: { title: 'Totals' }, children: [] },
      'accordion-1': { type: 'accordion', props: { openFirst: true }, children: [] },
      'log-1': { type: 'log-stream', props: { stream: 'build', title: 'Build' } },
      'mystery-1': { type: 'mystery', props: { text: 'x' } },
    },
    ['heading-1', 'badge-1', 'divider-1', 'divider-2', 'columns-1', 'accordion-1', 'log-1', 'mystery-1'],
  );

  it('3.4(a) names each element that holds content, in drawing order, with its id', () => {
    expect(siteContentRows(doc).map((row) => [row.name, row.id])).toEqual([
      ['Heading', 'heading-1'],
      ['Badge', 'badge-1'],
      ['Divider', 'divider-2'],
      ['Card', 'card-2'],
    ]);
  });

  it('3.4(g) gives no row to a divider with no label, columns, an accordion, an empty card, a log stream or an unknown type', () => {
    const ids = siteContentRows(doc).map((row) => row.id);
    for (const id of ['divider-1', 'columns-1', 'card-1', 'accordion-1', 'log-1', 'mystery-1']) {
      expect(ids).not.toContain(id);
    }
  });

  it('3.4(b) 3.4(c) says where each content prop lives: its data key and pointer, or the layout', () => {
    const [heading, badge] = siteContentRows(doc);
    expect(heading!.props.map((p) => [p.name, p.source])).toEqual([['text', { kind: 'layout' }]]);
    expect(heading!.keys).toEqual([]);
    expect(badge!.props.map((p) => [p.name, p.source])).toEqual([
      ['text', { kind: 'data', key: 'status', pointer: '/status/phase', wholeKey: false }],
    ]);
    expect(badge!.keys).toEqual(['status']);
  });

  it('3.4(b) shows a bound prop from the data at its pointer, and its literal until the key holds one', () => {
    const bound = page({
      'stat-1': { type: 'stat-tile', props: { label: 'Tokens', value: { $data: '/tokens', $literal: '0' } } },
    });
    const value = siteContentRows(bound)[0]!.props.find((p) => p.name === 'value')!;
    expect(siteContentValue(value, { tokens: 42 })).toBe(42);
    expect(siteContentValue(value, {})).toBe('0');
  });

  it("phase6-review starts a bound prop from its literal when the key holds '' or null, as the page draws it", () => {
    const bound = page({
      'stat-1': { type: 'stat-tile', props: { label: 'Tokens', value: { $data: '/tokens', $literal: '0' } } },
    });
    const value = siteContentRows(bound)[0]!.props.find((p) => p.name === 'value')!;
    expect(siteContentValue(value, { tokens: '' })).toBe('0');
    expect(siteContentValue(value, { tokens: null })).toBe('0');
  });
});

describe('siteDataEditorKind', () => {
  it('3.4(d) gives each value shape its editor', () => {
    expect(siteDataEditorKind(prop('heading', 'text'))).toBe('text');
    expect(siteDataEditorKind(prop('markdown', 'content'))).toBe('longText');
    expect(siteDataEditorKind(prop('description', 'text'))).toBe('longText');
    expect(siteDataEditorKind(prop('list', 'items'))).toBe('stringList');
    expect(siteDataEditorKind(prop('chart', 'labels'))).toBe('stringList');
    expect(siteDataEditorKind(prop('steps', 'steps'))).toBe('stringList');
    expect(siteDataEditorKind(prop('progress-bar', 'progress'))).toBe('numberGroup');
    expect(siteDataEditorKind(prop('heading', 'level'))).toBe('number');
    expect(siteDataEditorKind(prop('badge', 'tone'))).toBe('enum');
    expect(siteDataEditorKind(prop('list', 'ordered'))).toBe('boolean');
  });

  it('3.4(e) edits every other structured value as JSON', () => {
    for (const [type, name] of [
      ['table', 'rows'],
      ['chart', 'series'],
      ['timeline', 'events'],
      ['link-list', 'links'],
      ['checklist', 'items'],
      ['key-value', 'items'],
    ] as const) {
      expect(siteDataEditorKind(prop(type, name))).toBe('json');
    }
  });

  it('3.4(d) keeps a string-or-number value a number when it was one and still reads as one', () => {
    expect(siteTextValue(prop('stat-tile', 'value'), '12', 3)).toBe(12);
    expect(siteTextValue(prop('stat-tile', 'value'), '1.8M', 3)).toBe('1.8M');
    expect(siteTextValue(prop('stat-tile', 'value'), '12', '3')).toBe('12');
    expect(siteTextValue(prop('heading', 'text'), '12', 3)).toBe('12');
    expect(siteTextValue(prop('heading', 'text'), '', 'x')).toBeUndefined();
  });
});

describe('siteKeyValueWith', () => {
  it('3.4(b) replaces the whole value when the pointer is the key', () => {
    expect(siteKeyValueWith({ old: 1 }, '/progress', { done: 2, total: 5 })).toEqual({ done: 2, total: 5 });
  });

  it('3.4(b) sets a deeper pointer inside the key value, keeping its siblings and the original', () => {
    const held = { phase: 'running', step: 3, stats: { done: 1, total: 9 } };
    expect(siteKeyValueWith(held, '/status/stats/done', 4)).toEqual({
      phase: 'running',
      step: 3,
      stats: { done: 4, total: 9 },
    });
    expect(held.stats.done).toBe(1);
  });

  it('3.4(b) makes the steps a deeper pointer needs when the key holds nothing yet', () => {
    expect(siteKeyValueWith(undefined, '/stats/done', 4)).toEqual({ done: 4 });
    expect(siteKeyValueWith(undefined, '/a/b/c', 'x')).toEqual({ b: { c: 'x' } });
  });

  it('3.4(b) walks an array by index and unescapes ~1 and ~0', () => {
    expect(siteKeyValueWith({ items: ['a', 'b'] }, '/k/items/1', 'B')).toEqual({ items: ['a', 'B'] });
    expect(siteKeyValueWith({}, '/k/a~1b~0c', 1)).toEqual({ 'a/b~c': 1 });
  });

  it('refuses a step into an array past its end, by `-` or by a name, or into a single value, and never makes it an object (phase6-review4)', () => {
    const held = { rows: ['a', 'b'] };
    expect(siteKeyValueWith(held, '/k/rows/2', 'c')).toEqual({ rows: ['a', 'b', 'c'] });
    expect(siteKeyValueWith(held, '/k/rows/5', 'v')).toBe(UNWRITABLE);
    expect(siteKeyValueWith(held, '/k/rows/100000000', 'v')).toBe(UNWRITABLE);
    expect(siteKeyValueWith(held, '/k/rows/-', 'c')).toBe(UNWRITABLE);
    expect(siteKeyValueWith(held, '/k/rows/name', 'v')).toBe(UNWRITABLE);
    expect(siteKeyValueWith({ rows: [{ list: [] }] }, '/k/rows/0/list/3', 'v')).toBe(UNWRITABLE);
    // A step into a string, number or boolean is refused too; a null or missing one is made an object.
    expect(siteKeyValueWith({ status: 'running' }, '/k/status/phase', 'done')).toBe(UNWRITABLE);
    expect(siteKeyValueWith(3, '/k/n', 1)).toBe(UNWRITABLE);
    expect(siteKeyValueWith({ ok: true }, '/k/ok/x', 1)).toBe(UNWRITABLE);
    expect(siteKeyValueWith({ status: null }, '/k/status/phase', 'done')).toEqual({ status: { phase: 'done' } });
    // A missing step is still made an object.
    expect(siteKeyValueWith({ rows: [{ n: 1 }] }, '/k/rows/0/list/3', 'v')).toEqual({ rows: [{ n: 1, list: { 3: 'v' } }] });
    expect(held).toEqual({ rows: ['a', 'b'] });
  });
});

describe('siteContentWrites', () => {
  const doc = page({
    'badge-1': { type: 'badge', props: { text: { $data: '/status/phase' }, tone: { $data: '/status/tone' } } },
    'md-1': { type: 'markdown', props: { content: { $data: '/notes' } } },
    'heading-1': { type: 'heading', props: { text: 'Overview', level: 2 } },
  });
  const rows = siteContentRows(doc);
  const row = (id: string) => rows.find((r) => r.id === id)!;
  const data = { status: { phase: 'running', tone: 'info', step: 3 }, notes: '# Old' };

  it('3.4(b) puts a key once with every changed binding set inside it, and leaves the layout alone', () => {
    const writes = siteContentWrites(
      doc,
      row('badge-1'),
      new Map<string, unknown>([
        ['text', 'done'],
        ['tone', 'success'],
      ]),
      data,
    );
    expect(writes.puts).toEqual([{ key: 'status', value: { phase: 'done', tone: 'success', step: 3 } }]);
    expect(writes.document).toBeNull();
  });

  it('lists a bound prop it cannot write and puts nothing for it (phase6-review4)', () => {
    const writes = siteContentWrites(doc, row('badge-1'), new Map([['text', 'done']]), {
      ...data,
      status: ['running'],
    });
    expect(writes.unwritable).toEqual(['text']);
    expect(writes.puts).toEqual([]);
  });

  it('3.4(b) puts a Markdown text bound to a whole key with the markdown format', () => {
    const writes = siteContentWrites(doc, row('md-1'), new Map([['content', '# New']]), data);
    expect(writes.puts).toEqual([{ key: 'notes', value: '# New', format: 'markdown' }]);
  });

  it('3.4(c) sets an unbound prop in the layout, with starters filled, and puts no key', () => {
    const writes = siteContentWrites(doc, row('heading-1'), new Map([['text', 'Summary']]), data);
    expect(writes.puts).toEqual([]);
    expect(writes.document!.elements['heading-1']).toEqual({ type: 'heading', props: { text: 'Summary', level: 2 } });
    expect(doc.elements['heading-1']!.props.text).toBe('Overview');
  });

  it('3.4(c) fills a required prop emptied in the layout with its starter, as the Settings save does', () => {
    const writes = siteContentWrites(doc, row('heading-1'), new Map([['text', undefined]]), data);
    expect(typeof writes.document!.elements['heading-1']!.props.text).toBe('string');
    expect(writes.document!.elements['heading-1']!.props.text).not.toBe('');
  });
});

describe('unreadSiteDataKeys', () => {
  it('3.4(h) lists the keys held that no element reads', () => {
    const doc = page({ 'badge-1': { type: 'badge', props: { text: { $data: '/status/phase' } } } });
    expect(unreadSiteDataKeys(doc, ['status', 'extra'])).toEqual(['extra']);
  });

  it('3.4(h) lists every key while the page is not known yet', () => {
    expect(unreadSiteDataKeys(null, ['status', 'extra'])).toEqual(['status', 'extra']);
  });
});

describe('the value check', () => {
  it("3.4(e) refuses text that isn't JSON", () => {
    expect(parseSiteJson('{')).toEqual({ ok: false, fault: NOT_JSON });
    expect(NOT_JSON).toBe("This isn't valid JSON.");
    expect(parseSiteJson('[1]')).toEqual({ ok: true, value: [1] });
  });

  it("3.4(e) refuses a value that doesn't fit the element, in a sentence naming it", () => {
    expect(siteValueFault('Table', prop('table', 'rows'), { a: 1 })).toBe(
      "This doesn't fit a Table: rows must be a list.",
    );
    expect(siteValueFault('Checklist', prop('checklist', 'items'), [{ text: 'Build', status: 'maybe' }])).toBe(
      `This doesn't fit a Checklist: "status" of item 1 of items must be one of done, active, failed, pending or skipped.`,
    );
    expect(siteValueFault('Checklist', prop('checklist', 'items'), [{ status: 'done' }])).toBe(
      `This doesn't fit a Checklist: item 1 of items needs "text".`,
    );
    expect(siteValueFault('Progress bar', prop('progress-bar', 'progress'), { done: 1 })).toBe(
      `This doesn't fit a Progress bar: progress needs "total".`,
    );
    expect(siteValueFault('Link list', prop('link-list', 'links'), [{ label: 'Docs', url: 'https://x', extra: 1 }])).toBe(
      `This doesn't fit a Link list: item 1 of links can't have "extra".`,
    );
    expect(siteValueFault('Alert', prop('alert', 'text'), '')).toBe("This doesn't fit an Alert: text can't be empty.");
  });

  it('3.4(e) passes a value that fits', () => {
    expect(siteValueFault('Table', prop('table', 'rows'), [{ name: 'a', n: 1, ok: true, gone: null }])).toBeNull();
    expect(siteValueFault('Progress bar', prop('progress-bar', 'progress'), { done: 1, total: 4 })).toBeNull();
    expect(siteValueFault('Key/value', prop('key-value', 'items'), { a: 1 })).toBeNull();
    expect(siteValueFault('Key/value', prop('key-value', 'items'), [{ label: 'a', value: 1 }])).toBeNull();
    expect(siteValueFault('Stat tile', prop('stat-tile', 'value'), 12)).toBeNull();
  });
});
