"use client";

// The SIGN-IN SETTINGS as their settings panel reads and writes them: one shape, three locations.
//
//   admin site   GET|PUT /api/system/sign-in-settings/admin    (operators only)
//   hub site     GET|PUT /api/system/sign-in-settings/hub      (operators only)
//   an ecosystem GET|PUT /api/ecosystem/auth-settings/:id      (that ecosystem's admins)
//
// Each answers the policy in camelCase. Each PUT is a partial patch of the same fields; a refused
// write (403, or 409 for the Operators realm's lockout guard) throws, so a panel shows it and
// never reports it saved. This is the write side; a sign-in page reads the public
// `GET /auth/sign-in-settings` instead (`readSignInSettings` in `@adh-sdk/auth/client`).

import { authedJson } from "../http";
import { compact, enc } from "../client-helpers";
import type { AuthSettings } from "../ecosystems/ecosystems";

/** Whose sign-in settings: a platform location (the admin or hub site), or one ecosystem. */
export type SignInSettingsLocation = { location: "admin" | "hub" } | { ecosystemId: string };

/** The stored policy: the ecosystem auth settings' fields, plus a switch each for passkey and
 *  token sign-in. `allowedProviders` null = every configured provider. */
export interface SignInSettingsPolicy extends AuthSettings {
  passkeyEnabled: boolean;
  tokenEnabled: boolean;
}

/** The route a location's settings live at. */
export function signInSettingsPath(where: SignInSettingsLocation): string {
  return "location" in where
    ? `/api/system/sign-in-settings/${enc(where.location)}`
    : `/api/ecosystem/auth-settings/${enc(where.ecosystemId)}`;
}

/** A stable cache id for a location: one entry each, never shared between two of them. */
export function signInSettingsCacheId(where: SignInSettingsLocation): string {
  return "location" in where ? `location:${where.location}` : `ecosystem:${where.ecosystemId}`;
}

/** The react-query key the OAuth page (`AuthenticationPane` in `@adh-sdk/adh-admin`) reads a
 *  platform location's sign-in settings under. Shared here so the sign-in settings panel
 *  (`@adh-sdk/ecosystem-config`), which edits them, can invalidate it on save. */
export const signInSettingsQueryKey = (location: "admin" | "hub") =>
  ["admin", "sign-in-settings", location] as const;

interface PolicyWire {
  signupMode: SignInSettingsPolicy["signupMode"];
  loginEnabled: boolean;
  passwordEnabled: boolean;
  passkeyEnabled?: boolean;
  tokenEnabled?: boolean;
  allowedProviders?: string[] | null;
  loginAllowedEmails?: string[] | null;
}

/** An answer as the policy. A backend that predates the passkey and token columns reads as
 *  today's customer-realm behaviour: passkey on, token off. */
const toPolicy = (w: PolicyWire): SignInSettingsPolicy => ({
  signupMode: w.signupMode,
  loginEnabled: w.loginEnabled,
  passwordEnabled: w.passwordEnabled,
  passkeyEnabled: w.passkeyEnabled ?? true,
  tokenEnabled: w.tokenEnabled ?? false,
  allowedProviders: w.allowedProviders ?? null,
  loginAllowedEmails: w.loginAllowedEmails ?? null,
});

export const signInSettingsApi = {
  async read(where: SignInSettingsLocation): Promise<SignInSettingsPolicy> {
    return toPolicy(await authedJson<PolicyWire>(signInSettingsPath(where)));
  },

  /** A partial patch; undefined keys are dropped, an explicit null is kept. Answers the
   *  effective policy after the write. */
  async update(where: SignInSettingsLocation, patch: Partial<SignInSettingsPolicy>): Promise<SignInSettingsPolicy> {
    return toPolicy(
      await authedJson<PolicyWire>(signInSettingsPath(where), {
        method: "PUT",
        body: JSON.stringify(compact(patch)),
      }),
    );
  },
};
