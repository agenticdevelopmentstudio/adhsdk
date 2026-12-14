import { describe, expect, it } from 'vitest';
import { siteCatalog, siteTemplates, type SiteDocument } from '@adh-sdk/site-renderer';
import {
  addSiteElement,
  canAddSiteElement,
  cloneSiteDocument,
  emptySiteDocument,
  moveSiteElement,
  newSiteElementId,
  removeSiteElement,
  setSiteElementProp,
  shiftSiteElement,
  siteElementAtPointer,
  siteElementDataKey,
  siteElementRows,
  withSiteStarters,
} from '../site-document-edit';

const RULES = siteCatalog.rules;

/** A document and a frozen deep copy, to prove an edit left its input alone. */
function snapshot(doc: SiteDocument): string {
  return JSON.stringify(doc);
}

function template(key: string): SiteDocument {
  const found = siteTemplates.find((t) => t.key === key);
  if (!found) throw new Error(`no template ${key}`);
  return found.document;
}

/** title, a card holding a badge and a section, the section holding a stat tile; then a footer. */
function nested(): SiteDocument {
  return {
    schemaVersion: 1,
    root: ['title', 'card', 'footer'],
    elements: {
      title: { type: 'title', props: { text: 'Hello' } },
      card: { type: 'card', props: {}, children: ['badge', 'section'] },
      badge: { type: 'badge', props: { text: { $data: '/state' } } },
      section: { type: 'section', props: {}, children: ['tile'] },
      tile: { type: 'stat-tile', props: { label: 'Tokens', value: { $data: '/stats/tokens' } } },
      footer: { type: 'footer', props: { text: 'Bye' } },
    },
  };
}

/** A chain of `levels` sections, each inside the one before: s1 > s2 > … */
function chain(levels: number): SiteDocument {
  const doc: SiteDocument = { schemaVersion: 1, root: ['s1'], elements: {} };
  for (let i = 1; i <= levels; i += 1) {
    doc.elements[`s${i}`] = { type: 'section', props: {}, children: i < levels ? [`s${i + 1}`] : [] };
  }
  return doc;
}

describe('emptySiteDocument and cloneSiteDocument', () => {
  it('makes an empty page', () => {
    expect(emptySiteDocument()).toEqual({ schemaVersion: 1, root: [], elements: {} });
    expect(emptySiteDocument()).not.toBe(emptySiteDocument());
  });

  it('clones deeply', () => {
    const doc = nested();
    const copy = cloneSiteDocument(doc);
    expect(copy).toEqual(doc);
    expect(copy.elements.card?.children).not.toBe(doc.elements.card?.children);
    expect(copy.elements.badge?.props.text).not.toBe(doc.elements.badge?.props.text);
  });
});

describe('newSiteElementId', () => {
  it('takes the first unused number', () => {
    expect(newSiteElementId(emptySiteDocument(), 'title')).toBe('title-1');
    const doc: SiteDocument = {
      schemaVersion: 1,
      root: ['title-1', 'title-3'],
      elements: { 'title-1': { type: 'title', props: {} }, 'title-3': { type: 'title', props: {} } },
    };
    expect(newSiteElementId(doc, 'title')).toBe('title-2');
    expect(newSiteElementId(doc, 'file-link')).toBe('file-link-1');
  });
});

describe('addSiteElement', () => {
  it('adds at the end of the page with the catalog defaults, leaving the input alone', () => {
    const doc = nested();
    const before = snapshot(doc);
    const { document, id } = addSiteElement(doc, 'log-stream', null);
    expect(id).toBe('log-stream-1');
    expect(document.root).toEqual(['title', 'card', 'footer', 'log-stream-1']);
    expect(document.elements['log-stream-1']).toEqual({
      type: 'log-stream',
      props: { stream: 'main', numbered: true, timestamps: true, maxLines: 500 },
    });
    expect(snapshot(doc)).toBe(before);
  });

  it('skips props whose default is null', () => {
    const { document, id } = addSiteElement(emptySiteDocument(), 'title', null);
    expect(document.elements[id as string]).toEqual({ type: 'title', props: {} });
  });

  it('gives a container the starter children its min asks for: columns two descriptions', () => {
    const { document, id } = addSiteElement(emptySiteDocument(), 'columns', null);
    expect(document.elements[id as string]).toEqual({
      type: 'columns',
      props: { split: 'equal' },
      children: ['description-1', 'description-2'],
    });
    expect(document.root).toEqual([id]);
    expect(document.elements['description-1']?.type).toBe('description');
    expect(document.elements['description-2']?.type).toBe('description');
  });

  it('gives a container that needs no children none: a card starts empty', () => {
    const { document, id } = addSiteElement(emptySiteDocument(), 'card', null);
    expect(document.elements[id as string]?.children).toEqual([]);
  });

  it('adds into a container', () => {
    const doc = nested();
    const before = snapshot(doc);
    const { document, id } = addSiteElement(doc, 'badge', 'section');
    expect(id).toBe('badge-1');
    expect(document.elements.section?.children).toEqual(['tile', 'badge-1']);
    expect(document.root).toEqual(doc.root);
    expect(snapshot(doc)).toBe(before);
  });

  it('refuses, returning the same document and no id', () => {
    const doc = nested();
    expect(addSiteElement(doc, 'badge', 'title')).toEqual({ document: doc, id: null });
    expect(addSiteElement(doc, 'badge', 'title').document).toBe(doc);
    expect(addSiteElement(doc, 'no-such-type', null).id).toBeNull();
  });

  it('never shares the catalog snapshot', () => {
    const doc = template('custom');
    const before = snapshot(doc);
    addSiteElement(doc, 'title', null);
    expect(snapshot(doc)).toBe(before);
    expect(doc.root).toEqual([]);
  });
});

describe('canAddSiteElement', () => {
  it('accepts a known type at the top level and in a container', () => {
    const doc = nested();
    expect(canAddSiteElement(doc, 'title', null)).toBe(true);
    expect(canAddSiteElement(doc, 'title', 'card')).toBe(true);
  });

  it('refuses an unknown type, a missing parent and a parent that is not a container', () => {
    const doc = nested();
    expect(canAddSiteElement(doc, 'no-such-type', null)).toBe(false);
    expect(canAddSiteElement(doc, 'title', 'missing')).toBe(false);
    expect(canAddSiteElement(doc, 'title', 'footer')).toBe(false);
  });

  it("follows a container's only", () => {
    const doc: SiteDocument = {
      schemaVersion: 1,
      root: ['acc'],
      elements: { acc: { type: 'accordion', props: {}, children: [] } },
    };
    expect(canAddSiteElement(doc, 'section', 'acc')).toBe(true);
    expect(canAddSiteElement(doc, 'title', 'acc')).toBe(false);
  });

  it("stops at a container's max", () => {
    const doc: SiteDocument = {
      schemaVersion: 1,
      root: ['cols'],
      elements: {
        cols: { type: 'columns', props: {}, children: ['a', 'b', 'c', 'd'] },
        a: { type: 'badge', props: {} },
        b: { type: 'badge', props: {} },
        c: { type: 'badge', props: {} },
        d: { type: 'badge', props: {} },
      },
    };
    expect(canAddSiteElement(doc, 'badge', 'cols')).toBe(false);
  });

  it('stops at maxRoot', () => {
    const doc: SiteDocument = { schemaVersion: 1, root: [], elements: {} };
    for (let i = 0; i < RULES.maxRoot; i += 1) {
      doc.root.push(`t${i}`);
      doc.elements[`t${i}`] = { type: 'title', props: {} };
    }
    expect(canAddSiteElement(doc, 'title', null)).toBe(false);
  });

  it('stops at maxElements', () => {
    const doc: SiteDocument = {
      schemaVersion: 1,
      root: ['box'],
      elements: { box: { type: 'section', props: {}, children: [] } },
    };
    for (let i = 1; i < RULES.maxElements; i += 1) doc.elements[`t${i}`] = { type: 'title', props: {} };
    expect(Object.keys(doc.elements)).toHaveLength(RULES.maxElements);
    expect(canAddSiteElement(doc, 'title', null)).toBe(false);
  });

  it('stops a container past maxDepth, but not a leaf', () => {
    const doc = chain(RULES.maxDepth);
    const deepest = `s${RULES.maxDepth}`;
    expect(canAddSiteElement(doc, 'section', deepest)).toBe(false);
    expect(canAddSiteElement(doc, 'title', deepest)).toBe(true);
    expect(canAddSiteElement(doc, 'section', `s${RULES.maxDepth - 1}`)).toBe(true);
  });
});

describe('moveSiteElement', () => {
  it('reorders within a list, leaving the input alone', () => {
    const doc = nested();
    const before = snapshot(doc);
    expect(moveSiteElement(doc, 'footer', null, 0).root).toEqual(['footer', 'title', 'card']);
    expect(moveSiteElement(doc, 'title', null, 2).root).toEqual(['card', 'footer', 'title']);
    expect(snapshot(doc)).toBe(before);
  });

  it('clamps the index to the list', () => {
    const doc = nested();
    expect(moveSiteElement(doc, 'title', null, 99).root).toEqual(['card', 'footer', 'title']);
    expect(moveSiteElement(doc, 'footer', null, -5).root).toEqual(['footer', 'title', 'card']);
  });

  it('moves into a container and out to the top level', () => {
    const doc = nested();
    const into = moveSiteElement(doc, 'title', 'section', 0);
    expect(into.root).toEqual(['card', 'footer']);
    expect(into.elements.section?.children).toEqual(['title', 'tile']);
    const out = moveSiteElement(doc, 'tile', null, 1);
    expect(out.elements.section?.children).toEqual([]);
    expect(out.root).toEqual(['title', 'tile', 'card', 'footer']);
  });

  it('refuses a move into itself or a descendant', () => {
    const doc = nested();
    expect(moveSiteElement(doc, 'card', 'card', 0)).toBe(doc);
    expect(moveSiteElement(doc, 'card', 'section', 0)).toBe(doc);
  });

  it("refuses a move the target's rule refuses", () => {
    const doc: SiteDocument = {
      schemaVersion: 1,
      root: ['acc', 'title'],
      elements: {
        acc: { type: 'accordion', props: {}, children: [] },
        title: { type: 'title', props: { text: 'x' } },
      },
    };
    expect(moveSiteElement(doc, 'title', 'acc', 0)).toBe(doc);
    expect(moveSiteElement(doc, 'title', 'missing', 0)).toBe(doc);
  });

  it('refuses a move into an element that is not a container, or of an unknown element', () => {
    const doc = nested();
    expect(moveSiteElement(doc, 'badge', 'footer', 0)).toBe(doc);
    expect(moveSiteElement(doc, 'missing', null, 0)).toBe(doc);
  });

  it('refuses a move that nests containers past maxDepth', () => {
    const doc = chain(RULES.maxDepth - 1);
    doc.root.push('box');
    doc.elements.box = { type: 'card', props: {}, children: ['inner'] };
    doc.elements.inner = { type: 'section', props: {}, children: [] };
    // box (2 levels) under s(maxDepth - 1) would put inner at maxDepth + 1.
    expect(moveSiteElement(doc, 'box', `s${RULES.maxDepth - 1}`, 0)).toBe(doc);
    // One level higher fits.
    expect(moveSiteElement(doc, 'box', `s${RULES.maxDepth - 2}`, 0)).not.toBe(doc);
  });
});

describe('shiftSiteElement', () => {
  it('moves up and down among siblings, leaving the input alone', () => {
    const doc = nested();
    const before = snapshot(doc);
    expect(shiftSiteElement(doc, 'card', -1).root).toEqual(['card', 'title', 'footer']);
    expect(shiftSiteElement(doc, 'card', 1).root).toEqual(['title', 'footer', 'card']);
    expect(shiftSiteElement(doc, 'section', -1).elements.card?.children).toEqual(['section', 'badge']);
    expect(snapshot(doc)).toBe(before);
  });

  it('refuses at either end and for an unknown element', () => {
    const doc = nested();
    expect(shiftSiteElement(doc, 'title', -1)).toBe(doc);
    expect(shiftSiteElement(doc, 'footer', 1)).toBe(doc);
    expect(shiftSiteElement(doc, 'tile', 1)).toBe(doc);
    expect(shiftSiteElement(doc, 'missing', 1)).toBe(doc);
  });
});

describe('removeSiteElement', () => {
  it('removes the element and every descendant, leaving the input alone', () => {
    const doc = nested();
    const before = snapshot(doc);
    const next = removeSiteElement(doc, 'card');
    expect(next.root).toEqual(['title', 'footer']);
    expect(Object.keys(next.elements).sort()).toEqual(['footer', 'title']);
    expect(snapshot(doc)).toBe(before);
  });

  it('removes a child from its container', () => {
    const next = removeSiteElement(nested(), 'tile');
    expect(next.elements.section?.children).toEqual([]);
    expect(next.elements.tile).toBeUndefined();
  });

  it('gives the same document for an unknown id', () => {
    const doc = nested();
    expect(removeSiteElement(doc, 'missing')).toBe(doc);
  });
});

describe('setSiteElementProp', () => {
  it('sets and deletes a prop, leaving the input alone', () => {
    const doc = nested();
    const before = snapshot(doc);
    const set = setSiteElementProp(doc, 'title', 'text', 'Changed');
    expect(set.elements.title?.props).toEqual({ text: 'Changed' });
    const bound = setSiteElementProp(doc, 'title', 'text', { $data: '/title' });
    expect(bound.elements.title?.props.text).toEqual({ $data: '/title' });
    const deleted = setSiteElementProp(doc, 'title', 'text', undefined);
    expect(deleted.elements.title?.props).toEqual({});
    expect(Object.hasOwn(deleted.elements.title?.props ?? {}, 'text')).toBe(false);
    expect(snapshot(doc)).toBe(before);
  });

  it('gives the same document for an unknown id', () => {
    const doc = nested();
    expect(setSiteElementProp(doc, 'missing', 'text', 'x')).toBe(doc);
  });
});

describe('siteElementRows', () => {
  it('lists the tree in page order with depth, parent, index and siblings', () => {
    expect(siteElementRows(nested())).toEqual([
      { id: 'title', type: 'title', depth: 0, parentId: null, index: 0, siblings: 3 },
      { id: 'card', type: 'card', depth: 0, parentId: null, index: 1, siblings: 3 },
      { id: 'badge', type: 'badge', depth: 1, parentId: 'card', index: 0, siblings: 2 },
      { id: 'section', type: 'section', depth: 1, parentId: 'card', index: 1, siblings: 2 },
      { id: 'tile', type: 'stat-tile', depth: 2, parentId: 'section', index: 0, siblings: 1 },
      { id: 'footer', type: 'footer', depth: 0, parentId: null, index: 2, siblings: 3 },
    ]);
  });

  it('lists a nested template', () => {
    const rows = siteElementRows(template('run-monitor'));
    expect(rows.map((r) => r.id)).toEqual([
      'title',
      'subtitle',
      'status',
      'progress',
      'stats',
      'tokens',
      'cost',
      'failed',
      'eta',
      'phases',
      'log',
      'footer',
    ]);
    const tokens = rows.find((r) => r.id === 'tokens');
    expect(tokens).toEqual({ id: 'tokens', type: 'stat-tile', depth: 1, parentId: 'stats', index: 0, siblings: 4 });
    expect(rows.find((r) => r.id === 'log')?.depth).toBe(0);
  });

  it('skips a missing id and an id met twice', () => {
    const doc: SiteDocument = {
      schemaVersion: 1,
      root: ['a', 'missing', 'a'],
      elements: { a: { type: 'title', props: {} } },
    };
    expect(siteElementRows(doc).map((r) => r.id)).toEqual(['a']);
  });
});

describe('siteElementDataKey', () => {
  it("names the first binding's pointer", () => {
    const doc = nested();
    expect(siteElementDataKey(doc.elements.badge!)).toBe('/state');
    expect(siteElementDataKey(doc.elements.tile!)).toBe('/stats/tokens');
  });

  it('names a log stream by its stream', () => {
    expect(siteElementDataKey({ type: 'log-stream', props: { stream: 'main' } })).toBe('log: main');
  });

  it('gives null for an element that reads nothing', () => {
    expect(siteElementDataKey(nested().elements.title!)).toBeNull();
  });

  it('names the pointer of a binding that keeps a literal beside it', () => {
    expect(
      siteElementDataKey({ type: 'description', props: { text: { $data: '/description', $literal: 'Hello' } } }),
    ).toBe('/description');
  });
});

describe('addSiteElement starters', () => {
  it('gives a description its starter text, so it saves as it is', () => {
    const { document, id } = addSiteElement(emptySiteDocument(), 'description', null);
    const text = document.elements[id as string]?.props.text;
    expect(typeof text).toBe('string');
    expect((text as string).length).toBeGreaterThan(0);
  });

  it('gives an accordion one starter section, titled', () => {
    const { document, id } = addSiteElement(emptySiteDocument(), 'accordion', null);
    const children = document.elements[id as string]?.children ?? [];
    expect(children).toHaveLength(1);
    const section = document.elements[children[0] as string];
    expect(section?.type).toBe('section');
    expect(section?.props.title).toBe('Section');
  });

  it('never shares a starter array between two elements', () => {
    let doc = addSiteElement(emptySiteDocument(), 'list', null).document;
    doc = addSiteElement(doc, 'list', null).document;
    expect(doc.elements['list-1']?.props.items).toEqual(doc.elements['list-2']?.props.items);
    expect(doc.elements['list-1']?.props.items).not.toBe(doc.elements['list-2']?.props.items);
  });

  it('counts the starter children against maxElements', () => {
    // maxElements - 2 elements: cards of up to 99 dividers each, under the root and child caps.
    const full: SiteDocument = { schemaVersion: 1, root: [], elements: {} };
    let left = RULES.maxElements - 2;
    for (let c = 1; left > 0; c += 1) {
      const card = { type: 'card', props: {}, children: [] as string[] };
      full.root.push(`card-${c}`);
      full.elements[`card-${c}`] = card;
      left -= 1;
      for (let i = 1; i < RULES.maxChildren && left > 0; i += 1, left -= 1) {
        card.children.push(`divider-${c}-${i}`);
        full.elements[`divider-${c}-${i}`] = { type: 'divider', props: {} };
      }
    }
    expect(Object.keys(full.elements)).toHaveLength(RULES.maxElements - 2);
    // Columns brings two children: three elements where only two fit.
    expect(canAddSiteElement(full, 'columns', null)).toBe(false);
    expect(canAddSiteElement(full, 'divider', null)).toBe(true);
  });
});

describe('withSiteStarters', () => {
  it('fills an absent required prop with its starter', () => {
    const doc: SiteDocument = {
      schemaVersion: 1,
      root: ['description-1'],
      elements: { 'description-1': { type: 'description', props: {} } },
    };
    const filled = withSiteStarters(doc);
    expect(filled).not.toBe(doc);
    expect(typeof filled.elements['description-1']?.props.text).toBe('string');
    expect(doc.elements['description-1']?.props).toEqual({});
  });

  it('leaves an absent optional prop absent', () => {
    const doc: SiteDocument = {
      schemaVersion: 1,
      root: ['callout-1'],
      elements: { 'callout-1': { type: 'callout', props: { text: 'Note' } } },
    };
    expect(withSiteStarters(doc)).toBe(doc);
  });

  it('keeps a binding as it is, literal or none', () => {
    const doc: SiteDocument = {
      schemaVersion: 1,
      root: ['description-1'],
      elements: { 'description-1': { type: 'description', props: { text: { $data: '/description' } } } },
    };
    expect(withSiteStarters(doc)).toBe(doc);
  });

  it('gives back the same document when nothing is missing', () => {
    const { document } = addSiteElement(emptySiteDocument(), 'table', null);
    expect(withSiteStarters(document)).toBe(document);
  });
});

describe('siteElementAtPointer', () => {
  it('finds the element a pointer lands in', () => {
    const doc = nested();
    expect(siteElementAtPointer(doc, '/elements/tile/props/value')).toBe('tile');
    expect(siteElementAtPointer(doc, '/elements/card/children/1')).toBe('card');
    expect(siteElementAtPointer(doc, '/elements/card')).toBe('card');
    expect(siteElementAtPointer(doc, '/root/2')).toBe('footer');
  });

  it('unescapes the id token', () => {
    const doc: SiteDocument = { schemaVersion: 1, root: [], elements: { 'a/b': { type: 'title', props: {} } } };
    expect(siteElementAtPointer(doc, '/elements/a~1b/props')).toBe('a/b');
  });

  it('gives null for a pointer that names no element', () => {
    const doc = nested();
    expect(siteElementAtPointer(doc, '')).toBeNull();
    expect(siteElementAtPointer(doc, '/root')).toBeNull();
    expect(siteElementAtPointer(doc, '/root/9')).toBeNull();
    expect(siteElementAtPointer(doc, '/elements/missing/props')).toBeNull();
    expect(siteElementAtPointer(doc, '/schemaVersion')).toBeNull();
  });
});
