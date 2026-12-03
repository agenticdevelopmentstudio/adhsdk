// The Registries feature's first read — the workspace's registries list — as one definition, so
// RegistryExplorer and the idle warmer read the same key and loader. (dry)

import { prefetchResourceList, workspaceFeaturePath, type WorkspaceWarmer } from '@adh-sdk/data';
import type { RegistryClient, RegistryRow } from '@adh-sdk/registry/client';
import { createHubRegistryClient } from './useRegistryClient';

/**
 * The registries list's cache key: the feature's URL base itself, WORKSPACE INCLUDED. Spelled as a
 * function so every reader names the same rule.
 */
export function registriesListKey(basePath: string): string {
  return basePath;
}

/** The registries list, read through `client`. */
export function loadRegistries(client: RegistryClient): Promise<RegistryRow[]> {
  return client.listRegistries().then((res) => res.items);
}

/**
 * Idle warmer for the registries rail item. The list is keyed by the base path the host mounts the
 * feature at: the context's route root (the hub's `/<slug>` by default) plus `/registries`. Never
 * throws.
 */
export const warmRegistries: WorkspaceWarmer = (ctx) =>
  prefetchResourceList(
    ctx.client,
    ctx.tenantId,
    registriesListKey(workspaceFeaturePath(ctx, 'registries')),
    () => loadRegistries(createHubRegistryClient()),
  );
