/**
 * Every route but `/`: the legal pages (/privacy, /terms), the signed-in /home and the SSO
 * callback (/auth/callback), under the family's own chrome, inside the site template's document.
 *
 * `/` is the template's frame and wears none of this. The template owns `<html>` and `<body>`, so
 * this group mounts only the body's chrome: `MarketingShell` is the help, auth, header and footer
 * chain, and `<AdhThemeStyle/>` brings the theme tokens and the pre-paint appearance script. The
 * arrangement is the hub's `(hub)` group.
 *
 * `<AppearanceScope/>` (the themes package's) keeps the reader's appearance preferences (the
 * `dark` class and the `data-*` attributes that pre-paint writes on `<html>`) to these routes: it
 * applies them on a client navigation in from `/`, where the pre-paint never runs, and clears them
 * on the way back. While it is unmounted the store leaves `<html>` alone, so an OS colour-scheme
 * flip or a sign-in that resolves after the reader left cannot paint `/` either.
 *
 * The wrapper `div.adh-__SITE_ID__` scopes this group's stylesheet (__SITE_ID__.css); it is
 * `display: contents`, so it adds no box to the shell's layout.
 *
 * Metadata: the template's root layout names the site from the landing copy for `/`. These pages
 * take their title, description and social card from `site.config.ts`.
 */
import type { Metadata } from "next";
import type { ReactNode } from "react";

import { MarketingShell } from "@adh-sdk/adh/marketing";
import { AdhThemeStyle } from "@adh-sdk/adh/server";
import { siteMetadata } from "@adh-sdk/adh-registry/seo";
import { AppearanceScope } from "@adh-sdk/themes/appearance-store";

import site from "@/site.config";

import "./__SITE_ID__.css";

export const metadata: Metadata = siteMetadata(site.id, site.seo);

export default function __SITE_PASCAL__Layout({ children }: { children: ReactNode }): ReactNode {
  return (
    <>
      <AdhThemeStyle />
      <AppearanceScope />
      <MarketingShell {...site.shell}>
        <div className="adh-__SITE_ID__">{children}</div>
      </MarketingShell>
    </>
  );
}
