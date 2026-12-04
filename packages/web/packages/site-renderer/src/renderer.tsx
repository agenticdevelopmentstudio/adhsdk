'use client';

/**
 * `SiteRenderer`: draws a site document with its data, logs and files. It fetches nothing.
 *
 * The walk draws `root` in order. Each element's props take the catalog's defaults, then every
 * top-level binding is resolved against `data` (a binding that resolves to nothing leaves the
 * default in place). The element's adapter draws it; containers draw their children back through
 * the same walk, one depth deeper. When an element cannot be drawn, its placeholder names it and
 * why, and the rest of the page still draws.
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
import { isBinding, resolvePointer, type SiteDocument, type SiteElement } from './site-document';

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
  /** Site file paths to their presigned URLs. */
  files?: Readonly<Record<string, string>>;
  /** A key of `themes` from `@adh-sdk/themes`. Null or unknown: the host page's theme. */
  themeKey?: string | null;
  /** Forces the theme's light or dark variant inside the page; `system` follows the host. */
  colorMode?: SiteRendererColorMode | null;
  /** The site the document belongs to. A `title` with no text draws its title (its slug when the
   *  title is blank), a `subtitle` with no text its description. Absent: they draw nothing. */
  site?: SiteRendererSite | null;
  className?: string;
}

const NO_DATA: Readonly<Record<string, unknown>> = Object.freeze({});
const NO_LOGS: Readonly<Record<string, readonly LogTailLine[]>> = Object.freeze({});
const NO_FILES: Readonly<Record<string, string>> = Object.freeze({});
const NO_IDS: readonly string[] = Object.freeze([]);

function isThemeKey(key: string | null | undefined): key is ThemeKey {
  return typeof key === 'string' && Object.hasOwn(themes, key);
}

/** The element's display name: its catalog name, or the raw type when the catalog does not know it. */
function displayName(type: string): string {
  return elementName(type) ?? type;
}

/** Props as the adapter sees them: defaults first, then the document's props with bindings resolved. */
function resolveProps(element: SiteElement, data: Readonly<Record<string, unknown>>): Record<string, unknown> {
  const props: Record<string, unknown> = { ...propDefaults(element.type) };
  const written: unknown = element.props;
  if (typeof written !== 'object' || written === null || Array.isArray(written)) return props;
  for (const [name, value] of Object.entries(written as Record<string, unknown>)) {
    if (isBinding(value)) {
      const resolved = resolvePointer(data, value.$data);
      if (resolved !== undefined) props[name] = resolved;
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

/** The first required prop still absent after defaults and bindings, or undefined. */
function missingRequired(type: string, props: Readonly<Record<string, unknown>>): string | undefined {
  return catalogElement(type)?.props.find((prop) => prop.required && props[prop.name] === undefined)?.name;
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
  files: Readonly<Record<string, string>>;
  site: SiteRendererSite | null;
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
  if (missingRequired(type, props) !== undefined) {
    return <SiteElementPlaceholder name={name} reason="waiting for data" />;
  }

  const children = Array.isArray(element.children) ? element.children : NO_IDS;
  const ctx: ElementContext = {
    files: walk.files,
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
  files = NO_FILES,
  themeKey,
  colorMode,
  site = null,
  className,
}: SiteRendererProps) {
  // The id names the scope in a CSS selector, so keep it to characters that need no escaping.
  const scopeId = useId().replace(/[^A-Za-z0-9_-]/g, '');
  const scope = `[data-site-scope="${scopeId}"]`;
  const elements =
    typeof document.elements === 'object' && document.elements !== null ? document.elements : {};
  const root = Array.isArray(document.root) ? document.root : NO_IDS;
  const walk: SiteWalk = { elements, data, logs, files, site, drawn: new Set() };
  return (
    <>
      {isThemeKey(themeKey) ? <ThemeStyle theme={themeKey} scope={scope} colorMode={colorMode ?? 'system'} /> : null}
      <div data-site-scope={scopeId} className={cn('flex flex-col gap-4 text-apt-text', className)}>
        {keyed(root, (id) => drawElement(walk, id, 0, false))}
      </div>
    </>
  );
}
