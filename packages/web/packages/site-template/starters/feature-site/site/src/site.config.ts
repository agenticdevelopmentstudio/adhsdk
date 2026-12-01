import { SiteWorkspacesMenuProvider } from "@adh-sdk/adh/header/workspaces-feed";
import { defineSite } from "@adh-sdk/adh/site";
import type { FrameCopy } from "@adh-sdk/site-template";

import siteCopy from "./content/site/site.json";

// The frame copy content-buildr writes from the site's markdown in adhcontent: the routes
// outside `/` take their title and description from the same words `/` does, so this file
// spells none of its own.
const copy: FrameCopy = siteCopy;

/**
 * Everything this site declares about itself.
 *
 * Every file under `app/` is a mount of shared code that reads this one object, and that
 * is what lets those files be the same bytes in every site in the family: the id, the two
 * SEO strings and the route list used to be spelled inline in each of them. Changing what
 * a mount does is now a change to the shared component, which every site picks up on its
 * next build — there is nothing here for a site to drift on.
 */
export default defineSite({
  id: "__SITE_ID__",
  // Signed in, the header's switcher is the workspace menu on every route (the shared feed's
  // satellite mode: a pick records the family's workspace preference and stays on the page).
  // Here rather than in a layout, because both headers spread `site.shell`: `/`'s
  // (components/header.tsx) and every other route's (the group's MarketingShell).
  providers: SiteWorkspacesMenuProvider,
  seo: {
    title: copy.title ?? copy.name,
    description: copy.description,
    // A placeholder card until this site has its own art. Everything else about the card
    // (icons, canonical, openGraph, twitter) is derived by siteMetadata().
    card: "/site/og.png",
  },
  // Required by defineSite, but not what /sitemap.xml serves: the template's app/sitemap.ts
  // builds it from site/site.json's `sitemap` through frameSitemap (monthly; `/` at 1, the
  // rest at 0.8). Kept equal to that, so the two never disagree; change site.json, then this.
  sitemap: [
    { path: "/", changeFrequency: "monthly", priority: 1 },
    { path: "/privacy", changeFrequency: "monthly", priority: 0.8 },
    { path: "/terms", changeFrequency: "monthly", priority: 0.8 },
  ],
});
