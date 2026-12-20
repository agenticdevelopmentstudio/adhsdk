"use client";

import { useMemo, type ReactElement, type ReactNode } from "react";
import { SignInSettingsPane } from "@adh-sdk/ecosystem-config";
import { useProviders } from "@adh-sdk/adh-admin-api/auth-config";

/**
 * One platform location's sign-in settings: a thin wrapper of the one sign-in settings panel
 * (`SignInSettingsPane` in `@adh-sdk/ecosystem-config`, which an ecosystem's
 * ClientAuthSettingsPane wraps too), pointed at `/system/sign-in-settings/<location>`. The
 * providers it can switch are the platform's configured identity providers.
 */
function LocationSignInSettingsPane({
  location,
  help,
}: {
  location: "admin" | "hub";
  help?: ReactNode;
}): ReactElement {
  const providersQ = useProviders();
  const providers = useMemo(
    () => providersQ.data?.map((p) => ({ slug: p.slug, name: p.name })),
    [providersQ.data],
  );
  return (
    <SignInSettingsPane
      where={{ location }}
      providers={providers}
      providersError={providersQ.data === undefined ? (providersQ.error?.message ?? null) : null}
      help={help}
    />
  );
}

/** The admin site's sign-in settings: `/system/sign-in-settings/admin`. */
export function AdminSignInSettingsPane({ help }: { help?: ReactNode } = {}): ReactElement {
  return <LocationSignInSettingsPane location="admin" help={help} />;
}
AdminSignInSettingsPane.displayName = "SignInSettingsPane(admin)";

/** The hub site's sign-in settings: `/system/sign-in-settings/hub`. */
export function HubSignInSettingsPane({ help }: { help?: ReactNode } = {}): ReactElement {
  return <LocationSignInSettingsPane location="hub" help={help} />;
}
HubSignInSettingsPane.displayName = "SignInSettingsPane(hub)";
