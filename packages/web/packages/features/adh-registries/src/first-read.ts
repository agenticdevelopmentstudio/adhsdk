// The Registries feature's first read — the workspace's registries list — as one definition, so
// RegistryExplorer and the idle warmer read the same key and loader. (dry)

import { prefetchResourceList, type WorkspaceWarmer } from '@adh-sdk/data';
import type { RegistryClient } from '@adh-sdk/registry/client';
import { createHubRegistryClient } from './useRegistryClient';

/**
 * The registries list's cache key: the feature's URL base itself, WORKSPACE INCLUDED. Spelled as a
 * function so every reader names the same rule.
 */
export function registriesListKey(basePath: string): string {
  return basePath;
}

/** The registries list, read through `client`. */
export function loadRegistries(client: RegistryClient) {
  return client.listRegistries().then((res) => res.items);
}

/**
 * Idle warmer for the registries rail item. The list is keyed by the host's base path, and the
 * warmer runs for the hub, which mounts the feature at `/<slug>/registries`. Never throws.
 */
export const warmRegistries: WorkspaceWarmer = ({ client, tenantId, slug }) =>
  prefetchResourceList(client, tenantId, registriesListKey(`/${slug}/registries`), () =>
    loadRegistries(createHubRegistryClient()),
  );
