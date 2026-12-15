// Which elements of a site's page show a file, and the edits that change it: the Files topic's
// `Shown in` column and its Edit dialog (adh-sites-ux-fixes 4.3, 4.4, 4.5), as pure functions over
// a site document. No React.
//
// Three kinds show a file: a File list (`file-list`, whose `files` is a list of `/files/<name>`
// paths), a File link (`file-link`, whose `file` is one path or URL) and an Image (`image`, whose
// `src` is one). A prop that holds a `{"$data": …}` binding is not counted: a file reached only
// through a data key is the data's, not the layout's. References compare as exact strings, so a
// name with spaces, `?#%&`, accents, emoji or a leading dot matches only itself.
//
// Every edit returns a new document and never changes its input; an edit that changes nothing
// returns the very document it was given, so a caller can tell a no-op by identity and not save.

import { elementName, isBinding } from '@adh-sdk/site-renderer';
import type { SiteDocument, SiteElement } from '@adh-sdk/site-renderer';
import { addSiteElement, setSiteElementProp, siteElementRows } from './site-document-edit';

/** The kinds of element that show a file, in the order the dialog lists them. */
export type SiteFileElementType = 'file-list' | 'file-link' | 'image';

/** The prop of each kind that holds what it shows. */
const FILE_PROP: Readonly<Record<SiteFileElementType, string>> = {
  'file-list': 'files',
  'file-link': 'file',
  image: 'src',
};

/** Each kind's name when the catalog snapshot does not name it (the catalog's own names). */
const FALLBACK_NAME: Readonly<Record<SiteFileElementType, string>> = {
  'file-list': 'File list',
  'file-link': 'File link',
  image: 'Image',
};

/** The id of the dialog's row for a File list that does not exist yet (`Add a file list`). */
export const NEW_FILE_LIST_ROW = 'new:file-list';

/** What the dialog says on a page with no File list, File link or Image. */
export const NO_FILE_ELEMENTS = 'This page has no file list, file link or image.';

/** The reference a site file is known by on the page: `/files/<name>`, the name exactly as it is. */
export function siteFilePath(name: string): string {
  return `/files/${name}`;
}

/** A file's name from its reference: the part after `/files/`, else the reference itself. */
export function siteFileNameOf(ref: string): string {
  return ref.startsWith('/files/') ? ref.slice('/files/'.length) : ref;
}

function isFileElementType(type: string): type is SiteFileElementType {
  return type === 'file-list' || type === 'file-link' || type === 'image';
}

/** One element of the page that can show a file. */
export interface SiteFileElement {
  id: string;
  type: SiteFileElementType;
  /** Its title when it has one, else its kind's name; numbered when several share a name. */
  name: string;
  /** Its kind's name: "File list", "File link", "Image". */
  kindName: string;
  /** Whether `name` is the element's own title rather than its kind's name. */
  titled: boolean;
  /** The literal references it shows, in its own order. A binding shows none. */
  shows: string[];
}

/** Whether the prop that holds what an element shows is a `{"$data": …}` binding: the data's, never the dialog's. */
function isBoundFileProp(type: SiteFileElementType, element: SiteElement): boolean {
  return isBinding((element.props ?? {})[FILE_PROP[type]]);
}

/** The literal references an element shows: a File list's string entries, a File link's or Image's string. */
function referencesOf(type: SiteFileElementType, element: SiteElement): string[] {
  const value = (element.props ?? {})[FILE_PROP[type]];
  if (value === undefined || value === null || isBinding(value)) return [];
  if (type === 'file-list') {
    return Array.isArray(value) ? value.filter((entry): entry is string => typeof entry === 'string') : [];
  }
  return typeof value === 'string' && value !== '' ? [value] : [];
}

/** An element's own title: its `title` prop when that is a literal string with words in it. */
function titleOf(element: SiteElement): string | null {
  const title = (element.props ?? {}).title;
  return typeof title === 'string' && title.trim() !== '' ? title.trim() : null;
}

/**
 * The page's File lists, File links and Images, in drawing order, each named: its title when it
 * has one, else its kind's name, with ` 1`, ` 2`… after it when more than one element of the page
 * would read the same.
 */
export function siteFileElements(doc: SiteDocument): SiteFileElement[] {
  const found: Omit<SiteFileElement, 'name'>[] = [];
  const bases: string[] = [];
  for (const { id, type } of siteElementRows(doc)) {
    if (!isFileElementType(type)) continue;
    const element = doc.elements[id];
    if (!element) continue;
    const kindName = elementName(type) ?? FALLBACK_NAME[type];
    const title = titleOf(element);
    found.push({ id, type, kindName, titled: title !== null, shows: referencesOf(type, element) });
    bases.push(title ?? kindName);
  }
  const total = new Map<string, number>();
  for (const base of bases) total.set(base, (total.get(base) ?? 0) + 1);
  const seen = new Map<string, number>();
  return found.map((entry, i) => {
    const base = bases[i]!;
    if ((total.get(base) ?? 0) < 2) return { ...entry, name: base };
    const n = (seen.get(base) ?? 0) + 1;
    seen.set(base, n);
    return { ...entry, name: `${base} ${n}` };
  });
}

/** The elements that show a file, in drawing order: each File list holding it, each File link and Image showing it. */
export function shownIn(doc: SiteDocument, path: string): SiteFileElement[] {
  return siteFileElements(doc).filter((element) => element.shows.includes(path));
}

/** Whether the page has any File list, File link or Image at all. */
export function hasSiteFileElements(doc: SiteDocument): boolean {
  return siteFileElements(doc).length > 0;
}

/** One row of the Edit dialog: an element, whether it shows the file(s) now, and what checking it replaces. */
export interface SiteFilePlacementRow {
  /** The element's id, or {@link NEW_FILE_LIST_ROW} for a File list still to be added. */
  id: string;
  type: SiteFileElementType;
  label: string;
  /** The kind's name, beside a label that is the element's own title. */
  detail?: string;
  /** For a File link or Image showing another file: that it will be replaced, naming it. */
  note?: string;
  checked: boolean;
}

/**
 * The Edit dialog's rows for one file or a batch (`paths`, each `/files/<name>`). No row for an
 * element whose prop is a `{"$data": …}` binding, whatever its kind. A File list row otherwise,
 * checked when it already holds every one of them. A File link row and an Image row only for a
 * single file, and an Image row only when that file is an image (`isImage`, by its content type); each is checked when it already shows the file, and when it shows another one its row
 * says that one will be replaced.
 */
export function sitePlacementRows(
  doc: SiteDocument,
  paths: readonly string[],
  isImage: boolean,
): SiteFilePlacementRow[] {
  const single = paths.length === 1;
  const rows: SiteFilePlacementRow[] = [];
  for (const element of siteFileElements(doc)) {
    if (element.type !== 'file-list' && !single) continue;
    if (element.type === 'image' && !isImage) continue;
    // An element bound to data shows whatever the data says, whatever its kind: the dialog cannot
    // place a file there without overwriting the binding, so it does not offer the element. A page
    // whose only File list is bound has no rows, so the dialog offers to add a File list instead.
    if (isBoundFileProp(element.type, doc.elements[element.id]!)) continue;
    const checked = paths.length > 0 && paths.every((path) => element.shows.includes(path));
    const row: SiteFilePlacementRow = { id: element.id, type: element.type, label: element.name, checked };
    if (element.titled) row.detail = element.kindName;
    if (element.type !== 'file-list') {
      const other = element.shows.find((ref) => ref !== paths[0]);
      if (other !== undefined) {
        row.note = `${element.type === 'image' ? 'Shows' : 'Links'} ${siteFileNameOf(other)} now; checking this replaces it.`;
      }
    }
    rows.push(row);
  }
  return rows;
}

/** The dialog's row for the File list `Add a file list` puts at the end of the page, checked. */
export function newFileListRow(): SiteFilePlacementRow {
  return { id: NEW_FILE_LIST_ROW, type: 'file-list', label: 'New file list', detail: 'File list', checked: true };
}

/** The refusal when the page cannot take another element. */
export const CANNOT_ADD_FILE_LIST = "This page can't take another element, so a file list can't be added.";

/**
 * The document with the dialog's choice applied: each offered row whose box was changed from how it
 * opened (`rows[i].checked`) against the ids now checked, and the new File list's row whenever it is
 * checked. A File list checked gets each of `paths`
 * it lacks, appended; unchecked, loses all of them. A File link or Image checked shows the single
 * path; unchecked, while it shows that path, has the prop cleared. A checked
 * {@link NEW_FILE_LIST_ROW} adds a File list at the end of the page's top level holding `paths`.
 * An element no longer on the page, or whose prop is a `{"$data": …}` binding, is skipped. Nothing changed gives the same document. Throws
 * {@link CANNOT_ADD_FILE_LIST} when the new File list is refused (the page is full).
 *
 * The rows are compared with the boxes, not with `doc`, so the choice can be applied to a newer
 * read of the page than the one the dialog opened on (after an upload lands).
 */
export function applySitePlacement(
  doc: SiteDocument,
  paths: readonly string[],
  rows: readonly SiteFilePlacementRow[],
  checked: ReadonlySet<string>,
): SiteDocument {
  let next = doc;
  for (const row of rows) {
    const want = checked.has(row.id);
    // The new File list is not on the page yet, so its row opens checked and still has to be added:
    // only its box, never a change from how it opened, decides it.
    if (row.id === NEW_FILE_LIST_ROW) {
      if (!want) continue;
      const added = addSiteElement(next, 'file-list', null);
      if (added.id === null) throw new Error(CANNOT_ADD_FILE_LIST);
      next = setSiteElementProp(added.document, added.id, 'files', dedupe(paths));
      continue;
    }
    if (want === row.checked) continue;
    const element = next.elements[row.id];
    if (!element || element.type !== row.type) continue;
    // A binding is the data's: the dialog never rewrites it, whatever the kind, and even when the
    // binding arrived in a newer read of the page than the one the rows were built from.
    if (isBoundFileProp(row.type, element)) continue;
    const prop = FILE_PROP[row.type];
    const held = referencesOf(row.type, element);
    if (row.type === 'file-list') {
      const current = element.props?.files;
      const list = Array.isArray(current) ? [...current] : [];
      if (want) {
        const missing = dedupe(paths).filter((path) => !held.includes(path));
        if (missing.length === 0) continue;
        next = setSiteElementProp(next, row.id, prop, [...list, ...missing]);
      } else {
        const kept = list.filter((entry) => !(typeof entry === 'string' && paths.includes(entry)));
        if (kept.length === list.length) continue;
        next = setSiteElementProp(next, row.id, prop, kept);
      }
      continue;
    }
    const path = paths[0];
    if (path === undefined || paths.length !== 1) continue;
    if (want) {
      if (held[0] === path) continue;
      next = setSiteElementProp(next, row.id, prop, path);
    } else {
      if (held[0] !== path) continue;
      next = setSiteElementProp(next, row.id, prop, undefined);
    }
  }
  return next;
}

function dedupe(paths: readonly string[]): string[] {
  return [...new Set(paths)];
}
