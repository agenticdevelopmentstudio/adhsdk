"use client";

import {
  useMutation,
  useQuery,
  useQueryClient,
  type UseMutationResult,
  type UseQueryResult,
} from "@tanstack/react-query";
import { authedJson } from "./http";

// Hub Config talks to the LEGACY admin route (`/admin/hub-settings`, reached as
// `/api/admin/hub-settings` through the site's /api rewrite), not the `/v1` auto-wrapped one.
// The /v1 list pages by an id cursor, and these rows are keyed by a registry key with no id, so
// the generic list could not walk them. The legacy route answers the whole registry in order in
// one `{ settings }` body, which is also what the panes need: every setting at once, each group's page filtering its own.

export type HubSettingType = "duration" | "integer" | "boolean" | "choice" | "text" | "secret";

export type HubSettingValue = number | boolean | string | null;

/** One hub setting as the backend registry describes it, with its current stored state. */
export interface HubSetting {
  key: string;
  group: string;
  label: string;
  description: string;
  type: HubSettingType;
  /** Both `default` and `value` are absent on a secret: its value never leaves the backend. */
  default?: HubSettingValue;
  value?: HubSettingValue;
  /** Secret only: whether a value is stored. */
  isSet?: boolean;
  isDefault: boolean;
  /** Milliseconds for a duration; the bounds for an integer. */
  min?: number;
  max?: number;
  /** An integer whose `null` means "no cap". */
  nullable?: boolean;
  /** Allowed values only; the backend sends no labels. */
  choices?: string[];
  minLength?: number;
  maxLength?: number;
  updatedAt: string | null;
  updatedBy: string | null;
}

export const HUB_SETTINGS_KEY = ["admin", "hub-settings"] as const;

const BASE = "/api/admin/hub-settings";

/** The item path for one setting. Keys contain dots; they are encoded anyway. */
export function hubSettingPath(key: string): string {
  return `${BASE}/${encodeURIComponent(key)}`;
}

/** Every setting, in registry order. */
export async function fetchHubSettings(): Promise<HubSetting[]> {
  const body = await authedJson<{ settings: HubSetting[] }>(BASE);
  return body.settings;
}

/** Store `value` for `key`. 404 for an unknown key, 422 for a bad value. */
export function updateHubSetting(key: string, value: HubSettingValue): Promise<HubSetting> {
  return authedJson<HubSetting>(hubSettingPath(key), {
    method: "PUT",
    body: JSON.stringify({ value }),
  });
}

/** Reset `key` to its default (a secret is cleared). Idempotent. */
export function resetHubSetting(key: string): Promise<HubSetting> {
  return authedJson<HubSetting>(hubSettingPath(key), { method: "DELETE" });
}

export function useHubSettings(): UseQueryResult<HubSetting[]> {
  return useQuery({
    queryKey: HUB_SETTINGS_KEY,
    queryFn: fetchHubSettings,
  });
}

export function useUpdateHubSetting(): UseMutationResult<
  HubSetting,
  Error,
  { key: string; value: HubSettingValue }
> {
  const qc = useQueryClient();
  return useMutation({
    mutationFn: ({ key, value }: { key: string; value: HubSettingValue }) =>
      updateHubSetting(key, value),
    onSuccess: () => qc.invalidateQueries({ queryKey: HUB_SETTINGS_KEY }),
  });
}

export function useResetHubSetting(): UseMutationResult<HubSetting, Error, string> {
  const qc = useQueryClient();
  return useMutation({
    mutationFn: (key: string) => resetHubSetting(key),
    onSuccess: () => qc.invalidateQueries({ queryKey: HUB_SETTINGS_KEY }),
  });
}
