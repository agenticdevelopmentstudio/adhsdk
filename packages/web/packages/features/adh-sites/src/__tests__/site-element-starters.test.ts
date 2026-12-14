// Starter values (2.2): every kind in the catalog snapshot, freshly added, saves as it is. Each
// page is checked against the snapshot's own document schema (the JSON Schema the backend
// publishes) with ajv, plus the container rules the schema cannot say: a container's `min`,
// `max` and `only`. The loop walks the whole snapshot, so a kind added later without a starter
// for a required prop fails here.
import Ajv2020 from 'ajv/dist/2020';
import { describe, expect, it } from 'vitest';
import {
  catalogElement,
  propStarter,
  siteCatalog,
  starterChildTypes,
  type SiteDocument,
} from '@adh-sdk/site-renderer';

import starterPageFixture from '../__fixtures__/starter-page.json';
import {
  addSiteElement,
  emptySiteDocument,
  setSiteElementProp,
  starterSitePage,
  withSiteStarters,
} from '../site-document-edit';

const ajv = new Ajv2020({ strict: false, allErrors: true });
const validateSchema = ajv.compile(siteCatalog.documentSchema as object);

/** What keeps a document from saving: schema errors, then broken container rules. Empty when it saves. */
function problems(doc: SiteDocument): string[] {
  const found: string[] = [];
  if (!validateSchema(doc)) {
    for (const error of validateSchema.errors ?? []) found.push(`${error.instancePath} ${error.message ?? ''}`);
  }
  for (const [id, element] of Object.entries(doc.elements)) {
    const rule = catalogElement(element.type)?.container;
    if (!rule) continue;
    const children = element.children ?? [];
    if (children.length < rule.min) found.push(`${id}: ${children.length} children, needs at least ${rule.min}`);
    if (children.length > rule.max) found.push(`${id}: ${children.length} children, allows at most ${rule.max}`);
    for (const child of children) {
      const type = doc.elements[child]?.type;
      if (type === undefined) found.push(`${id}: child ${child} is not in the document`);
      else if (rule.only && !rule.only.includes(type)) found.push(`${id}: ${type} is not allowed here`);
    }
  }
  return found;
}

const KINDS = siteCatalog.elements.map((element) => element.type);

describe('every kind in the catalog snapshot, freshly added', () => {
  it('covers the whole snapshot', () => {
    expect(KINDS.length).toBe(siteCatalog.elements.length);
    expect(KINDS.length).toBeGreaterThan(0);
  });

  it.each(KINDS)('saves a page holding one %s with no edits (2.2.1)', (type) => {
    const { document, id } = addSiteElement(emptySiteDocument(), type, null);
    expect(id).not.toBeNull();
    expect(problems(document)).toEqual([]);
  });

  it('saves a page holding one element of every kind at once (2.2.2)', () => {
    let doc = emptySiteDocument();
    for (const type of KINDS) {
      const added = addSiteElement(doc, type, null);
      expect(added.id, type).not.toBeNull();
      doc = added.document;
    }
    expect(doc.root).toHaveLength(KINDS.length);
    expect(problems(doc)).toEqual([]);
  });

  it.each(KINDS)('gives every required prop of %s a starter (2.2.6, 2.2.15)', (type) => {
    for (const prop of catalogElement(type)?.props ?? []) {
      if (!prop.required) continue;
      expect(propStarter(type, prop.name), `${type}.${prop.name}`).not.toBeUndefined();
    }
  });

  it.each(KINDS.filter((type) => (catalogElement(type)?.container?.min ?? 0) > 0))(
    'starts %s with the fewest children its rule allows (2.2.9)',
    (type) => {
      const rule = catalogElement(type)!.container!;
      const { document, id } = addSiteElement(emptySiteDocument(), type, null);
      expect(document.elements[id as string]?.children).toHaveLength(rule.min);
      expect(starterChildTypes(type)).toHaveLength(rule.min);
      expect(problems(document)).toEqual([]);
    },
  );
});

// The one page both sides test (2.2(d)): `src/__fixtures__/starter-page.json`, written by
// `tools/build_starter_page.py` from `starterSitePage()`. adhbackend keeps a byte-for-byte copy at
// `src/adh/test/fixtures/site-starter-page/starter-page.json` and its validator.test.ts holds the
// backend validator accepting it. These cases keep the fixture from drifting from the code.
describe('the shared starter page fixture (2.2(d))', () => {
  it('is exactly the page the adhsdk builds from one fresh element of every kind', () => {
    expect(starterPageFixture).toEqual(starterSitePage());
  });

  it('holds one element of every kind in the catalog snapshot at the top level', () => {
    const fixture = starterPageFixture as SiteDocument;
    const topLevelTypes = fixture.root.map((id) => fixture.elements[id]?.type);
    expect(topLevelTypes).toEqual(KINDS);
  });

  it('saves as it is', () => {
    expect(problems(starterPageFixture as SiteDocument)).toEqual([]);
  });
});

describe('the starters a reader sees', () => {
  it('starts a description with short text the user can change (2.2.3)', () => {
    const { document, id } = addSiteElement(emptySiteDocument(), 'description', null);
    const text = document.elements[id as string]?.props.text;
    expect(typeof text).toBe('string');
    expect((text as string).trim().length).toBeGreaterThan(0);
    const changed = setSiteElementProp(document, id as string, 'text', 'My own words');
    expect(changed.elements[id as string]?.props.text).toBe('My own words');
    expect(problems(changed)).toEqual([]);
  });

  it('starts a heading with text the user can change (2.2.4)', () => {
    const { document, id } = addSiteElement(emptySiteDocument(), 'heading', null);
    expect(typeof document.elements[id as string]?.props.text).toBe('string');
    const changed = setSiteElementProp(document, id as string, 'text', 'Results');
    expect(problems(changed)).toEqual([]);
  });

  it('starts a list with at least one item the user can change (2.2.5)', () => {
    const { document, id } = addSiteElement(emptySiteDocument(), 'list', null);
    const items = document.elements[id as string]?.props.items;
    expect(Array.isArray(items)).toBe(true);
    expect((items as unknown[]).length).toBeGreaterThan(0);
    const changed = setSiteElementProp(document, id as string, 'items', ['Mine']);
    expect(problems(changed)).toEqual([]);
  });

  it('starts columns with two children (2.2.7)', () => {
    const { document, id } = addSiteElement(emptySiteDocument(), 'columns', null);
    expect(document.elements[id as string]?.children).toHaveLength(2);
    expect(problems(document)).toEqual([]);
  });

  it('starts an accordion with one section (2.2.8)', () => {
    const { document, id } = addSiteElement(emptySiteDocument(), 'accordion', null);
    const children = document.elements[id as string]?.children ?? [];
    expect(children).toHaveLength(1);
    expect(document.elements[children[0] as string]?.type).toBe('section');
    expect(problems(document)).toEqual([]);
  });

  it('saves a file link with no file chosen (2.2.10)', () => {
    const { document, id } = addSiteElement(emptySiteDocument(), 'file-link', null);
    expect(Object.hasOwn(document.elements[id as string]?.props ?? {}, 'file')).toBe(false);
    expect(problems(document)).toEqual([]);
  });

  it('saves an image with no file chosen (2.2.11)', () => {
    const { document, id } = addSiteElement(emptySiteDocument(), 'image', null);
    expect(Object.hasOwn(document.elements[id as string]?.props ?? {}, 'src')).toBe(false);
    expect(problems(document)).toEqual([]);
  });

  it('gives each element its own copy of a starter (2.2.17)', () => {
    let doc = addSiteElement(emptySiteDocument(), 'table', null).document;
    doc = addSiteElement(doc, 'table', null).document;
    expect(doc.elements['table-1']?.props.rows).toEqual(doc.elements['table-2']?.props.rows);
    expect(doc.elements['table-1']?.props.rows).not.toBe(doc.elements['table-2']?.props.rows);
  });
});

describe('a required prop the user emptied', () => {
  it.each(KINDS)('is filled with its starter on save, and %s saves (2.3.4, 2.3.5)', (type) => {
    const { document, id } = addSiteElement(emptySiteDocument(), type, null);
    let emptied = document;
    for (const prop of catalogElement(type)?.props ?? []) {
      if (prop.required) emptied = setSiteElementProp(emptied, id as string, prop.name, undefined);
    }
    expect(problems(withSiteStarters(emptied))).toEqual([]);
  });
});

describe('the validator still refuses a malformed element (2.2.16)', () => {
  it('rejects a description whose text is a number', () => {
    const doc: SiteDocument = {
      schemaVersion: 1,
      root: ['description-1'],
      elements: { 'description-1': { type: 'description', props: { text: 42 } } },
    };
    expect(problems(doc)).not.toEqual([]);
  });

  it('rejects columns with one child', () => {
    const doc: SiteDocument = {
      schemaVersion: 1,
      root: ['columns-1'],
      elements: {
        'columns-1': { type: 'columns', props: { split: 'equal' }, children: ['description-1'] },
        'description-1': { type: 'description', props: { text: 'Hi' } },
      },
    };
    expect(problems(doc)).not.toEqual([]);
  });
});
