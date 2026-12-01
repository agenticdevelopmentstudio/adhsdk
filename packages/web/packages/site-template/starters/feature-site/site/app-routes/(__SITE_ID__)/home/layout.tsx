import type { Metadata } from "next";
import type { ReactNode } from "react";
import { HomeGate } from "@adh-sdk/auth";
import site from "@/site.config";

// `/home` is the entry point every cross-site link names: the header's "Home", the SSO return
// target and the registry's post-login landing. The site has no workspace yet, so the page is a
// coming-soon placeholder, but it is still a signed-in page: gated here, so a visitor goes through
// hub sign-in and comes back to it. HomeGate is provider-less — the AuthProvider lives in the
// group's MarketingShell. Gated, so keep it out of search indexes.
export const metadata: Metadata = { robots: { index: false, follow: false } };

// A site that owns its own `/login` sends an unauthenticated visitor THERE rather than out through
// the cross-site SSO flow, and declares `homeGate` to say so; see SiteDefinition.homeGate for the
// one that does. Defaulted here rather than inside `defineSite` on purpose: `app/robots.ts` and
// `app/sitemap.ts` import the same config and render no UI, and resolving the default in the config
// would put @adh-sdk/auth's module graph — a token store and a refresh timer at module
// scope — behind both of them. Read once at module scope, so the component identity is stable and
// React never remounts the tree below on a re-render.
const Gate = site.homeGate ?? HomeGate;

export default function HomeLayout({
  children,
}: {
  children: ReactNode;
}): ReactNode {
  return <Gate>{children}</Gate>;
}
