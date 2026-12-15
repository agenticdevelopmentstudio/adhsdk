// site-file-placement (adh-sites-ux-fixes 4.3, 4.4, 4.5): which File lists, File links and Images
// show a file, how each is named, the Edit dialog's rows for one file or a batch, and the choice
// applied to a document, with a no-op returning the very document it was given.
import { describe, expect, it } from 'vitest';
import type { SiteDocument } from '@adh-sdk/site-renderer';
import {
  applySitePlacement,
  hasSiteFileElements,
  NEW_FILE_LIST_ROW,
  newFileListRow,
  shownIn,
  siteFileElements,
  siteFileNameOf,
  siteFilePath,
  sitePlacementRows,
} from '../site-file-placement';

const BRIEF = '/files/narratives-brief.pdf';
const DIAGRAM = '/files/run-diagram.png';
const LOGO = '/files/logo.png';

/** A heading, a File list titled Downloads holding the brief, a File link to it, and an Image of the diagram. */
const PAGE: SiteDocument = {
  schemaVersion: 1,
  root: ['heading-1', 'file-list-1', 'file-link-1', 'image-1'],
  elements: {
    'heading-1': { type: 'heading', props: { text: 'Run' } },
    'file-list-1': { type: 'file-list', props: { title: 'Downloads', files: [BRIEF] } },
    'file-link-1': { type: 'file-link', props: { file: BRIEF } },
    'image-1': { type: 'image', props: { src: DIAGRAM, alt: 'Run' } },
  },
};

const PLAIN: SiteDocument = {
  schemaVersion: 1,
  root: ['heading-1'],
  elements: { 'heading-1': { type: 'heading', props: { text: 'Run' } } },
};

const rowFor = (rows: ReturnType<typeof sitePlacementRows>, id: string) => rows.find((row) => row.id === id)!;

describe('siteFilePath / siteFileNameOf', () => {
  it('4.1.11 keeps a name exactly as it is', () => {
    const name = 'Screenshot 2026-05-18 at 3.49.36 PM ?#%& é 🎉.png';
    expect(siteFilePath(name)).toBe(`/files/${name}`);
    expect(siteFileNameOf(siteFilePath(name))).toBe(name);
    expect(siteFilePath('.env.example')).toBe('/files/.env.example');
  });
});

describe('siteFileElements / shownIn', () => {
  it('4.3.2 4.3.3 4.3.6 names each File list and File link that shows a file, in drawing order', () => {
    expect(shownIn(PAGE, BRIEF).map((e) => e.name)).toEqual(['Downloads', 'File link']);
  });

  it('4.3.4 names an Image that shows a file', () => {
    expect(shownIn(PAGE, DIAGRAM).map((e) => e.name)).toEqual(['Image']);
  });

  it('4.3.7 names nothing for a file no element shows', () => {
    expect(shownIn(PAGE, LOGO)).toEqual([]);
  });

  it('4.3.5 numbers elements that would read the same', () => {
    const doc: SiteDocument = {
      schemaVersion: 1,
      root: ['a', 'b', 'c'],
      elements: {
        a: { type: 'file-list', props: { files: [DIAGRAM] } },
        b: { type: 'file-list', props: { files: [DIAGRAM] } },
        c: { type: 'file-list', props: { title: 'Downloads', files: [DIAGRAM] } },
      },
    };
    expect(shownIn(doc, DIAGRAM).map((e) => e.name)).toEqual(['File list 1', 'File list 2', 'Downloads']);
  });

  it('counts no file reached only through a data binding', () => {
    const doc: SiteDocument = {
      schemaVersion: 1,
      root: ['a', 'b', 'c'],
      elements: {
        a: { type: 'file-list', props: { files: { $data: '/files' } } },
        b: { type: 'file-link', props: { file: { $data: '/brief' } } },
        c: { type: 'image', props: { src: { $data: '/diagram' }, alt: 'x' } },
      },
    };
    expect(shownIn(doc, BRIEF)).toEqual([]);
    expect(siteFileElements(doc).map((e) => e.shows)).toEqual([[], [], []]);
  });

  it('finds an element inside a container', () => {
    const doc: SiteDocument = {
      schemaVersion: 1,
      root: ['section-1'],
      elements: {
        'section-1': { type: 'section', props: { title: 'S' }, children: ['image-1'] },
        'image-1': { type: 'image', props: { src: DIAGRAM, alt: 'x' } },
      },
    };
    expect(shownIn(doc, DIAGRAM).map((e) => e.id)).toEqual(['image-1']);
  });

  it('compares references as exact strings', () => {
    const odd = '/files/a b?#%&.png';
    const doc: SiteDocument = {
      schemaVersion: 1,
      root: ['image-1'],
      elements: { 'image-1': { type: 'image', props: { src: odd, alt: 'x' } } },
    };
    expect(shownIn(doc, odd)).toHaveLength(1);
    expect(shownIn(doc, '/files/a%20b%3F%23%25%26.png')).toHaveLength(0);
  });

  it('4.4.18 tells a page with no File list, File link or Image', () => {
    expect(hasSiteFileElements(PLAIN)).toBe(false);
    expect(hasSiteFileElements(PAGE)).toBe(true);
  });
});

describe('sitePlacementRows', () => {
  it('4.4.1 4.4.4 4.4.8 4.4.13 4.4.14 offers each kind for a single image, checked as it is now', () => {
    const rows = sitePlacementRows(PAGE, [DIAGRAM], true);
    expect(rows.map((r) => [r.id, r.label, r.checked])).toEqual([
      ['file-list-1', 'Downloads', false],
      ['file-link-1', 'File link', false],
      ['image-1', 'Image', true],
    ]);
    expect(rowFor(rows, 'file-list-1').detail).toBe('File list');
  });

  it('4.4.9 offers no Image row for a file that is not an image', () => {
    expect(sitePlacementRows(PAGE, [BRIEF], false).map((r) => r.id)).toEqual(['file-list-1', 'file-link-1']);
  });

  it('4.4.7 4.4.12 says what a File link or Image showing another file will replace', () => {
    const rows = sitePlacementRows(PAGE, [LOGO], true);
    expect(rowFor(rows, 'file-link-1').note).toBe('Links narratives-brief.pdf now; checking this replaces it.');
    expect(rowFor(rows, 'image-1').note).toBe('Shows run-diagram.png now; checking this replaces it.');
    expect(rowFor(rows, 'file-list-1').note).toBeUndefined();
    expect(rowFor(sitePlacementRows(PAGE, [DIAGRAM], true), 'image-1').note).toBeUndefined();
  });

  it('4.5.10 4.5.11 4.5.12 offers only File list rows for a batch, checked when it holds every file', () => {
    const rows = sitePlacementRows(PAGE, [BRIEF, LOGO], true);
    expect(rows.map((r) => [r.id, r.checked])).toEqual([['file-list-1', false]]);
    const both: SiteDocument = {
      ...PAGE,
      elements: { ...PAGE.elements, 'file-list-1': { type: 'file-list', props: { files: [BRIEF, LOGO] } } },
    };
    expect(sitePlacementRows(both, [BRIEF, LOGO], true)[0]!.checked).toBe(true);
  });

  it('offers no File link or Image row whose prop is bound to data', () => {
    const bound: SiteDocument = {
      ...PAGE,
      elements: {
        ...PAGE.elements,
        'file-link-1': { type: 'file-link', props: { file: { $data: '/brief' } } },
        'image-1': { type: 'image', props: { src: { $data: '/diagram' }, alt: 'Run' } },
      },
    };
    expect(sitePlacementRows(bound, [DIAGRAM], true).map((r) => r.id)).toEqual(['file-list-1']);
    const allBound: SiteDocument = {
      ...bound,
      elements: { ...bound.elements, 'file-list-1': { type: 'file-list', props: { files: { $data: '/files' } } } },
    };
    expect(sitePlacementRows(allBound, [DIAGRAM], true)).toEqual([]);
  });

  it('offers no File list row whose files are bound to data, so a page whose only File list is bound has no rows', () => {
    const boundList: SiteDocument = {
      schemaVersion: 1,
      root: ['heading-1', 'file-list-1'],
      elements: {
        'heading-1': { type: 'heading', props: { text: 'Run' } },
        'file-list-1': { type: 'file-list', props: { title: 'Downloads', files: { $data: '/files' } } },
      },
    };
    expect(sitePlacementRows(boundList, [DIAGRAM], true)).toEqual([]);
    expect(sitePlacementRows(boundList, [BRIEF, LOGO], true)).toEqual([]);
  });

  it('4.4.18 has no rows on a page with nothing that shows a file', () => {
    expect(sitePlacementRows(PLAIN, [DIAGRAM], true)).toEqual([]);
  });
});

describe('applySitePlacement', () => {
  const apply = (doc: SiteDocument, paths: string[], isImage: boolean, flip: string[]) => {
    const rows = sitePlacementRows(doc, paths, isImage);
    const checked = new Set(rows.filter((r) => r.checked !== flip.includes(r.id)).map((r) => r.id));
    return applySitePlacement(doc, paths, rows, checked);
  };

  it('4.4.2 checking a File list appends the file', () => {
    const next = apply(PAGE, [DIAGRAM], true, ['file-list-1']);
    expect(next.elements['file-list-1']!.props.files).toEqual([BRIEF, DIAGRAM]);
    expect(PAGE.elements['file-list-1']!.props.files).toEqual([BRIEF]);
  });

  it('4.4.3 unchecking a File list removes the file', () => {
    expect(apply(PAGE, [BRIEF], false, ['file-list-1']).elements['file-list-1']!.props.files).toEqual([]);
  });

  it('4.4.5 checking a File link links this file', () => {
    expect(apply(PAGE, [DIAGRAM], true, ['file-link-1']).elements['file-link-1']!.props.file).toBe(DIAGRAM);
  });

  it('4.4.6 unchecking a File link clears it', () => {
    const next = apply(PAGE, [BRIEF], false, ['file-link-1']);
    expect(Object.hasOwn(next.elements['file-link-1']!.props, 'file')).toBe(false);
  });

  it('4.4.10 checking an Image shows this file', () => {
    expect(apply(PAGE, [LOGO], true, ['image-1']).elements['image-1']!.props.src).toBe(LOGO);
  });

  it('4.4.11 unchecking an Image clears it, keeping its other props', () => {
    const next = apply(PAGE, [DIAGRAM], true, ['image-1']);
    expect(next.elements['image-1']!.props).toEqual({ alt: 'Run' });
  });

  it('4.4.24 4.5.6 returns the very same document when no box changed', () => {
    expect(apply(PAGE, [BRIEF], false, [])).toBe(PAGE);
    expect(apply(PAGE, [LOGO, DIAGRAM], true, [])).toBe(PAGE);
  });

  it('4.4.23 changes only the File list checked', () => {
    const doc: SiteDocument = {
      schemaVersion: 1,
      root: ['a', 'b'],
      elements: { a: { type: 'file-list', props: { files: [] } }, b: { type: 'file-list', props: { files: [] } } },
    };
    const next = apply(doc, [DIAGRAM], true, ['b']);
    expect(next.elements.a).toBe(doc.elements.a);
    expect(next.elements.b!.props.files).toEqual([DIAGRAM]);
  });

  it('4.5.10 a checked File list takes the whole batch, once each', () => {
    const next = apply(PAGE, [BRIEF, LOGO, DIAGRAM], true, ['file-list-1']);
    expect(next.elements['file-list-1']!.props.files).toEqual([BRIEF, LOGO, DIAGRAM]);
  });

  it('4.4.20 4.5.18 a checked new File list goes at the end of the top level holding the file(s)', () => {
    const rows = [newFileListRow()];
    const next = applySitePlacement(PLAIN, [DIAGRAM, LOGO], rows, new Set([NEW_FILE_LIST_ROW]));
    expect(next.root.slice(0, -1)).toEqual(PLAIN.root);
    const added = next.elements[next.root.at(-1)!]!;
    expect(added.type).toBe('file-list');
    expect(added.props.files).toEqual([DIAGRAM, LOGO]);
  });

  it('4.4.17 a new File list left unchecked adds nothing', () => {
    const rows = [newFileListRow()];
    expect(applySitePlacement(PLAIN, [DIAGRAM], rows, new Set())).toBe(PLAIN);
  });

  it('applies the choice to a newer read of the page, comparing with the boxes as they opened', () => {
    const rows = sitePlacementRows(PAGE, [LOGO], true);
    // Since the dialog opened, someone else added the logo to the list: checking it changes nothing more.
    const newer: SiteDocument = {
      ...PAGE,
      elements: { ...PAGE.elements, 'file-list-1': { type: 'file-list', props: { files: [BRIEF, LOGO] } } },
    };
    const next = applySitePlacement(newer, [LOGO], rows, new Set(['file-list-1']));
    expect(next).toBe(newer);
  });

  it('never overwrites a File link or Image bound to data in a newer read of the page', () => {
    const rows = sitePlacementRows(PAGE, [LOGO], true);
    const newer: SiteDocument = {
      ...PAGE,
      elements: {
        ...PAGE.elements,
        'file-link-1': { type: 'file-link', props: { file: { $data: '/brief' } } },
        'image-1': { type: 'image', props: { src: { $data: '/diagram' }, alt: 'Run' } },
      },
    };
    const next = applySitePlacement(newer, [LOGO], rows, new Set(['file-link-1', 'image-1']));
    expect(next).toBe(newer);
  });

  it('never rewrites a File list bound to data', () => {
    const rows = sitePlacementRows(PAGE, [LOGO], true);
    const newer: SiteDocument = {
      ...PAGE,
      elements: { ...PAGE.elements, 'file-list-1': { type: 'file-list', props: { files: { $data: '/files' } } } },
    };
    expect(applySitePlacement(newer, [LOGO], rows, new Set(['file-list-1']))).toBe(newer);
  });

  it('skips an element no longer on the page', () => {
    const rows = sitePlacementRows(PAGE, [LOGO], true);
    const next = applySitePlacement(PLAIN, [LOGO], rows, new Set(['image-1']));
    expect(next).toBe(PLAIN);
  });
});
