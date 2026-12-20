"use client";

import type { ReactNode } from "react";

import { useResourceItemQuery } from "@adh-sdk/data";
import { clientAuthApi, type EcosystemClientAuth } from "@adh-sdk/data/ecosystem-config";
import { ECOSYSTEM_CLIENT_AUTH_KEY } from "./first-read";
import { SignInSettingsPane } from "./SignInSettingsPane";

// The cache key lives in first-read.ts, which the idle warmer reads too.
export { ECOSYSTEM_CLIENT_AUTH_KEY };

/**
 * An ecosystem's sign-in settings (Users ▸ Authentication): how the ecosystem's customers sign in
 * to the apps built on it. A thin wrapper of {@link SignInSettingsPane}, the one sign-in settings
 * panel, pointed at `/ecosystem/auth-settings/:ecosystemId`. Login registrations are not here:
 * each application has its own, in its detail (Mike, 2026-09-30).
 *
 * The providers the ecosystem can switch on are the platform's configured providers, read from the
 * ecosystem's client auth (`/v1/ecosystems/:id?include[]=client_auth`), the same cached entry the
 * idle warmer fills. The settings themselves are read and written through the sign-in settings API.
 */
export function ClientAuthSettingsPane({
  ecosystemId,
  help,
  signupListHref,
}: {
  ecosystemId?: string;
  /** Unused: the breadcrumb names the pane. Kept for the ScopedPane prop shape. */
  title?: ReactNode;
  help?: ReactNode;
  /** Where the Sign-up list pane is, for the link beside the switch. */
  signupListHref?: string;
}) {
  const { item: clientAuth, error } = useResourceItemQuery<EcosystemClientAuth>(
    ECOSYSTEM_CLIENT_AUTH_KEY,
    ecosystemId ?? null,
    clientAuthApi.ecosystem,
  );
  return (
    <SignInSettingsPane
      where={ecosystemId ? { ecosystemId } : null}
      providers={clientAuth?.providers}
      providersError={error}
      help={help}
      signupListHref={signupListHref}
    />
  );
}
