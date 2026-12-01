"use client";

// @adh-sdk/adh-sites: the hub's Sites pages — the "Sites" rail level, the list, a site in the
// detail panel and its settings — plus the path grammar and the time wording they share.

export { AdhSitesFeature, type AdhSitesFeatureProps } from "./AdhSitesFeature";
export { parseSitesPath, sitesPathOf, type SitesView } from "./sites-path";
export {
  agoText,
  lifespanText,
  spanLabel,
  untilText,
  type SiteLifespanText,
  type SiteLifespanTone,
} from "./site-time";
