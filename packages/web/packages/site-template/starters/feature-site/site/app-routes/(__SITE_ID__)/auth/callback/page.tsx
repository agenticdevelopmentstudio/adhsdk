import type { Metadata } from "next";
import type { ReactNode } from "react";
import { AuthCallback } from "@adh-sdk/auth";
import site from "@/site.config";

// A hop in a sign-in, never a page to land on from a search: kept out of every index, the
// way the template's own callback is.
export const metadata: Metadata = { robots: { index: false, follow: false } };

/**
 * Cross-site SSO callback. The shared <AuthCallback> exchanges the one-time
 * `#code` the authorization server returns for a session, then redirects to the
 * stashed returnTo — the page the visitor started from. The `/` fallback fires
 * only when no returnTo was stashed (e.g. the silent-probe bounce), where a
 * forced `/home` would shove an anonymous visitor into a login they never asked
 * for.
 *
 * The site that HOSTS the authorization server has a fuller exchange to run
 * against its own auth context and declares `authCallback`; see
 * SiteDefinition.authCallback. A ReactNode rather than a component, because the
 * two take different props — so there is nothing for this file to pass.
 */
export default function AuthCallbackPage(): ReactNode {
  return site.authCallback ?? <AuthCallback clientId="adh" redirectTo="/" />;
}
