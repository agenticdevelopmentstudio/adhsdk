/**
 * The site catalog, from the tracked snapshot `site-catalog.json`: a byte-for-byte output of the
 * backend's `siteCatalog()`, written by `tools/sync_site_catalog.py` and never edited here.
 *
 * The interfaces are the backend's (`lib/sites/document/catalog.ts`), loosened where they name the
 * backend's own unions: an element `type` is a string, so a newer snapshot needs no type change.
 */
import catalogJson from './site-catalog.json';
import type { SiteDocument } from '../site-document';

type JsonSchema = Record<string, unknown>;

/** A site tone, as the catalog's status-pill map and the tone props use it. */
export type SiteTone = 'neutral' | 'info' | 'success' | 'warning' | 'danger';

/** One prop of an element, as the catalog lists it. `default` is null when the prop has none. */
export interface SiteCatalogProp {
  name: string;
  description: string;
  required: boolean;
  bindable: boolean;
  default: unknown;
  /** The JSON Schema of the prop's literal (a binding is the alternative where `bindable`). */
  schema: JsonSchema;
}

/** A container's children: how many, and which element types (null: any). */
export interface SiteContainerRule {
  min: number;
  max: number;
  only: string[] | null;
}

export interface SiteCatalogElement {
  type: string;
  group: 'text' | 'media' | 'data' | 'status' | 'layout';
  name: string;
  description: string;
  container: SiteContainerRule | null;
  props: SiteCatalogProp[];
}

export interface SiteCatalogRules {
  maxElements: number;
  maxDepth: number;
  maxChildren: number;
  maxRoot: number;
  maxBytes: number;
  linkSchemes: readonly string[];
  filePathPrefix: string;
  statusPillTones: Readonly<Record<string, SiteTone>>;
}

/** A template: a document and the sample data that fills every pointer it binds. */
export interface SiteTemplate {
  key: string;
  /** The wizard's name for the template. */
  name: string;
  /** The wizard's one-line description. */
  description: string;
  document: SiteDocument;
  /** A value at every pointer `document` binds. */
  sampleData: Record<string, unknown>;
  /**
   * The site a preview stands in for: the document's title and subtitle carry no text and draw
   * the site's, so a gallery passes this to `SiteRenderer` as `site`.
   */
  sampleSite: { title: string; description: string | null };
}

export interface SiteCatalog {
  schemaVersion: 1;
  elements: SiteCatalogElement[];
  documentSchema: JsonSchema;
  templates: SiteTemplate[];
  rules: SiteCatalogRules;
}

/** The catalog snapshot. Shared by every caller: copy before changing anything in it. */
export const siteCatalog: SiteCatalog = catalogJson as unknown as SiteCatalog;

/** The nine templates, in the new-site wizard's order. */
export const siteTemplates: readonly SiteTemplate[] = siteCatalog.templates;

const ELEMENTS_BY_TYPE: ReadonlyMap<string, SiteCatalogElement> = new Map(
  siteCatalog.elements.map((element) => [element.type, element]),
);

const DEFAULTS_BY_TYPE: ReadonlyMap<string, Readonly<Record<string, unknown>>> = new Map(
  siteCatalog.elements.map((element) => {
    const defaults: Record<string, unknown> = {};
    for (const prop of element.props) {
      if (prop.default !== null) defaults[prop.name] = prop.default;
    }
    return [element.type, Object.freeze(defaults)];
  }),
);

const NO_DEFAULTS: Readonly<Record<string, unknown>> = Object.freeze({});

/** The catalog entry for an element type, or undefined for a type the catalog does not know. */
export function catalogElement(type: string): SiteCatalogElement | undefined {
  return ELEMENTS_BY_TYPE.get(type);
}

/** The element's display name (`Chart`), or undefined for an unknown type. */
export function elementName(type: string): string | undefined {
  return ELEMENTS_BY_TYPE.get(type)?.name;
}

/** Each prop's default, by prop name, skipping props whose default is null. Empty for an unknown type. */
export function propDefaults(type: string): Readonly<Record<string, unknown>> {
  return DEFAULTS_BY_TYPE.get(type) ?? NO_DEFAULTS;
}
