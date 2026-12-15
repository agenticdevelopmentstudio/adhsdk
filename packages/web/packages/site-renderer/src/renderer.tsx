'use client';

/**
 * `SiteRenderer`: draws a site document with its data, logs and files. It fetches nothing: a site
 * file's URL is its content address under the host's `fileBase`, or a blob URL the host fetched
 * (`fileUrls`), and a file the host opens itself goes to `onFileOpen`.
 *
 * The walk draws `root` in order. Each element's props take the catalog's defaults, then every
 * top-level binding is resolved against `data`. A binding whose pointer has no value yet (absent,
 * null or an empty string) shows the literal it carries (`$literal`), so text typed beside a data
 * key shows until data arrives; one with no literal leaves the default in place. The element's
 * adapter draws it; containers draw their children back through the same walk, one depth deeper. When an element cannot be drawn, its placeholder names it and
 * why, and the rest of the page still draws.
 *
 * An element whose required props have no value yet (or an image or file link with no file chosen,
 * or a file list holding no files) is an empty part, not a fault: it draws the
 * host's `renderEmptyPart(part)` inside its error boundary, or nothing at all, so a visitor never
 * sees a hole and the package has no words of its own for missing data.
 *
 * The page's heading belongs to the site, not the document: a `title` or `subtitle` with no text
 * draws the `site` prop's title (its slug when the title is blank) or description, and nothing
 * when there is none. That happens before the missing-required check, so a heading with no text is
 * never a placeholder, and renaming a site renames its page.
 *
 * Adapters are plain functions with no hooks, so the whole walk runs synchronously inside this
 * component's render, in document order. That is what makes "drawn twice" well defined: the first
 * placement of an id in document order draws it, and any later one draws the placeholder. Each
 * drawn element also sits in its own error boundary, which catches a component that throws while
 * React renders it.
 */
import { Component, Fragment, useId, type ErrorInfo, type ReactNode } from 'react';
import type { LogTailLine } from '@adh-sdk/ui/blocks/log-tail';
import { cn } from '@adh-sdk/ui/lib/utils';
import { ThemeStyle, themes, type ThemeKey } from '@adh-sdk/themes';
import { catalogElement, elementName, propDefaults, siteCatalog } from './catalog';
import { ELEMENT_ADAPTERS, ElementShapeError, type ElementContext, type RenderChildrenOptions } from './elements';
import { SiteElementPlaceholder } from './placeholder';
import { bindingLiteral, isBinding, resolvePointer, type SiteDocument, type SiteElement } from './site-document';

/** How a site's colours follow the page: forced light or dark, or the page's own (`system`). */
export type SiteRendererColorMode = 'system' | 'light' | 'dark';

/** The site a document belongs to: what a `title` or `subtitle` with no text draws. */
export interface SiteRendererSite {
  title: string;
  /** Drawn by a `title` with no text when `title` is blank. */
  slug?: string;
  /** Drawn by a `subtitle` with no text; null or blank draws nothing. */
  description?: string | null;
}

export interface SiteRendererProps {
  /** The site document, as stored. Never changed. */
  document: SiteDocument;
  /** Each data key's value, as `GET .../data` answers. Bindings resolve against this. */
  data?: Readonly<Record<string, unknown>>;
  /** Each log stream's lines, by stream name. */
  logs?: Readonly<Record<string, readonly LogTailLine[]>>;
  /**
   * Site file paths (`/files/<name>`) to their file ids. Named for ids (it was `files`, path to
   * URL, before file bytes went through the hub), so a host still passing URLs fails to compile.
   */
  fileIds?: Readonly<Record<string, string>>;
  /**
   * Where the site's file content addresses start, through the host's API base: a file's URL is
   * `<fileBase>/files/<id>/content` (`siteFileContentUrl`). Null or absent: a file has a URL only
   * when `fileUrls` holds one.
   */
  fileBase?: string | null;
  /** Blob URLs by file id, for files whose bytes the host fetched itself. They win over `fileBase`. */
  fileUrls?: Readonly<Record<string, string>>;
  /** Each site file's size in bytes, by file id: what a file list shows beside each name. A file
   *  with no size here is listed without one. */
  fileSizes?: Readonly<Record<string, number>>;
  /**
   * Opens a site file by id when a file link is clicked, for a host that fetches the bytes itself.
   * Not given, a file link is a plain link to the file's URL.
   */
  onFileOpen?: ((fileId: string) => void) | null;
  /** A key of `themes` from `@adh-sdk/themes`. Null or unknown: the host page's theme. */
  themeKey?: string | null;
  /** Forces the theme's light or dark variant inside the page; `system` follows the host. */
  colorMode?: SiteRendererColorMode | null;
  /** The site the document belongs to. A `title` with no text draws its title (its slug when the
   *  title is blank), a `subtitle` with no text its description. Absent: they draw nothing. */
  site?: SiteRendererSite | null;
  /** Drawn in place of an element whose required props have no value yet. Not given, an empty
   *  part draws nothing. */
  renderEmptyPart?: ((part: SiteEmptyPart) => ReactNode) | null;
  className?: string;
}

/** An element whose required props have no value yet: what `renderEmptyPart` is given. */
export interface SiteEmptyPart {
  /** The element's id in the document. */
  id: string;
  /** Its catalog type. */
  type: string;
  /** Its catalog name ("Chart"): the host decides what, if anything, a reader is told. */
  name: string;
  /** The required props still without a value, in catalog order. */
  missing: string[];
  /** The JSON Pointers those props are bound to; a missing prop that is not bound adds none. */
  pointers: string[];
  /**
   * Present, and true, when what is missing is a file nobody has chosen yet: an image's `src` or a
   * file link's `file` ({@link SITE_FILE_PROPS}), absent and not bound. A manager is told "No file
   * chosen"; a visitor sees nothing, as for any empty part. Absent otherwise.
   */
  noFile?: true;
  /**
   * Present, and true, when the element is a list of site files holding none yet: a file list
   * whose `files` is empty ({@link SITE_FILE_LIST_PROPS}). A manager is told "No files in this list
   * yet"; a visitor sees nothing. Absent otherwise.
   */
  noFiles?: true;
}

/**
 * The prop that names a site file, by element type. The catalog does not require it, so an image
 * or file link can be saved before its file is chosen, but the element has nothing to draw without
 * it: absent after defaults and bindings, it is an empty part like a missing required prop.
 */
export const SITE_FILE_PROPS: Readonly<Record<string, string>> = Object.freeze({ 'file-link': 'file', image: 'src' });

/**
 * The prop that lists site files, by element type. The catalog requires it, and an empty list is
 * valid, but with no files the element has nothing to draw: it is an empty part, marked
 * `noFiles`.
 */
export const SITE_FILE_LIST_PROPS: Readonly<Record<string, string>> = Object.freeze({ 'file-list': 'files' });

/** Whether the element's file list prop holds an empty list. */
function noFilesListed(type: string, props: Readonly<Record<string, unknown>>): boolean {
  const listProp = Object.hasOwn(SITE_FILE_LIST_PROPS, type) ? SITE_FILE_LIST_PROPS[type] : undefined;
  if (listProp === undefined) return false;
  const value = props[listProp];
  return Array.isArray(value) && value.length === 0;
}

const NO_DATA: Readonly<Record<string, unknown>> = Object.freeze({});
const NO_LOGS: Readonly<Record<string, readonly LogTailLine[]>> = Object.freeze({});
const NO_FILES: Readonly<Record<string, string>> = Object.freeze({});
const NO_SIZES: Readonly<Record<string, number>> = Object.freeze({});
const NO_IDS: readonly string[] = Object.freeze([]);

function isThemeKey(key: string | null | undefined): key is ThemeKey {
  return typeof key === 'string' && Object.hasOwn(themes, key);
}

/** The element's display name: its catalog name, or the raw type when the catalog does not know it. */
function displayName(type: string): string {
  return elementName(type) ?? type;
}

/** Whether a bound value gives way to the binding's literal: absent, null or an empty string. */
function isUnfed(value: unknown): boolean {
  return value === undefined || value === null || value === '';
}

/** Props as the adapter sees them: defaults first, then the document's props with bindings resolved. */
function resolveProps(element: SiteElement, data: Readonly<Record<string, unknown>>): Record<string, unknown> {
  const props: Record<string, unknown> = { ...propDefaults(element.type) };
  const written: unknown = element.props;
  if (typeof written !== 'object' || written === null || Array.isArray(written)) return props;
  for (const [name, value] of Object.entries(written as Record<string, unknown>)) {
    if (isBinding(value)) {
      const resolved = resolvePointer(data, value.$data);
      const literal = bindingLiteral(value);
      // The bound value wins; absent, null or an empty string, the binding's literal shows. With
      // no literal the old rule holds: nothing there leaves the default, anything else passes.
      if (isUnfed(resolved) && literal !== undefined) props[name] = literal;
      else if (resolved !== undefined) props[name] = resolved;
    } else {
      props[name] = value;
    }
  }
  return props;
}

/**
 * A reset key for an element's error boundary that changes only when its resolved props do.
 * `resolveProps` builds a fresh object every render, so the object itself would reset the boundary
 * on every feed tick and re-draw (and re-log) an element that keeps throwing. Props are JSON from the
 * document and the feed, so a serialization captures them; a bigint is written as text, and a value
 * met again (a cycle, or a shared reference) is written as a marker rather than throwing.
 */
function propsResetKey(props: Readonly<Record<string, unknown>>): string {
  const seen = new WeakSet<object>();
  try {
    return JSON.stringify(props, (_name, value: unknown) => {
      if (typeof value === 'bigint') return `${value.toString()}n`;
      if (typeof value === 'object' && value !== null) {
        if (seen.has(value)) return '[seen]';
        seen.add(value);
      }
      return value;
    });
  } catch {
    // A getter or toJSON that throws: no stable key can be had, so keep one fixed key and let the
    // boundary stay failed until the element is drawn afresh.
    return '[unserializable]';
  }
}

/** A string with something other than whitespace in it, or undefined. */
function nonBlank(value: unknown): string | undefined {
  return typeof value === 'string' && value.trim() !== '' ? value : undefined;
}

/** What the site gives a heading element of `type` with no text, or undefined when it gives nothing. */
function siteHeadingText(type: string, site: SiteRendererSite | null): string | undefined {
  if (!site) return undefined;
  if (type === 'title') return nonBlank(site.title) ?? nonBlank(site.slug);
  if (type === 'subtitle') return nonBlank(site.description);
  return undefined;
}

/**
 * A `title` or `subtitle` whose text is absent, null or blank after defaults and bindings takes the
 * site's (`title-falls-back-to-site-title`, `subtitle-falls-back-to-description`). Null when the
 * element is one of the two and the site gives it nothing: it draws nothing. Every other element's
 * props come back as they are.
 */
function withSiteHeading(
  type: string,
  props: Record<string, unknown>,
  site: SiteRendererSite | null,
): Record<string, unknown> | null {
  if (type !== 'title' && type !== 'subtitle') return props;
  const text = props.text;
  if (text !== undefined && text !== null && !(typeof text === 'string' && text.trim() === '')) return props;
  const fallback = siteHeadingText(type, site);
  return fallback === undefined ? null : { ...props, text: fallback };
}

/**
 * The props still absent after defaults and bindings that the element cannot draw without: its
 * required props, in catalog order, then its file prop ({@link SITE_FILE_PROPS}) when the catalog
 * does not already require it.
 */
function missingRequired(type: string, props: Readonly<Record<string, unknown>>): string[] {
  const missing = (catalogElement(type)?.props ?? [])
    .filter((prop) => prop.required && props[prop.name] === undefined)
    .map((prop) => prop.name);
  const fileProp = Object.hasOwn(SITE_FILE_PROPS, type) ? SITE_FILE_PROPS[type] : undefined;
  if (fileProp !== undefined && props[fileProp] === undefined && !missing.includes(fileProp)) missing.push(fileProp);
  return missing;
}

/** Whether the element's file prop is missing and not bound: no file has been chosen for it. */
function noFileChosen(element: SiteElement, type: string, missing: readonly string[]): boolean {
  const fileProp = Object.hasOwn(SITE_FILE_PROPS, type) ? SITE_FILE_PROPS[type] : undefined;
  if (fileProp === undefined || !missing.includes(fileProp)) return false;
  return boundPointers(element, [fileProp]).length === 0;
}

/** The pointers the named props are bound to, in the order given; an unbound prop adds none. */
function boundPointers(element: SiteElement, names: readonly string[]): string[] {
  const written: unknown = element.props;
  if (typeof written !== 'object' || written === null || Array.isArray(written)) return [];
  const props = written as Record<string, unknown>;
  const pointers: string[] = [];
  for (const name of names) {
    const value = props[name];
    if (isBinding(value)) pointers.push(value.$data);
  }
  return pointers;
}

/** Calls the host's `renderEmptyPart` while React renders, so its error boundary catches a throw. */
function SiteEmptyPartNode({
  part,
  render,
}: {
  part: SiteEmptyPart;
  render: (part: SiteEmptyPart) => ReactNode;
}): ReactNode {
  return render(part);
}

/**
 * The top-level data key a binding's pointer names: its first token, unescaped. Null for a pointer
 * that names no key: `""` (the whole data), one not starting with `/`, or one whose first token is
 * empty. A push writes a key, so only a pointer that names one can be fed by a push of its own.
 */
export function siteDataKeyOf(pointer: string): string | null {
  if (!pointer.startsWith('/')) return null;
  const first = pointer.slice(1).split('/')[0]!.replace(/~1/g, '/').replace(/~0/g, '~');
  return first.length > 0 ? first : null;
}

/**
 * The log stream a `log-stream` element shows: its `stream` when written as text, else the
 * catalog's default (`main`), as the element itself resolves it. Null for any other element, and
 * for a stream it cannot show: an empty or non-text name, or a binding (the prop never binds).
 */
export function siteLogStreamOf(element: { type: string; props?: unknown }): string | null {
  if (element.type !== 'log-stream') return null;
  const written =
    typeof element.props === 'object' && element.props !== null && !Array.isArray(element.props)
      ? (element.props as Record<string, unknown>)
      : {};
  const stream = Object.hasOwn(written, 'stream') ? written.stream : propDefaults('log-stream').stream;
  return typeof stream === 'string' && stream.length > 0 ? stream : null;
}

/** What a page reads that a push can feed: its top-level data keys and its log streams. */
export interface SiteDataReads {
  /** The data keys bound by the elements it draws, in page order, each once. */
  keys: string[];
  /** The log streams its log-stream elements show, in page order, each once. */
  streams: string[];
}

/**
 * The data keys and log streams a page reads, from the elements it draws (from `root`, through
 * containers): each top-level prop bound to a pointer that names a key ({@link siteDataKeyOf}),
 * and each log stream ({@link siteLogStreamOf}). The same rules as the parts a host lists the
 * commands for, so "reads data" and "has parts" never disagree.
 */
export function siteDataReads(document: SiteDocument): SiteDataReads {
  return collectReads(document, true);
}

/**
 * What a page waits on before it draws anything of its own: {@link siteDataReads} without the
 * keys bound only by bindings that carry a `$literal`. Such a binding draws its typed text with no
 * data, so a page whose every bound key is covered by a literal is never held unfed. A key also
 * bound without a literal still counts. The one reader is LiveSite's unfed gate.
 */
export function siteAwaitedReads(document: SiteDocument): SiteDataReads {
  return collectReads(document, false);
}

/** The walk behind {@link siteDataReads} and {@link siteAwaitedReads}: `withLiterals` false skips
 *  a binding that carries a `$literal`. */
function collectReads(document: SiteDocument, withLiterals: boolean): SiteDataReads {
  const elements: Readonly<Record<string, unknown>> =
    typeof document.elements === 'object' && document.elements !== null ? document.elements : {};
  const keys = new Set<string>();
  const streams = new Set<string>();
  const seen = new Set<string>();
  const queue: unknown[] = Array.isArray(document.root) ? [...document.root] : [];
  while (queue.length > 0) {
    const id = queue.shift();
    if (typeof id !== 'string' || seen.has(id) || !Object.hasOwn(elements, id)) continue;
    seen.add(id);
    const element = elements[id];
    if (typeof element !== 'object' || element === null || Array.isArray(element)) continue;
    const { type, props, children } = element as Partial<SiteElement>;
    if (typeof type !== 'string') continue;
    const stream = siteLogStreamOf({ type, props });
    if (stream !== null) streams.add(stream);
    if (typeof props === 'object' && props !== null && !Array.isArray(props)) {
      for (const value of Object.values(props)) {
        const key =
          isBinding(value) && (withLiterals || bindingLiteral(value) === undefined)
            ? siteDataKeyOf(value.$data)
            : null;
        if (key !== null) keys.add(key);
      }
    }
    if (Array.isArray(children)) queue.push(...children);
  }
  return { keys: [...keys], streams: [...streams] };
}

/**
 * The file references the page's images show: the resolved `src` of each image element it draws
 * (from `root`, through containers), bindings resolved against `data` as the image will see them,
 * in page order, each once. A host that fetches a site file's bytes itself fetches these as the
 * page loads; a file link is fetched only when it is clicked.
 */
export function siteImageRefs(document: SiteDocument, data: Readonly<Record<string, unknown>>): string[] {
  const elements: Readonly<Record<string, unknown>> =
    typeof document.elements === 'object' && document.elements !== null ? document.elements : {};
  const refs = new Set<string>();
  const seen = new Set<string>();
  // Depth first, a container's children before its next sibling: the order the page draws them.
  const stack: unknown[] = Array.isArray(document.root) ? [...document.root].reverse() : [];
  while (stack.length > 0) {
    const id = stack.pop();
    if (typeof id !== 'string' || seen.has(id) || !Object.hasOwn(elements, id)) continue;
    seen.add(id);
    const element = elements[id];
    if (typeof element !== 'object' || element === null || Array.isArray(element)) continue;
    const { type, children } = element as Partial<SiteElement>;
    if (type === 'image') {
      const src = resolveProps(element as SiteElement, data).src;
      if (typeof src === 'string') refs.add(src);
    }
    if (Array.isArray(children)) stack.push(...[...children].reverse());
  }
  return [...refs];
}

/**
 * Whether a page reads data a push can feed: it reads at least one data key or log stream
 * ({@link siteDataReads}). A page that reads nothing (headings, literal text, images by URL), or
 * binds only the whole data, draws the same whatever key has been pushed.
 */
export function siteReadsData(document: SiteDocument): boolean {
  const reads = siteDataReads(document);
  return reads.keys.length > 0 || reads.streams.length > 0;
}

interface SiteElementBoundaryProps {
  name: string;
  /** A new value lets a boundary that caught an error try its element again. */
  resetKey: unknown;
  children: ReactNode;
}

interface SiteElementBoundaryState {
  failed: boolean;
  resetKey: unknown;
}

/**
 * One element's error boundary: a component that throws draws the placeholder, not a blank page.
 *
 * The one class component here, and a deliberate exception to "functional components only": React
 * offers error boundaries only as classes (`getDerivedStateFromError` / `componentDidCatch` have no
 * hook form). The adh settings overlay's boundary is the same exception.
 */
class SiteElementBoundary extends Component<SiteElementBoundaryProps, SiteElementBoundaryState> {
  state: SiteElementBoundaryState = { failed: false, resetKey: this.props.resetKey };

  static getDerivedStateFromError(): Partial<SiteElementBoundaryState> {
    return { failed: true };
  }

  static getDerivedStateFromProps(
    props: SiteElementBoundaryProps,
    state: SiteElementBoundaryState,
  ): Partial<SiteElementBoundaryState> | null {
    return props.resetKey === state.resetKey ? null : { failed: false, resetKey: props.resetKey };
  }

  componentDidCatch(error: unknown, info: ErrorInfo): void {
    console.error(`site element "${this.props.name}" could not be drawn`, error, info.componentStack);
  }

  render(): ReactNode {
    if (this.state.failed) return <SiteElementPlaceholder name={this.props.name} reason="could not be drawn" />;
    return this.props.children;
  }
}

interface SiteWalk {
  elements: Readonly<Record<string, SiteElement>>;
  data: Readonly<Record<string, unknown>>;
  logs: Readonly<Record<string, readonly LogTailLine[]>>;
  fileIds: Readonly<Record<string, string>>;
  fileBase: string | null;
  fileUrls: Readonly<Record<string, string>>;
  fileSizes: Readonly<Record<string, number>>;
  onFileOpen: ((fileId: string) => void) | null;
  site: SiteRendererSite | null;
  renderEmptyPart: ((part: SiteEmptyPart) => ReactNode) | null;
  /** Ids already drawn in this render, in document order. */
  drawn: Set<string>;
}

/** The element under `id`, or undefined when the document holds none (or holds no object there). */
function elementAt(walk: SiteWalk, id: unknown): SiteElement | undefined {
  if (typeof id !== 'string' || !Object.hasOwn(walk.elements, id)) return undefined;
  const element: unknown = walk.elements[id];
  return typeof element === 'object' && element !== null && !Array.isArray(element)
    ? (element as SiteElement)
    : undefined;
}

/**
 * Keys for a list of ids: how many times the id came before, a colon, then the id, so a repeat
 * still gets a unique key. The count leads and holds no colon, so the key reads back to exactly one
 * (count, id) pair: no id, valid or not, can take another placement's key. (A suffix such as
 * `id~1` could: the catalog's id pattern forbids `~`, but the renderer also draws documents that
 * break it.)
 */
function keyed(ids: readonly string[], draw: (id: string) => ReactNode): ReactNode[] {
  const seen = new Map<string, number>();
  return ids.map((id) => {
    const n = seen.get(id) ?? 0;
    seen.set(id, n + 1);
    const key = `${n}:${id}`;
    return <Fragment key={key}>{draw(id)}</Fragment>;
  });
}

/** Draw one element at `depth` (how many containers enclose it), or its placeholder. */
function drawElement(walk: SiteWalk, id: string, depth: number, panel: boolean): ReactNode {
  const element = elementAt(walk, id);
  if (!element) {
    return <SiteElementPlaceholder name={`Element "${String(id)}"`} reason="not in this document" />;
  }
  const type = typeof element.type === 'string' ? element.type : String(element.type);
  const adapter = Object.hasOwn(ELEMENT_ADAPTERS, type) ? ELEMENT_ADAPTERS[type] : undefined;
  if (!adapter) {
    return <SiteElementPlaceholder name={`Unknown element "${type}"`} reason="not in this catalog" />;
  }
  const name = displayName(type);
  if (walk.drawn.has(id)) return <SiteElementPlaceholder name={name} reason="drawn twice" />;
  walk.drawn.add(id);

  // The backend's rule: a container nested inside `maxDepth` others is too deep.
  if (catalogElement(type)?.container && depth + 1 > siteCatalog.rules.maxDepth) {
    return <SiteElementPlaceholder name={name} reason="nested too deep" />;
  }

  // The heading fallback comes first, so a title or subtitle with no text never reads as missing.
  const props = withSiteHeading(type, resolveProps(element, walk.data), walk.site);
  if (props === null) return null;
  const missing = missingRequired(type, props);
  if (missing.length > 0) {
    // An empty part: the host's node, inside the element's boundary, or nothing at all.
    if (!walk.renderEmptyPart) return null;
    const part: SiteEmptyPart = {
      id,
      type,
      name,
      missing,
      pointers: boundPointers(element, missing),
      ...(noFileChosen(element, type, missing) ? { noFile: true as const } : {}),
    };
    return (
      <SiteElementBoundary name={name} resetKey={`empty:${missing.join(',')}`}>
        <SiteEmptyPartNode part={part} render={walk.renderEmptyPart} />
      </SiteElementBoundary>
    );
  }
  if (noFilesListed(type, props)) {
    // A file list with no files: an empty part too, so a visitor sees nothing and the host says
    // what it likes to a manager. The list prop is never bindable, so no pointer waits on data.
    if (!walk.renderEmptyPart) return null;
    const part: SiteEmptyPart = { id, type, name, missing: [SITE_FILE_LIST_PROPS[type]!], pointers: [], noFiles: true };
    return (
      <SiteElementBoundary name={name} resetKey="empty:no-files">
        <SiteEmptyPartNode part={part} render={walk.renderEmptyPart} />
      </SiteElementBoundary>
    );
  }

  const children = Array.isArray(element.children) ? element.children : NO_IDS;
  const ctx: ElementContext = {
    fileIds: walk.fileIds,
    fileBase: walk.fileBase,
    fileUrls: walk.fileUrls,
    fileSizes: walk.fileSizes,
    onFileOpen: walk.onFileOpen,
    logs: walk.logs,
    children,
    renderChildren: (ids: readonly string[], options?: RenderChildrenOptions) =>
      keyed(ids, (child) => drawElement(walk, child, depth + 1, options?.panel === true)),
    childProps: (child: string) => {
      const childElement = elementAt(walk, child);
      if (!childElement) return undefined;
      const childType = typeof childElement.type === 'string' ? childElement.type : String(childElement.type);
      const resolved = resolveProps(childElement, walk.data);
      // A title or subtitle with no text and no site to fall back on draws nothing, but the
      // document still holds it: its props come back unfilled, never as undefined.
      return withSiteHeading(childType, resolved, walk.site) ?? resolved;
    },
    panel,
  };

  let drawn: ReactNode;
  try {
    drawn = adapter(props, ctx);
  } catch (error) {
    if (error instanceof ElementShapeError) return <SiteElementPlaceholder name={name} reason={error.message} />;
    console.error(`site element "${name}" could not be drawn`, error);
    return <SiteElementPlaceholder name={name} reason="could not be drawn" />;
  }
  return (
    <SiteElementBoundary name={name} resetKey={propsResetKey(props)}>
      {drawn}
    </SiteElementBoundary>
  );
}

export function SiteRenderer({
  document,
  data = NO_DATA,
  logs = NO_LOGS,
  fileIds = NO_FILES,
  fileBase = null,
  fileUrls = NO_FILES,
  fileSizes = NO_SIZES,
  onFileOpen = null,
  themeKey,
  colorMode,
  site = null,
  renderEmptyPart = null,
  className,
}: SiteRendererProps) {
  // The id names the scope in a CSS selector, so keep it to characters that need no escaping.
  const scopeId = useId().replace(/[^A-Za-z0-9_-]/g, '');
  const scope = `[data-site-scope="${scopeId}"]`;
  const elements =
    typeof document.elements === 'object' && document.elements !== null ? document.elements : {};
  const root = Array.isArray(document.root) ? document.root : NO_IDS;
  const walk: SiteWalk = {
    elements,
    data,
    logs,
    fileIds,
    fileBase,
    fileUrls,
    fileSizes,
    onFileOpen,
    site,
    renderEmptyPart,
    drawn: new Set(),
  };
  return (
    <>
      {isThemeKey(themeKey) ? <ThemeStyle theme={themeKey} scope={scope} colorMode={colorMode ?? 'system'} /> : null}
      <div data-site-scope={scopeId} className={cn('flex flex-col gap-4 text-apt-text', className)}>
        {keyed(root, (id) => drawElement(walk, id, 0, false))}
      </div>
    </>
  );
}
