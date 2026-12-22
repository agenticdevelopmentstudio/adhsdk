"use client";

import type { ReactNode } from "react";

import { useResourceItemQuery, useResourceItemWriter } from "@adh-sdk/data";
import { useToolkitQueryClient } from "@adh-sdk/data/query";
import {
  signInSettingsApi,
  signInSettingsCacheId,
  signInSettingsQueryKey,
  signupListApi,
  type AuthProviderChoice,
  type SignInSettingsLocation,
  type SignInSettingsPolicy,
} from "@adh-sdk/data/ecosystem-config";
import { ErrorText } from "@adh-sdk/ui/components/error-text";
import { DetailsPane, useReportBusy, useSettingsDraft, type DetailsSection } from "@adh-sdk/resource";
import { ClientAuthPolicyFields } from "./ClientAuthFields";
import {
  ALLOW_LIST_NOT_SAVED,
  allowListDropped,
  allowListTurnedOn,
  policyPatch,
  samePolicy,
} from "./client-auth-model";

/** The cache key every location's sign-in settings are read under (one entry per location, by
 *  `signInSettingsCacheId`). */
export const SIGN_IN_SETTINGS_KEY = "sign-in-settings";

const asDraft = (p: SignInSettingsPolicy): SignInSettingsPolicy => p;
const loadBy = (cacheId: string): Promise<SignInSettingsPolicy> => {
  const sep = cacheId.indexOf(":");
  const kind = cacheId.slice(0, sep);
  const value = cacheId.slice(sep + 1);
  return signInSettingsApi.read(
    kind === "location" ? { location: value as "admin" | "hub" } : { ecosystemId: value },
  );
};

/**
 * THE sign-in settings panel: one location's sign-in settings (the admin site's, the hub site's,
 * or one ecosystem's), one control per sign-in method (email and password, passkey, token, each
 * OAuth provider), sign-in on or off, and the sign-up mode (signups and invitations). One
 * implementation for every location; each location's pane is a thin wrapper that names `where`
 * and supplies the providers that location can switch.
 *
 * Reads and writes the location's own API (`signInSettingsApi`): `/system/sign-in-settings/admin`,
 * `/system/sign-in-settings/hub`, or `/ecosystem/auth-settings/:id`. Never a feature flag. A save
 * sends only the fields that changed. A refused save (403, or 409 from the Operators realm's
 * lockout guard) throws, so the pane's bar shows the refusal and never "Saved.".
 *
 * "Who can sign in" (the sign-up list switch) is an ecosystem's alone, so only an ecosystem's
 * panel draws it.
 */
export function SignInSettingsPane({
  where,
  providers,
  providersError,
  help,
  signupListHref,
}: {
  where: SignInSettingsLocation | null;
  /** The OAuth providers this location can switch on or off; undefined while they load. */
  providers: readonly AuthProviderChoice[] | undefined;
  /** Why the providers could not be read, if they could not. */
  providersError?: string | null;
  help?: ReactNode;
  /** An ecosystem's Sign-up list pane, for the link beside its switch. */
  signupListHref?: string;
}) {
  const cacheId = where ? signInSettingsCacheId(where) : null;
  const {
    item: settings,
    error: loadError,
    isFetching,
  } = useResourceItemQuery<SignInSettingsPolicy>(SIGN_IN_SETTINGS_KEY, cacheId, loadBy);
  const writeSettings = useResourceItemWriter<SignInSettingsPolicy>(SIGN_IN_SETTINGS_KEY);
  const queryClient = useToolkitQueryClient();
  useReportBusy(isFetching);

  const draft = useSettingsDraft<SignInSettingsPolicy, SignInSettingsPolicy>(settings, asDraft, samePolicy);
  const ecosystemId = where && "ecosystemId" in where ? where.ecosystemId : null;

  const section: DetailsSection = {
    dirty: draft.dirty,
    canSave: true,
    blockedReason: null,
    save: async () => {
      if (!where || !cacheId || !draft.draft || !draft.seed) return;
      const signupEmails =
        ecosystemId && allowListTurnedOn(draft.draft, draft.seed)
          ? (await signupListApi.list(ecosystemId)).map((e) => e.email)
          : [];
      const patch = policyPatch(draft.draft, draft.seed, signupEmails);
      // Dirty with nothing of this user's to send: the edits were undone while the server copy
      // moved underneath. Adopt the server's copy rather than PUT an empty body.
      if (!patch) {
        if (settings) draft.commit(settings);
        return;
      }
      const updated = await signInSettingsApi.update(where, patch);
      writeSettings(cacheId, updated);
      // The OAuth page reads a platform location's settings under its own key; a save here must
      // not leave it showing the old providers until its stale time runs out.
      if ("location" in where) {
        void queryClient.invalidateQueries({ queryKey: signInSettingsQueryKey(where.location) });
      }
      if (allowListDropped(patch, updated)) throw new Error(ALLOW_LIST_NOT_SAVED);
      draft.commit(updated);
    },
    reset: () => draft.reset(),
  };

  const current = draft.draft;
  return (
    <DetailsPane
      help={help}
      section={section}
      // The record's API affordance shows /v1 endpoints only. An ecosystem keeps the one it has
      // always shown; the platform locations' routes are not in the /v1 document, so none.
      api={
        ecosystemId
          ? {
              path: "/v1/ecosystems/{id}",
              pathValues: { id: ecosystemId },
              queryValues: { "include[]": "client_auth" },
              title: "Client auth API",
            }
          : null
      }
    >
      <ErrorText error={loadError ?? providersError ?? null} />
      {(!current || !providers) && !loadError && !providersError && (
        <p className="text-sm text-apt-text-muted">Loading…</p>
      )}
      {current && providers && (
        <ClientAuthPolicyFields
          idPrefix={cacheId ? `sign-in-${cacheId.replace(/[^a-z0-9-]/gi, "-")}` : "sign-in"}
          policy={current}
          providers={providers}
          onChange={(patch) => draft.patch(patch)}
          signupListHref={signupListHref}
          whoCanSignIn={ecosystemId !== null}
        />
      )}
    </DetailsPane>
  );
}
