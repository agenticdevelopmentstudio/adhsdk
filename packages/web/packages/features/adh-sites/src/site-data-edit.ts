// The Data topic's edits, as pure functions over a site document and its data: which elements hold
// content and get a row, which of their props are content and how each is edited, where each value
// lives (a data key, or the page layout), the writes a Save makes, and the check that refuses a
// value that does not fit its element.
//
// Content props. An element's content is what it shows: its text, items, rows, value. A prop is a
// content prop when the catalog sorts it (`sitePropKind`) to text, long text or JSON, less the few
// of those that style rather than show (`STYLE_PROPS`); and any prop bound to data, whatever its
// kind, since its value comes from a key and so is data the page shows. Tone, level, variant,
// split, booleans and counts are style and layout: never content unless bound. An element gets a
// row when one of its content props is required or written: a divider with no label, columns, an
// accordion, and a card or section with no title have none. Log streams get their own rows from
// the site's logs: their lines are appended, never edited, so a log-stream element is never a
// content row.
//
// The value check is a small structural check against the catalog prop's JSON Schema, covering
// every keyword the catalog snapshot uses (`type`, `enum`, `minLength`, `maxLength`, `pattern`,
// `minimum`, `maximum`, `minItems`, `maxItems`, `items`, `properties`, `required`,
// `additionalProperties`, `propertyNames`, `anyOf`/`oneOf`), so its refusal can be a sentence
// that names the element and the place. The backend validates again on every write.

import {
  bindingLiteral,
  catalogElement,
  isBinding,
  isUnfed,
  resolvePointer,
  siteDataKeyOf,
  siteDataReads,
  type SiteCatalogProp,
  type SiteDocument,
} from '@adh-sdk/site-renderer';
import { setSiteElementProp, siteElementRows, withSiteStarters } from './site-document-edit';
import { sitePropKind } from './site-prop-kind';

/** The editor a content prop gets in the Data topic. */
export type SiteDataEditorKind =
  | 'text'
  | 'longText'
  | 'stringList'
  | 'number'
  | 'numberGroup'
  | 'boolean'
  | 'enum'
  | 'json';

/** Where a content prop's value lives. */
export type SiteValueSource =
  | {
      kind: 'data';
      /** The data key the binding names. */
      key: string;
      /** The binding's pointer: `/status` for the whole key, `/status/phase` inside it. */
      pointer: string;
      /** The pointer is the key itself, so a write replaces the whole value. */
      wholeKey: boolean;
    }
  | { kind: 'layout' };

/** One content prop of a row's element. */
export interface SiteContentProp {
  name: string;
  /** `showPercent` as "Show percent". */
  label: string;
  prop: SiteCatalogProp;
  editor: SiteDataEditorKind;
  source: SiteValueSource;
  /** The literal written in the layout: the prop itself, or the binding's `$literal`. */
  literal: unknown;
  /** The prop holds Markdown (the markdown rule applies), by its catalog description. */
  markdown: boolean;
}

/** One row of the Data topic for an element that holds content. */
export interface SiteContentRow {
  id: string;
  type: string;
  /** The catalog's name for its type: "Heading". */
  name: string;
  props: SiteContentProp[];
  /** The data keys its props read, in prop order, each once. */
  keys: string[];
}

/** Text-sorted props that style rather than show: a status pill's tone map, a code block's language. */
const STYLE_PROPS: ReadonlySet<string> = new Set(['tones', 'language']);

/** The prop kinds that hold what an element shows. */
const CONTENT_KINDS: ReadonlySet<string> = new Set(['text', 'longText', 'json']);

const MARKDOWN_RE = /\bMarkdown\b/;

type Schema = Record<string, unknown>;

function isRecord(value: unknown): value is Record<string, unknown> {
  return typeof value === 'object' && value !== null && !Array.isArray(value);
}

/** `showPercent` as "Show percent": a prop's name, read as a label. */
export function sitePropLabel(name: string): string {
  const words = name.replace(/([a-z0-9])([A-Z])/g, '$1 $2').toLowerCase();
  return words.charAt(0).toUpperCase() + words.slice(1);
}

/** Whether a catalog prop holds content, given the value written for it. */
export function isSiteContentProp(prop: SiteCatalogProp, value: unknown): boolean {
  if (isBinding(value)) return true;
  if (STYLE_PROPS.has(prop.name)) return false;
  return CONTENT_KINDS.has(sitePropKind(prop));
}

/** The editor a prop gets: `sitePropKind`, with string lists and number groups split out of JSON. */
export function siteDataEditorKind(prop: SiteCatalogProp): SiteDataEditorKind {
  const kind = sitePropKind(prop);
  if (kind !== 'json') return kind;
  const schema = prop.schema;
  if (schema.type === 'array' && isRecord(schema.items) && schema.items.type === 'string') {
    return 'stringList';
  }
  if (schema.type === 'object' && isRecord(schema.properties)) {
    const members = Object.values(schema.properties);
    if (
      members.length > 0 &&
      members.every((member) => isRecord(member) && (member.type === 'integer' || member.type === 'number'))
    ) {
      return 'numberGroup';
    }
  }
  return 'json';
}

/** A number group's members in schema order: the progress bar's `done` and `total`. */
export function siteNumberGroupMembers(prop: SiteCatalogProp): string[] {
  return isRecord(prop.schema.properties) ? Object.keys(prop.schema.properties) : [];
}

/**
 * The rows of the Data topic: each element on the page, in drawing order, that holds content.
 * A type the catalog does not know, and a log stream, get none.
 */
export function siteContentRows(document: SiteDocument): SiteContentRow[] {
  const rows: SiteContentRow[] = [];
  for (const { id, type } of siteElementRows(document)) {
    if (type === 'log-stream') continue;
    const entry = catalogElement(type);
    const element = document.elements[id];
    if (!entry || !element) continue;
    const written = isRecord(element.props) ? element.props : {};
    const props: SiteContentProp[] = [];
    let holds = false;
    for (const prop of entry.props) {
      const value = written[prop.name];
      if (!isSiteContentProp(prop, value)) continue;
      if (prop.required || value !== undefined) holds = true;
      const key = isBinding(value) ? siteDataKeyOf(value.$data) : null;
      const source: SiteValueSource =
        isBinding(value) && key !== null
          ? { kind: 'data', key, pointer: value.$data, wholeKey: pointerTokens(value.$data).length === 1 }
          : { kind: 'layout' };
      props.push({
        name: prop.name,
        label: sitePropLabel(prop.name),
        prop,
        editor: siteDataEditorKind(prop),
        source,
        literal: isBinding(value) ? bindingLiteral(value) : value,
        markdown: MARKDOWN_RE.test(prop.description),
      });
    }
    if (!holds) continue;
    const keys: string[] = [];
    for (const p of props) {
      if (p.source.kind === 'data' && !keys.includes(p.source.key)) keys.push(p.source.key);
    }
    rows.push({ id, type, name: entry.name, props, keys });
  }
  return rows;
}

/** The data keys held that nothing on the page reads, in the order given. */
export function unreadSiteDataKeys(document: SiteDocument | null, held: readonly string[]): string[] {
  if (!document) return [...held];
  const read = new Set(siteDataReads(document).keys);
  return held.filter((key) => !read.has(key));
}

/**
 * The value a content prop shows now, as the page draws it: the data at its pointer, else its
 * literal. A bound value that is unfed (absent, null or `''`, site-renderer's `isUnfed`) gives way
 * to the literal when there is one, so the Edit dialog starts from what the page shows.
 */
export function siteContentValue(prop: SiteContentProp, data: Readonly<Record<string, unknown>>): unknown {
  if (prop.source.kind === 'data') {
    const found = resolvePointer(data, prop.source.pointer);
    if (isUnfed(found) && prop.literal !== undefined) return prop.literal;
    if (found !== undefined) return found;
  }
  return prop.literal;
}

/** A JSON pointer's tokens, each unescaped (`~1` is `/`, `~0` is `~`). `''` has none. */
export function pointerTokens(pointer: string): string[] {
  if (pointer === '') return [];
  return pointer
    .slice(1)
    .split('/')
    .map((token) => token.replace(/~1/g, '/').replace(/~0/g, '~'));
}

const INDEX_RE = /^(?:0|[1-9][0-9]*)$/;

/** What `setAtTokens` gives for a pointer it cannot write: a step it could not read back. */
export const UNWRITABLE: unique symbol = Symbol('unwritable');

/**
 * `root` with `next` set at `tokens`, as a new value: `root` is never changed. A missing step is
 * made an object (only a missing one: `undefined` or `null`). An array is never turned into an
 * object: its step must be a decimal index no further than one past the end (which appends), the
 * steps the renderer's pointer reads. Any other step (into an array past the end, by `-` or a name,
 * or into a string, number or boolean) gives `UNWRITABLE`, so the write is refused, not guessed.
 */
export function setAtTokens(root: unknown, tokens: readonly string[], next: unknown): unknown {
  if (tokens.length === 0) return next;
  const [head, ...rest] = tokens as [string, ...string[]];
  if (Array.isArray(root)) {
    if (!INDEX_RE.test(head) || Number(head) > root.length) return UNWRITABLE;
    const index = Number(head);
    const inner = setAtTokens(root[index], rest, next);
    if (inner === UNWRITABLE) return UNWRITABLE;
    const copy: unknown[] = [...root];
    copy[index] = inner;
    return copy;
  }
  if (root !== undefined && root !== null && !isRecord(root)) return UNWRITABLE;
  const base = isRecord(root) ? root : {};
  const inner = setAtTokens(base[head], rest, next);
  if (inner === UNWRITABLE) return UNWRITABLE;
  return { ...base, [head]: inner };
}

/**
 * A data key's whole value with one binding's value set: `pointer` is the binding's (`/status`
 * replaces the key's value, `/status/done` sets `done` inside it).
 */
export function siteKeyValueWith(
  current: unknown,
  pointer: string,
  next: unknown,
): unknown | typeof UNWRITABLE {
  return setAtTokens(current, pointerTokens(pointer).slice(1), next);
}

/** One data key's write: its whole value, and `markdown` for a Markdown string. */
export interface SiteDataPut {
  key: string;
  value: unknown;
  format?: 'markdown';
}

/** The writes one Save makes: each data key put whole, and the layout when a layout prop changed. */
export interface SiteContentWrites {
  puts: SiteDataPut[];
  /** The document to save, with starters filled; null when no layout prop changed. */
  document: SiteDocument | null;
  /** The changed props whose pointer cannot be written into their key's value as held now. */
  unwritable: string[];
}

/**
 * The writes for a row's changed props (`changes`, by prop name). A bound prop sets its pointer
 * inside its key's value as held now (`data`), keys written by several props are put once; a
 * Markdown prop bound to a whole key puts `format: 'markdown'`, as does any string put over a key
 * held as Markdown (`formats`). An unbound prop is set in the layout, and the layout is put
 * through `withSiteStarters` as the Settings save does. A bound prop whose pointer steps into an
 * array other than by an index up to one past its end, or into a string, number or boolean, is
 * listed in `unwritable`, and its key is not put.
 */
export function siteContentWrites(
  document: SiteDocument,
  row: SiteContentRow,
  changes: ReadonlyMap<string, unknown>,
  data: Readonly<Record<string, unknown>>,
  formats: Readonly<Record<string, string>> = {},
): SiteContentWrites {
  const values = new Map<string, unknown>();
  const markdown = new Set<string>();
  const unwritable: string[] = [];
  let next: SiteDocument | null = null;
  for (const prop of row.props) {
    if (!changes.has(prop.name)) continue;
    const value = changes.get(prop.name);
    const source = prop.source;
    if (source.kind === 'layout') {
      next = setSiteElementProp(next ?? document, row.id, prop.name, value);
      continue;
    }
    const current = values.has(source.key) ? values.get(source.key) : data[source.key];
    const written = siteKeyValueWith(current, source.pointer, value);
    if (written === UNWRITABLE) {
      unwritable.push(prop.name);
      continue;
    }
    values.set(source.key, written);
    if (source.wholeKey && typeof value === 'string' && (prop.markdown || formats[source.key] === 'markdown')) {
      markdown.add(source.key);
    }
  }
  const puts: SiteDataPut[] = [...values].map(([key, value]) =>
    markdown.has(key) && typeof value === 'string' ? { key, value, format: 'markdown' } : { key, value },
  );
  return { puts, document: next === null ? null : withSiteStarters(next), unwritable };
}

/** What JSON.parse gives a draft, or the sentence that refuses it. */
export type SiteJsonParse = { ok: true; value: unknown } | { ok: false; fault: string };

export const NOT_JSON = "This isn't valid JSON.";

/** A JSON draft read: its value, or "This isn't valid JSON." */
export function parseSiteJson(text: string): SiteJsonParse {
  try {
    return { ok: true, value: JSON.parse(text) as unknown };
  } catch {
    return { ok: false, fault: NOT_JSON };
  }
}

/** "a Table", "an Alert". */
function withArticle(name: string): string {
  return /^[AEIOU]/i.test(name) ? `an ${name}` : `a ${name}`;
}

/** "a, b or c". */
function orList(words: readonly string[]): string {
  if (words.length <= 1) return words.join('');
  return `${words.slice(0, -1).join(', ')} or ${words[words.length - 1]}`;
}

/** Where in a prop's value a fault is: `"status" of item 2 of items`. */
function placeOf(path: readonly (string | number)[]): string {
  const words = path.map((step, i) =>
    i === 0 ? String(step) : typeof step === 'number' ? `item ${step + 1}` : `"${step}"`,
  );
  return words.reverse().join(' of ');
}

/** What a JSON Schema `type` asks for, in words. */
function typeWords(type: unknown): string {
  switch (type) {
    case 'string':
      return 'text';
    case 'number':
      return 'a number';
    case 'integer':
      return 'a whole number';
    case 'boolean':
      return 'true or false';
    case 'array':
      return 'a list';
    case 'object':
      return 'an object';
    case 'null':
      return 'null';
    default:
      return 'a value';
  }
}

function typeFits(type: unknown, value: unknown): boolean {
  switch (type) {
    case 'string':
      return typeof value === 'string';
    case 'number':
      return typeof value === 'number' && Number.isFinite(value);
    case 'integer':
      return typeof value === 'number' && Number.isInteger(value);
    case 'boolean':
      return typeof value === 'boolean';
    case 'array':
      return Array.isArray(value);
    case 'object':
      return isRecord(value);
    case 'null':
      return value === null;
    default:
      return true;
  }
}

/** The first way `value` breaks `schema`, as "<place> <problem>", or null when it fits. */
function schemaFault(schema: Schema, value: unknown, path: (string | number)[]): string | null {
  const choice = schema.anyOf ?? schema.oneOf;
  if (Array.isArray(choice)) {
    const branches = choice.filter(isRecord);
    if (branches.some((branch) => schemaFault(branch, value, path) === null)) return null;
    // A branch of the value's own type says best what is wrong with it.
    const near = branches.find((branch) => typeFits(branch.type, value));
    if (near) return schemaFault(near, value, path);
    return `${placeOf(path)} must be ${orList(branches.map((branch) => typeWords(branch.type)))}`;
  }
  const where = placeOf(path);
  if (schema.type !== undefined && !typeFits(schema.type, value)) {
    return `${where} must be ${typeWords(schema.type)}`;
  }
  if (Array.isArray(schema.enum) && !schema.enum.includes(value)) {
    return `${where} must be one of ${orList(schema.enum.map(String))}`;
  }
  if (typeof value === 'string') {
    if (typeof schema.minLength === 'number' && value.length < schema.minLength) {
      return schema.minLength === 1
        ? `${where} can't be empty`
        : `${where} needs at least ${schema.minLength} characters`;
    }
    if (typeof schema.maxLength === 'number' && value.length > schema.maxLength) {
      return `${where} can be at most ${schema.maxLength} characters`;
    }
    if (typeof schema.pattern === 'string' && !new RegExp(schema.pattern, 'u').test(value)) {
      return `${where} isn't in the right form`;
    }
  }
  if (typeof value === 'number') {
    if (typeof schema.minimum === 'number' && value < schema.minimum) return `${where} must be at least ${schema.minimum}`;
    if (typeof schema.maximum === 'number' && value > schema.maximum) return `${where} must be at most ${schema.maximum}`;
  }
  if (Array.isArray(value)) {
    if (typeof schema.minItems === 'number' && value.length < schema.minItems) {
      return `${where} needs at least ${schema.minItems} ${schema.minItems === 1 ? 'item' : 'items'}`;
    }
    if (typeof schema.maxItems === 'number' && value.length > schema.maxItems) {
      return `${where} can hold at most ${schema.maxItems} items`;
    }
    if (isRecord(schema.items)) {
      for (let i = 0; i < value.length; i++) {
        const fault = schemaFault(schema.items, value[i], [...path, i]);
        if (fault !== null) return fault;
      }
    }
  }
  if (isRecord(value)) {
    const properties = isRecord(schema.properties) ? schema.properties : {};
    if (Array.isArray(schema.required)) {
      for (const name of schema.required) {
        if (typeof name === 'string' && !Object.hasOwn(value, name)) return `${where} needs "${name}"`;
      }
    }
    for (const [name, member] of Object.entries(value)) {
      if (isRecord(schema.propertyNames)) {
        const fault = schemaFault(schema.propertyNames, name, [...path, name]);
        if (fault !== null) return `${where} can't have the name "${name}"`;
      }
      const own = properties[name];
      if (isRecord(own)) {
        const fault = schemaFault(own, member, [...path, name]);
        if (fault !== null) return fault;
      } else if (schema.additionalProperties === false) {
        return `${where} can't have "${name}"`;
      } else if (isRecord(schema.additionalProperties)) {
        const fault = schemaFault(schema.additionalProperties, member, [...path, name]);
        if (fault !== null) return fault;
      }
    }
  }
  return null;
}

/**
 * Why a value does not fit an element's prop, as a sentence ("This doesn't fit a Checklist:
 * "status" of item 2 of items must be one of done, active, failed, pending or skipped."), or null
 * when it fits.
 */
export function siteValueFault(elementName: string, prop: SiteCatalogProp, value: unknown): string | null {
  const fault = schemaFault(prop.schema, value, [prop.name]);
  return fault === null ? null : `This doesn't fit ${withArticle(elementName)}: ${fault}.`;
}

/**
 * What a text field's typing writes: the text, or a number when the prop admits one, the value
 * held was a number and the text reads as one (a stat tile's `value`, a steps element's
 * `current`). Blank is undefined.
 */
export function siteTextValue(prop: SiteCatalogProp, typed: string, held: unknown): unknown {
  if (typed === '') return undefined;
  if (typeof held !== 'number') return typed;
  const choice = prop.schema.anyOf ?? prop.schema.oneOf;
  const admitsNumber =
    Array.isArray(choice) && choice.some((branch) => isRecord(branch) && (branch.type === 'number' || branch.type === 'integer'));
  const number = Number(typed);
  return admitsNumber && typed.trim() !== '' && Number.isFinite(number) ? number : typed;
}
