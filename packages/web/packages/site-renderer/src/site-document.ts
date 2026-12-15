/**
 * The site document as stored (adhbackend `lib/sites/document/validate.ts`, and the snapshot's
 * `documentSchema`), with the two helpers the renderer needs to read bindings.
 *
 * The types are loose where the stored document may hold what this SDK does not know yet: an
 * element `type` is any string, so a newer element draws the placeholder instead of failing.
 */

/**
 * A bindable prop's alternative to a literal: a JSON Pointer into the site's data, and optionally
 * the literal shown until that pointer has a value (`$literal`, which passes the prop's own literal
 * schema and is never itself a binding).
 */
export interface SiteBinding {
  $data: string;
  $literal?: unknown;
}

/** One element: its catalog type, its props, and its children's ids when it is a container. */
export interface SiteElement {
  type: string;
  props: Record<string, unknown>;
  /** Present on containers only. */
  children?: string[];
}

/** A whole site document: the ids drawn at the top level, and every element by id. */
export interface SiteDocument {
  schemaVersion: number;
  root: string[];
  elements: Record<string, SiteElement>;
}

function isPlainObject(value: unknown): value is Record<string, unknown> {
  return typeof value === 'object' && value !== null && !Array.isArray(value);
}

/**
 * A stored document (typed `unknown` on the wire) read as a site document when it has the shape of
 * one: an array `root` and an object `elements`. Null otherwise: the site has no page to draw.
 */
export function siteDocumentOf(value: unknown): SiteDocument | null {
  if (!isPlainObject(value)) return null;
  if (!Array.isArray(value.root)) return null;
  if (typeof value.elements !== 'object' || value.elements === null) return null;
  return value as unknown as SiteDocument;
}

/**
 * Whether a value is a binding: an object holding `$data` as a string, and at most `$literal`
 * besides it. Any other key makes it not a binding (the backend refuses it as `bad_binding`).
 */
export function isBinding(value: unknown): value is SiteBinding {
  if (!isPlainObject(value)) return false;
  if (typeof value.$data !== 'string') return false;
  return Object.keys(value).every((key) => key === '$data' || key === '$literal');
}

/** The literal a binding carries beside its pointer, or undefined when it carries none. */
export function bindingLiteral(binding: SiteBinding): unknown {
  return Object.hasOwn(binding, '$literal') ? binding.$literal : undefined;
}

/**
 * Whether a bound value gives way to the binding's literal: absent, null or an empty string. The
 * one rule for it: the renderer draws the literal by it, and an editor starts from what it draws.
 */
export function isUnfed(value: unknown): boolean {
  return value === undefined || value === null || value === '';
}

/**
 * A binding to `pointer` carrying `literal`, or the bare `{ $data }` when the literal is undefined:
 * the one place a binding with a literal is built, so the editor and any other writer agree.
 */
export function siteBinding(pointer: string, literal: unknown): SiteBinding {
  return literal === undefined ? { $data: pointer } : { $data: pointer, $literal: literal };
}

const ARRAY_INDEX_RE = /^(?:0|[1-9][0-9]*)$/;

/**
 * The value at an RFC 6901 JSON Pointer in `data`, or `undefined` when nothing is there.
 *
 * `''` is the whole of `data`. Each token is unescaped (`~1` to `/`, then `~0` to `~`), and walks
 * an object by its own key or an array by a decimal index.
 */
export function resolvePointer(data: unknown, pointer: string): unknown {
  if (pointer === '') return data;
  if (!pointer.startsWith('/')) return undefined;
  let current: unknown = data;
  for (const raw of pointer.slice(1).split('/')) {
    const token = raw.replace(/~1/g, '/').replace(/~0/g, '~');
    if (Array.isArray(current)) {
      if (!ARRAY_INDEX_RE.test(token)) return undefined;
      const index = Number(token);
      if (index >= current.length) return undefined;
      current = current[index];
    } else if (isPlainObject(current)) {
      if (!Object.hasOwn(current, token)) return undefined;
      current = current[token];
    } else {
      return undefined;
    }
  }
  return current;
}
