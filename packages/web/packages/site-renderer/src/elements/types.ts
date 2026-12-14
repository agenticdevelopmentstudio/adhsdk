/**
 * The contract between the renderer and its element adapters, and the shape checks every adapter
 * runs on its props before it draws anything.
 *
 * An adapter receives props already resolved: bindings replaced by their data, and every prop the
 * document left out filled with the catalog's default. It still checks the shape of each value it
 * reads, because a bound value is whatever the site's data holds, and throws `ElementShapeError`
 * when one is wrong. The renderer catches it and draws the placeholder with the reason.
 */
import type { ReactNode } from 'react';
import type { LogTailLine } from '@adh-sdk/ui/blocks/log-tail';
import type { SiteTone } from '../catalog';

/** How a container asks the renderer to draw its children. */
export interface RenderChildrenOptions {
  /**
   * Draw each child as a panel of the container (an accordion's sections): the child's own title
   * is the container's label for it, so the child leaves it out. The child sees `ctx.panel`.
   */
  panel?: boolean;
}

/** What an adapter may read besides its own props. */
export interface ElementContext {
  /** Site file paths (`/files/<name>`, or the bare name) to their file ids. */
  fileIds: Readonly<Record<string, string>>;
  /** Where the site's file content addresses start (`SiteRendererProps.fileBase`), or null. */
  fileBase: string | null;
  /** Blob URLs by file id (`SiteRendererProps.fileUrls`). */
  fileUrls: Readonly<Record<string, string>>;
  /** Each site file's size in bytes, by file id (`SiteRendererProps.fileSizes`). */
  fileSizes: Readonly<Record<string, number>>;
  /** Opens a site file by id (`SiteRendererProps.onFileOpen`), or null when the host gave none. */
  onFileOpen: ((fileId: string) => void) | null;
  /** Each log stream's lines, by stream name. */
  logs: Readonly<Record<string, readonly LogTailLine[]>>;
  /** This element's child ids, in order. Empty for an element that is not a container. */
  children: readonly string[];
  /**
   * Draw child ids through the renderer's walk, one depth deeper. The returned nodes are keyed by
   * the renderer. An adapter never walks the document itself.
   */
  renderChildren(ids: readonly string[], options?: RenderChildrenOptions): ReactNode[];
  /**
   * A child's props, resolved the way the child's adapter will see them (defaults and bindings
   * applied, and a title or subtitle with no text filled from the site), or undefined only for an
   * id the document does not hold. A child that draws nothing, such as a title with no text and no
   * site, still returns its props, unfilled. A container reads it to label its children, as an
   * accordion titles each panel by its section's `title`.
   */
  childProps(id: string): Readonly<Record<string, unknown>> | undefined;
  /** This element is drawn as a container's panel (see `RenderChildrenOptions.panel`). */
  panel: boolean;
}

/** Draws one element type from its resolved props. */
export type ElementAdapter = (props: Readonly<Record<string, unknown>>, ctx: ElementContext) => ReactNode;

/** A prop holds a value of the wrong shape. The message is the short reason the placeholder shows. */
export class ElementShapeError extends Error {
  constructor(reason: string) {
    super(reason);
    this.name = 'ElementShapeError';
  }
}

export function isPlainObject(value: unknown): value is Record<string, unknown> {
  return typeof value === 'object' && value !== null && !Array.isArray(value);
}

/** A required string prop. */
export function requireString(props: Readonly<Record<string, unknown>>, name: string): string {
  const value = props[name];
  if (typeof value !== 'string') throw new ElementShapeError(`${name} must be text`);
  return value;
}

/** An optional string prop: undefined when absent or null. */
export function optionalString(props: Readonly<Record<string, unknown>>, name: string): string | undefined {
  const value = props[name];
  if (value === undefined || value === null) return undefined;
  if (typeof value !== 'string') throw new ElementShapeError(`${name} must be text`);
  return value;
}

/** An optional boolean prop, with the value to use when it is absent. */
export function booleanProp(props: Readonly<Record<string, unknown>>, name: string, fallback: boolean): boolean {
  const value = props[name];
  if (value === undefined || value === null) return fallback;
  if (typeof value !== 'boolean') throw new ElementShapeError(`${name} must be true or false`);
  return value;
}

/** A required finite number prop. */
export function requireNumber(props: Readonly<Record<string, unknown>>, name: string): number {
  const value = props[name];
  if (typeof value !== 'number' || !Number.isFinite(value)) throw new ElementShapeError(`${name} must be a number`);
  return value;
}

/** A required array prop. */
export function requireArray(props: Readonly<Record<string, unknown>>, name: string): unknown[] {
  const value = props[name];
  if (!Array.isArray(value)) throw new ElementShapeError(`${name} must be a list`);
  return value;
}

/** A required object prop (not an array). */
export function requireObject(props: Readonly<Record<string, unknown>>, name: string): Record<string, unknown> {
  const value = props[name];
  if (!isPlainObject(value)) throw new ElementShapeError(`${name} must be an object`);
  return value;
}

/** A required array of strings. */
export function requireStringArray(props: Readonly<Record<string, unknown>>, name: string): string[] {
  const list = requireArray(props, name);
  for (const item of list) {
    if (typeof item !== 'string') throw new ElementShapeError(`${name} must be a list of text`);
  }
  return list as string[];
}

/** A prop that must be one of a fixed set of words. */
export function requireEnum<T extends string>(
  props: Readonly<Record<string, unknown>>,
  name: string,
  allowed: readonly T[],
): T {
  const value = props[name];
  if (typeof value !== 'string' || !(allowed as readonly string[]).includes(value)) {
    throw new ElementShapeError(`${name} must be one of ${allowed.join(', ')}`);
  }
  return value as T;
}

/** The array's items, each checked to be an object. */
export function objectItems(list: unknown[], name: string): Record<string, unknown>[] {
  for (const item of list) {
    if (!isPlainObject(item)) throw new ElementShapeError(`${name} must be a list of objects`);
  }
  return list as Record<string, unknown>[];
}

/** A link object `{ label, url, note? }`, as `link-list`, `alert.link` and `footer.links` hold. */
export interface SiteLinkValue {
  label: string;
  url: string;
  note?: string;
}

/** Check one link object. */
export function linkValue(value: unknown, name: string): SiteLinkValue {
  if (!isPlainObject(value)) throw new ElementShapeError(`${name} must be a link object`);
  const { label, url, note } = value;
  if (typeof label !== 'string' || typeof url !== 'string') {
    throw new ElementShapeError(`${name} needs a label and a url`);
  }
  if (note !== undefined && note !== null && typeof note !== 'string') {
    throw new ElementShapeError(`${name} note must be text`);
  }
  return typeof note === 'string' ? { label, url, note } : { label, url };
}

/** A scalar shown as text: a table cell or a key/value value. Null shows as a dash. */
export function scalarText(value: unknown, name: string): string {
  if (value === null || value === undefined) return '—';
  if (typeof value === 'string') return value;
  if (typeof value === 'number') return value.toLocaleString();
  if (typeof value === 'boolean') return value ? 'yes' : 'no';
  throw new ElementShapeError(`${name} must hold text, numbers, true/false or null`);
}

/** The site tones, in the catalog's order. */
export const SITE_TONES: readonly SiteTone[] = ['neutral', 'info', 'success', 'warning', 'danger'];
