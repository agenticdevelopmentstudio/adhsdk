/**
 * Starter values: what a freshly added element holds so that it saves as it is. Every required prop
 * the catalog gives no default gets a short value here that passes the prop's literal schema and
 * that the user is meant to change; a container the catalog says needs children starts with the
 * fewest it allows.
 *
 * The same values fill a required prop the user emptied, when the document is saved, so an emptied
 * field never turns into a "needs the prop" error. Only required props are filled that way; an
 * optional prop left empty stays empty. A starter here may also name an optional prop where a bare
 * element would read badly (a section's title, which labels an accordion panel), but that one is
 * only placed on a fresh element.
 *
 * An image's `src` and a file link's `file` are not required and have no starter: the element is
 * saved with no file chosen, and the renderer treats it as an empty part until one is. A file
 * list starts with no files, which is also an empty part until the first is added.
 *
 * Every value handed out is a fresh copy, so no two elements share an array or object.
 */
import { catalogElement, propDefaults } from './index';

const STARTERS: Readonly<Record<string, Readonly<Record<string, unknown>>>> = {
  description: { text: 'Write a short description here.' },
  heading: { text: 'Heading' },
  markdown: { content: 'Write **Markdown** here.' },
  callout: { text: 'A note for readers.' },
  code: { code: 'echo "hello"' },
  list: { items: ['First item', 'Second item'] },
  image: { alt: 'Describe the image' },
  'link-list': { links: [{ label: 'Example link', url: 'https://example.com' }] },
  'file-list': { files: [] },
  'stat-tile': { label: 'Label', value: 0 },
  table: { columns: [{ key: 'name', label: 'Name' }], rows: [{ name: 'First row' }] },
  'key-value': { items: { Key: 'Value' } },
  badge: { text: 'New' },
  timeline: { events: [{ time: 'Today', text: 'Something happened' }] },
  chart: { kind: 'line', labels: ['A', 'B', 'C'], series: [{ name: 'Series', values: [1, 2, 3] }] },
  'progress-bar': { progress: { done: 1, total: 3 } },
  checklist: { items: [{ text: 'First task', status: 'pending' }] },
  'phase-card': { title: 'Phases', items: [{ text: 'First phase', status: 'pending' }] },
  'status-pill': { status: 'pending' },
  steps: { steps: ['Start', 'Finish'], current: 0 },
  alert: { text: 'Something needs attention.' },
  section: { title: 'Section' },
  footer: { text: 'Footer text' },
};

/** The element type a container's starter children take when its rule allows any type. */
const ANY_CHILD_TYPE = 'description';

function fresh<T>(value: T): T {
  return JSON.parse(JSON.stringify(value)) as T;
}

/**
 * The starter of one prop of an element type, a fresh copy: its starter value, else its catalog
 * default. Undefined when it has neither (an optional prop, or a type the catalog does not know).
 */
export function propStarter(type: string, name: string): unknown {
  const starters = STARTERS[type];
  if (starters !== undefined && Object.hasOwn(starters, name)) return fresh(starters[name]);
  const defaults = propDefaults(type);
  return Object.hasOwn(defaults, name) ? fresh(defaults[name]) : undefined;
}

/**
 * The props a freshly added element of `type` holds, a fresh object: the catalog's non-null
 * defaults, then the starters. Empty for a type the catalog does not know.
 */
export function starterProps(type: string): Record<string, unknown> {
  return fresh({ ...propDefaults(type), ...(STARTERS[type] ?? {}) });
}

/**
 * The children a freshly added container of `type` starts with, as element types: as many as its
 * rule's `min`, each of the first type its `only` allows (or a description when any type will do).
 * Empty for an element that is not a container or needs no children.
 */
export function starterChildTypes(type: string): string[] {
  const rule = catalogElement(type)?.container;
  if (!rule || rule.min <= 0) return [];
  const childType = rule.only?.[0] ?? ANY_CHILD_TYPE;
  return Array.from({ length: rule.min }, () => childType);
}

/**
 * The element's props with every required prop that is absent filled with its starter
 * ({@link propStarter}): what a save stores in place of a field the user emptied. The same object
 * when nothing was missing, so a caller can tell by identity.
 */
export function withStarterProps(type: string, props: Readonly<Record<string, unknown>>): Record<string, unknown> {
  let filled: Record<string, unknown> | null = null;
  for (const prop of catalogElement(type)?.props ?? []) {
    if (!prop.required || Object.hasOwn(props, prop.name)) continue;
    const starter = propStarter(type, prop.name);
    if (starter === undefined) continue;
    filled ??= { ...props };
    filled[prop.name] = starter;
  }
  return filled ?? (props as Record<string, unknown>);
}
