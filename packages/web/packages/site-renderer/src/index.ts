/**
 * @adh-sdk/site-renderer: the ADH Sites page renderer. The root entry does no fetching and no
 * auth; it takes a site document, its data and logs, and draws the page.
 */
export type { SiteBinding, SiteDocument, SiteElement } from './site-document';
export { bindingLiteral, isBinding, isUnfed, resolvePointer, siteBinding, siteDocumentOf } from './site-document';

export type {
  SiteCatalog,
  SiteCatalogElement,
  SiteCatalogProp,
  SiteCatalogRules,
  SiteContainerRule,
  SiteTemplate,
  SiteTone,
} from './catalog';
export { catalogElement, elementName, propDefaults, siteCatalog, siteTemplates } from './catalog';
export { propStarter, starterChildTypes, starterProps, withStarterProps } from './catalog/starters';

export type { SiteMarkdownFault, SiteMarkdownFaultCode } from './catalog/safety';
export {
  SITE_FILE_PATH_PREFIX,
  SITE_LINK_SCHEMES,
  isSafeFileRef,
  isSafeLink,
  isSiteFilePath,
  markdownFaults,
  siteFileName,
} from './catalog/safety';

export { SITE_TONE_TO_FAMILY, siteStatusTone } from './tones';

export type { SiteFileRefResolution } from './sinks';
export { markdownIsSafe, resolveFileRef, siteFileContentUrl, siteSafeHref } from './sinks';

export type { ElementAdapter, ElementContext, RenderChildrenOptions, SiteLinkValue } from './elements';
export { ELEMENT_ADAPTERS, ElementShapeError, SiteMarkdownText } from './elements';

export type { SiteElementPlaceholderProps } from './placeholder';
export { SiteElementPlaceholder } from './placeholder';

export type {
  SiteDataReads,
  SiteEmptyPart,
  SiteRendererColorMode,
  SiteRendererProps,
  SiteRendererSite,
} from './renderer';
export {
  SITE_FILE_LIST_PROPS,
  SITE_FILE_PROPS,
  SiteRenderer,
  siteAwaitedReads,
  siteDataKeyOf,
  siteDataReads,
  siteImageRefs,
  siteLogStreamOf,
  siteReadsData,
} from './renderer';
