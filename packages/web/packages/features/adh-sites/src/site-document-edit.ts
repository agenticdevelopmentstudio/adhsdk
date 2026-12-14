// The arranger's edits, as pure functions over a site document. Each returns a new document and
// never changes its input: a template's document is the catalog snapshot itself, shared by every
// caller. A refused edit returns the very document it was given, so a caller can tell by identity.
//
// The rules are the server validator's (adhbackend `lib/sites/document/validate.ts`) as far as an
// edit can break them: the catalog's `maxElements`, `maxRoot` and `maxChildren`, a container's
// `max` and `only`, and `maxDepth`, which counts the containers that enclose a container. A fresh
// element starts with the catalog's starter values (`starterProps`) and a container with the
// children its `min` asks for (`starterChildTypes`), so a page of freshly added elements validates
// with no edits; a required prop the user emptied is filled back with its starter on save
// (`withSiteStarters`). What an edit still cannot settle by itself is left to `validate`.

import {
  catalogElement,
  isBinding,
  siteCatalog,
  starterChildTypes,
  starterProps,
  withStarterProps,
} from '@adh-sdk/site-renderer';
import type { SiteDocument, SiteElement } from '@adh-sdk/site-renderer';

/** One row of the arranger's page: an element, where it sits, and how many siblings share its list. */
export interface SiteElementRow {
  id: string;
  type: string;
  /** How many elements enclose it: 0 at the top level. */
  depth: number;
  /** The container it sits in, or null at the top level. */
  parentId: string | null;
  /** Its place among its siblings. */
  index: number;
  /** How many elements its list holds, itself included. */
  siblings: number;
}

const RULES = siteCatalog.rules;

/** A document with nothing on the page. */
export function emptySiteDocument(): SiteDocument {
  return { schemaVersion: 1, root: [], elements: {} };
}

/** A deep copy of a document, safe to hand to code that changes it. */
export function cloneSiteDocument(doc: SiteDocument): SiteDocument {
  return JSON.parse(JSON.stringify(doc)) as SiteDocument;
}

/** The first `<type>-<n>` id, counting from 1, that the document does not use yet. */
export function newSiteElementId(doc: SiteDocument, type: string): string {
  let n = 1;
  while (Object.hasOwn(doc.elements, `${type}-${n}`)) n += 1;
  return `${type}-${n}`;
}

/** Whether a type is a container by the catalog. */
function isContainerType(type: string): boolean {
  return catalogElement(type)?.container != null;
}

/** The ids a list holds: the top level for null, else the container's children (empty when it has none). */
function listOf(doc: SiteDocument, parentId: string | null): readonly string[] {
  if (parentId === null) return doc.root;
  return doc.elements[parentId]?.children ?? [];
}

/** The document with one list replaced. */
function withList(doc: SiteDocument, parentId: string | null, list: string[]): SiteDocument {
  if (parentId === null) return { ...doc, root: list };
  const parent = doc.elements[parentId];
  if (!parent) return doc;
  return { ...doc, elements: { ...doc.elements, [parentId]: { ...parent, children: list } } };
}

/** Each placed element's container (null at the top level), by element id. */
function parentsOf(doc: SiteDocument): Map<string, string | null> {
  const parents = new Map<string, string | null>();
  for (const row of siteElementRows(doc)) parents.set(row.id, row.parentId);
  return parents;
}

/** How many containers enclose an element: 0 at the top level. */
function enclosingCount(parents: ReadonlyMap<string, string | null>, id: string): number {
  let count = 0;
  let parent = parents.get(id) ?? null;
  while (parent !== null) {
    count += 1;
    parent = parents.get(parent) ?? null;
  }
  return count;
}

/** The longest chain of nested containers from this element down, itself included: 0 for a leaf. */
function containerHeight(doc: SiteDocument, id: string, seen: Set<string> = new Set()): number {
  const element = doc.elements[id];
  if (!element || seen.has(id) || !isContainerType(element.type)) return 0;
  seen.add(id);
  let below = 0;
  for (const child of element.children ?? []) below = Math.max(below, containerHeight(doc, child, seen));
  return 1 + below;
}

/** Whether `id` is `ancestorId` or sits anywhere inside it. */
function isWithin(parents: ReadonlyMap<string, string | null>, id: string, ancestorId: string): boolean {
  let current: string | null = id;
  while (current !== null) {
    if (current === ancestorId) return true;
    current = parents.get(current) ?? null;
  }
  return false;
}

/**
 * Whether a list can take one more element of `type` arriving from elsewhere: the top level's
 * `maxRoot`, or a container's `max`, `maxChildren` and `only`. The depth is checked by the caller.
 */
function listAccepts(doc: SiteDocument, type: string, parentId: string | null): boolean {
  if (parentId === null) return doc.root.length < RULES.maxRoot;
  const parent = doc.elements[parentId];
  const rule = parent ? catalogElement(parent.type)?.container : undefined;
  if (!parent || !rule) return false;
  const count = parent.children?.length ?? 0;
  if (count >= rule.max || count >= RULES.maxChildren) return false;
  return rule.only === null || rule.only.includes(type);
}

/**
 * Whether an element of `type` can be added to the top level (`parentId` null) or into a
 * container: a type the catalog knows, under `maxElements`, a list with room that accepts the
 * type, and, for a container, a depth within `maxDepth`.
 */
export function canAddSiteElement(doc: SiteDocument, type: string, parentId: string | null): boolean {
  if (!catalogElement(type)) return false;
  // A container brings its starter children with it, and they count too.
  const children = starterChildTypes(type);
  if (Object.keys(doc.elements).length + 1 + children.length > RULES.maxElements) return false;
  if (!listAccepts(doc, type, parentId)) return false;
  if (!isContainerType(type)) return true;
  const enclosing = parentId === null ? 0 : enclosingCount(parentsOf(doc), parentId) + 1;
  const height = children.some(isContainerType) ? 2 : 1;
  return enclosing + height <= RULES.maxDepth;
}

/**
 * The document with a new element of `type` at the end of the top level or of a container. Its
 * props are the catalog's defaults and starter values ({@link starterProps}), so it validates as it
 * is; a container starts with the children its rule's `min` asks for ({@link starterChildTypes}),
 * each a fresh element of its own. Ids are {@link newSiteElementId}'s. A refused add (see
 * {@link canAddSiteElement}) returns the same document and a null id.
 */
export function addSiteElement(
  doc: SiteDocument,
  type: string,
  parentId: string | null,
): { document: SiteDocument; id: string | null } {
  if (!canAddSiteElement(doc, type, parentId)) return { document: doc, id: null };
  const id = newSiteElementId(doc, type);
  const elements: Record<string, SiteElement> = { ...doc.elements };
  // Reserve the id first, so the children's ids never take it.
  elements[id] = { type, props: starterProps(type) };
  if (isContainerType(type)) {
    const children: string[] = [];
    for (const childType of starterChildTypes(type)) {
      const childId = newSiteElementId({ ...doc, elements }, childType);
      elements[childId] = isContainerType(childType)
        ? { type: childType, props: starterProps(childType), children: [] }
        : { type: childType, props: starterProps(childType) };
      children.push(childId);
    }
    elements[id] = { type, props: starterProps(type), children };
  }
  const added: SiteDocument = { ...doc, elements };
  return { document: withList(added, parentId, [...listOf(doc, parentId), id]), id };
}

/**
 * The page that holds one freshly added element of every kind in the catalog snapshot, added in
 * the snapshot's order at the top level by {@link addSiteElement}: exactly what a user gets by
 * adding each kind once and saving with no edits. `tools/build_starter_page.py` writes it to
 * `src/__fixtures__/starter-page.json`, the one page the adhsdk and the backend validator both
 * test. Throws if the catalog refuses a kind, which would leave the page short of one.
 */
export function starterSitePage(): SiteDocument {
  let doc = emptySiteDocument();
  for (const { type } of siteCatalog.elements) {
    const added = addSiteElement(doc, type, null);
    if (added.id === null) throw new Error(`the catalog refused a fresh ${type}`);
    doc = added.document;
  }
  return doc;
}

/**
 * The document with every element's absent required props filled with their starter values
 * (`withStarterProps`): what a save sends, so a required field the user emptied is stored as its
 * starter and never comes back as a "needs the prop" error. An optional prop left empty stays
 * empty. The same document when nothing was missing.
 */
export function withSiteStarters(doc: SiteDocument): SiteDocument {
  let elements: Record<string, SiteElement> | null = null;
  for (const [id, element] of Object.entries(doc.elements)) {
    const props = withStarterProps(element.type, element.props);
    if (props === element.props) continue;
    elements ??= { ...doc.elements };
    elements[id] = { ...element, props };
  }
  return elements === null ? doc : { ...doc, elements };
}

/**
 * The document with an element moved to `index` in the top level (`toParentId` null) or in a
 * container, the index counted after the element leaves its old place and clamped to the list.
 * Refused, returning the same document: an unknown element or target, a move into itself or its
 * own descendant, a target whose rule refuses the type or is full, or a depth past `maxDepth`.
 */
export function moveSiteElement(
  doc: SiteDocument,
  id: string,
  toParentId: string | null,
  index: number,
): SiteDocument {
  const element = doc.elements[id];
  if (!element) return doc;
  const parents = parentsOf(doc);
  if (!parents.has(id)) return doc;
  if (toParentId !== null) {
    const target = doc.elements[toParentId];
    if (!target || !isContainerType(target.type) || !parents.has(toParentId)) return doc;
    if (isWithin(parents, toParentId, id)) return doc;
  }
  const fromParentId = parents.get(id) ?? null;
  if (fromParentId !== toParentId) {
    if (!listAccepts(doc, element.type, toParentId)) return doc;
    const enclosing = toParentId === null ? 0 : enclosingCount(parents, toParentId) + 1;
    if (enclosing + containerHeight(doc, id) > RULES.maxDepth) return doc;
  }
  const removed = withList(
    doc,
    fromParentId,
    listOf(doc, fromParentId).filter((child) => child !== id),
  );
  const list = [...listOf(removed, toParentId)];
  const at = Math.max(0, Math.min(Math.trunc(index), list.length));
  list.splice(at, 0, id);
  return withList(removed, toParentId, list);
}

/**
 * The document with an element moved one place up (-1) or down (1) among its siblings. At either
 * end of its list, or for an element not on the page, the same document.
 */
export function shiftSiteElement(doc: SiteDocument, id: string, delta: -1 | 1): SiteDocument {
  const parents = parentsOf(doc);
  if (!parents.has(id)) return doc;
  const parentId = parents.get(id) ?? null;
  const list = [...listOf(doc, parentId)];
  const from = list.indexOf(id);
  const to = from + delta;
  const other = list[to];
  if (from < 0 || other === undefined) return doc;
  list[from] = other;
  list[to] = id;
  return withList(doc, parentId, list);
}

/** The document without an element and everything inside it. An unknown id gives the same document. */
export function removeSiteElement(doc: SiteDocument, id: string): SiteDocument {
  if (!Object.hasOwn(doc.elements, id)) return doc;
  const gone = new Set<string>();
  const pending = [id];
  while (pending.length > 0) {
    const next = pending.pop() as string;
    if (gone.has(next)) continue;
    gone.add(next);
    pending.push(...(doc.elements[next]?.children ?? []));
  }
  const elements: Record<string, SiteElement> = {};
  for (const [key, element] of Object.entries(doc.elements)) {
    if (gone.has(key)) continue;
    elements[key] =
      element.children && element.children.includes(id)
        ? { ...element, children: element.children.filter((child) => child !== id) }
        : element;
  }
  return { ...doc, root: doc.root.filter((child) => child !== id), elements };
}

/**
 * The document with one prop of an element set, or deleted when `value` is undefined. An unknown
 * element gives the same document.
 */
export function setSiteElementProp(doc: SiteDocument, id: string, name: string, value: unknown): SiteDocument {
  const element = doc.elements[id];
  if (!element) return doc;
  const props = { ...element.props };
  if (value === undefined) delete props[name];
  else props[name] = value;
  return { ...doc, elements: { ...doc.elements, [id]: { ...element, props } } };
}

/**
 * The page's elements in the order they draw, each container followed by its children: the rows
 * of the arranger. An id named but missing from `elements`, or met a second time, is skipped.
 */
export function siteElementRows(doc: SiteDocument): SiteElementRow[] {
  const rows: SiteElementRow[] = [];
  const seen = new Set<string>();
  const walk = (list: readonly string[], parentId: string | null, depth: number): void => {
    list.forEach((id, index) => {
      const element = doc.elements[id];
      if (!element || seen.has(id)) return;
      seen.add(id);
      rows.push({ id, type: element.type, depth, parentId, index, siblings: list.length });
      if (element.children) walk(element.children, id, depth + 1);
    });
  };
  walk(doc.root, null, 0);
  return rows;
}

/**
 * The data an element reads, for its row's chip: the first bound prop's pointer (`/progress`), or
 * `log: <stream>` for a log stream. Null when it reads nothing.
 */
export function siteElementDataKey(element: SiteElement): string | null {
  for (const value of Object.values(element.props)) {
    if (isBinding(value)) return value.$data;
  }
  if (element.type === 'log-stream' && typeof element.props.stream === 'string') {
    return `log: ${element.props.stream}`;
  }
  return null;
}

/**
 * The element a validation error's JSON pointer lands in: `/elements/<id>/…` names it, and
 * `/root/<n>` names the element at that place on the top level. Null when the pointer names no
 * element in the document.
 */
export function siteElementAtPointer(doc: SiteDocument, pointer: string): string | null {
  if (!pointer.startsWith('/')) return null;
  const [first, second] = pointer
    .slice(1)
    .split('/')
    .map((token) => token.replace(/~1/g, '/').replace(/~0/g, '~'));
  if (second === undefined) return null;
  if (first === 'elements') return Object.hasOwn(doc.elements, second) ? second : null;
  if (first === 'root' && /^(?:0|[1-9][0-9]*)$/.test(second)) {
    const id = doc.root[Number(second)];
    return id !== undefined && Object.hasOwn(doc.elements, id) ? id : null;
  }
  return null;
}
