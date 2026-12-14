"use client";

// @adh-sdk/adh-sites: the hub's Sites pages — the "Sites" rail level, the list, a site in the
// detail panel, its settings and its layout, and the new site wizard; the same paths as a visitor
// sees them — plus the path grammar, the time wording, and the pure slug, document and
// push-command helpers they share.

export { AdhSitesFeature, type AdhSitesFeatureProps } from "./AdhSitesFeature";
export { AdhSitesVisitorFeature, type AdhSitesVisitorFeatureProps } from "./AdhSitesVisitorFeature";
export { NewSiteWizard, type NewSiteWizardProps } from "./NewSiteWizard";
export { SiteArranger, type SiteArrangerProps } from "./SiteArranger";
export { SiteSettingsPane, type SiteSettingsPaneProps } from "./SiteSettingsPane";
export { SiteDesignPane, type SiteDesignPaneProps } from "./SiteDesignPane";
export { SiteCliPane, type SiteCliPaneProps } from "./SiteCliPane";
export { ArchivedSitesPane } from "./ArchivedSitesPane";
export { SiteDataPane, type SiteDataPaneProps } from "./SiteDataPane";
export { SiteFilesPane, type SiteFilesPaneProps } from "./SiteFilesPane";
export { parseSitesPath, sitesPathOf, type SitesView } from "./sites-path";
export {
  RESERVED_SITE_SLUG_SET,
  SITE_SLUG_MAX,
  SITE_SLUG_PATTERN,
  siteSlugFromTitle,
  siteSlugProblem,
} from "./site-slug";
export {
  addSiteElement,
  canAddSiteElement,
  cloneSiteDocument,
  emptySiteDocument,
  moveSiteElement,
  newSiteElementId,
  removeSiteElement,
  setSiteElementProp,
  shiftSiteElement,
  siteElementAtPointer,
  siteElementDataKey,
  siteElementRows,
  type SiteElementRow,
} from "./site-document-edit";
export { siteCliCommands, sitePushCommands, type SiteCliCommand } from "./site-push-commands";
export {
  agoText,
  lifespanText,
  spanLabel,
  summaryLifespanText,
  untilText,
  type SiteLifespanText,
  type SiteLifespanTone,
} from "./site-time";
