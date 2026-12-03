// @vitest-environment jsdom
//
// The idle warmer writes the exact key RegistryExplorer reads — the shared `registriesListKey`
// under the data package's `resourceListQueryKey`, at the hub's `/<slug>/registries` base — through
// the same hub client factory the hook memoises, and never throws on a failing loader.
import { afterEach, describe, expect, it, vi } from 'vitest';

const { listRegistries } = vi.hoisted(() => ({ listRegistries: vi.fn() }));
vi.mock('@adh-sdk/auth/client', async (importOriginal) => ({
  ...(await importOriginal<typeof import('@adh-sdk/auth/client')>()),
  authedFetch: vi.fn(),
}));
vi.mock('@adh-sdk/registry/client', () => ({
  createRegistryClient: vi.fn(() => ({ listRegistries })),
}));

import { resourceListQueryKey, type WorkspaceWarmContext } from '@adh-sdk/data';
import { getToolkitQueryClient } from '@adh-sdk/data/query';
import { authedFetch } from '@adh-sdk/auth/client';
import { createRegistryClient } from '@adh-sdk/registry/client';
import { registriesListKey, warmRegistries } from '../first-read';

const client = getToolkitQueryClient();
const ctx: WorkspaceWarmContext = {
  client,
  tenantId: 't1',
  slug: 'acme',
  defaultEcosystemId: null,
  hubEcosystemId: null,
};
const KEY = resourceListQueryKey('t1', registriesListKey('/acme/registries'));

afterEach(() => {
  client.clear();
  vi.clearAllMocks();
});

describe('warmRegistries', () => {
  it("writes the registries list under the hub's registries base path", async () => {
    listRegistries.mockResolvedValue({ items: [{ id: 'r1' }] });

    await warmRegistries(ctx);

    expect(client.getQueryData(KEY)).toEqual([{ id: 'r1' }]);
    expect(createRegistryClient).toHaveBeenCalledWith(authedFetch);
  });

  it("keys the list by the host's route root when the context names one", async () => {
    listRegistries.mockResolvedValue({ items: [{ id: 'r1' }] });

    await warmRegistries({ ...ctx, basePath: '/admin/acme' });

    expect(
      client.getQueryData(resourceListQueryKey('t1', registriesListKey('/admin/acme/registries'))),
    ).toEqual([{ id: 'r1' }]);
    expect(client.getQueryState(KEY)).toBeUndefined();
  });

  it('never throws when the loader fails, and leaves no failed entry behind', async () => {
    listRegistries.mockRejectedValue(new Error('boom'));

    await expect(warmRegistries(ctx)).resolves.toBeUndefined();
    expect(client.getQueryState(KEY)).toBeUndefined();
  });
});
