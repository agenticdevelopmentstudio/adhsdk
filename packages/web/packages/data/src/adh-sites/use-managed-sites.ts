'use client'

// The react-query hooks on ./manage-client.ts (ADH Sites phase 8). They run on the toolkit's own
// query client, passed rather than read from context, and key every entry by tenant, as
// ../ecosystems/use-workspace-default-ecosystem.ts does: one cache entry per site platform-wide,
// and a sign-in as somebody else never reads the previous account's sites as fresh.

import { useSyncExternalStore } from 'react'
import { useMutation, useQuery, type UseMutationResult, type UseQueryResult } from '@tanstack/react-query'
import type { QueryClient } from '@tanstack/react-query'
import { useToolkitQueryClient } from '../query'
import { prefetchQueryQuietly } from '../query/prefetch-quietly'
import { useTenantId } from '../tenant'
import {
  clearManagedSiteData,
  putManagedSiteData,
  createManagedSite,
  deleteManagedSite,
  deleteManagedSiteFile,
  extendManagedSite,
  fetchManagedSite,
  fetchManagedSites,
  fetchOwnerSites,
  fetchSiteEcosystemAddress,
  fetchSitesSettings,
  saveSiteEcosystemAddress,
  saveSitesSettings,
  setManagedSiteState,
  updateManagedSite,
  uploadManagedSiteFile,
  type AdhSiteDataPutFormat,
  type UploadManagedSiteFileOptions,
} from './manage-client'
import { fetchSiteData, fetchSiteFiles, isSiteReaderSignedIn } from './site-client'
import type { SiteFeedCache } from './feed'
import type {
  AdhManagedSite,
  AdhManagedSiteCreate,
  AdhManagedSiteUpdate,
  AdhSiteEcosystemAddress,
  AdhSiteDataResponse,
  AdhSiteFile,
  AdhSitesSettings,
  AdhSiteState,
} from './wire'

/**
 * How often an open list re-reads, so the sweep's state changes show without a reload. Focus
 * re-reads too, as 'always': the toolkit client's 5-minute staleTime would otherwise skip it.
 */
const SITES_LIST_REFETCH_MS = 30_000

/**
 * How often an open files list re-reads, and it re-reads on every focus too. A file's content
 * address does not expire; the re-read is what shows a file another client (the CLI, an agent, a
 * second tab) uploaded, replaced or deleted while the list was open.
 */
const SITE_FILES_REFETCH_MS = 10 * 60_000

type Tenant = string | null

/**
 * The query keys, each under `all`. A write invalidates only the entries it changed, through the
 * prefixes here (`managedAll`, `ownerAll`, a site's own key), never `all` itself.
 */
export const adhSitesKeys = {
  all: ['adh-sites'] as const,
  managed: (tenant: Tenant, ecosystemId: string, state: AdhSiteState | null = null) =>
    [...adhSitesKeys.all, tenant, 'managed', ecosystemId, state] as const,
  /** The prefix of every list of the ecosystem, whatever its state filter. */
  managedAll: (tenant: Tenant, ecosystemId: string) =>
    [...adhSitesKeys.all, tenant, 'managed', ecosystemId] as const,
  site: (tenant: Tenant, ecosystemId: string, slug: string) =>
    [...adhSitesKeys.all, tenant, 'site', ecosystemId, slug] as const,
  settings: (tenant: Tenant, ecosystemId: string) =>
    [...adhSitesKeys.all, tenant, 'settings', ecosystemId] as const,
  address: (tenant: Tenant, ecosystemId: string) =>
    [...adhSitesKeys.all, tenant, 'address', ecosystemId] as const,
  /** `signedIn` picks the twin the list was read from, so a sign-in or a sign-out refetches.
   *  Left out, the key is the prefix of both twins' entries, for invalidating or reading either. */
  owner: (tenant: Tenant, owner: string, signedIn?: boolean) =>
    signedIn === undefined
      ? ([...adhSitesKeys.all, tenant, 'owner', owner] as const)
      : ([...adhSitesKeys.all, tenant, 'owner', owner, signedIn] as const),
  /** The prefix of every owner's list, both twins. */
  ownerAll: (tenant: Tenant) => [...adhSitesKeys.all, tenant, 'owner'] as const,
  /** Under the site's key, so dropping a gone slug's `site(...)` drops its files too. */
  files: (tenant: Tenant, ecosystemId: string, slug: string) =>
    [...adhSitesKeys.site(tenant, ecosystemId, slug), 'files'] as const,
  /** The site's data as its manager reads it (`AdhSiteDataResponse`), under the site's key. */
  data: (tenant: Tenant, ecosystemId: string, slug: string) =>
    [...adhSitesKeys.site(tenant, ecosystemId, slug), 'data'] as const,
  /** The site's log streams; `[...logs, stream]` holds one stream's lines. */
  logs: (tenant: Tenant, ecosystemId: string, slug: string) =>
    [...adhSitesKeys.site(tenant, ecosystemId, slug), 'logs'] as const,
}

/**
 * The cache a manager's live feed reads a site and its data through, on the same keys as
 * {@link useManagedSite} and the Data topic: a hover's prefetch or an open topic serves the
 * feed's first paint, and the feed's own fresh reads land where those read. A function of its
 * arguments only, so a test can give it a client of its own.
 */
export function managedSiteFeedCache(
  client: QueryClient,
  tenant: Tenant,
  target: { ecosystemId: string; slug: string },
): SiteFeedCache {
  const { ecosystemId, slug } = target
  const siteKey = adhSitesKeys.site(tenant, ecosystemId, slug)
  const dataKey = adhSitesKeys.data(tenant, ecosystemId, slug)
  // The manager's single read is a site record with its document, and more: the feed reads the
  // fields they share, and `useManagedSite` the whole of it, from the one entry.
  const readSite = (): Promise<AdhManagedSite> => fetchManagedSite(ecosystemId, slug)
  const readData = () => fetchSiteData({ kind: 'manager', ecosystemId, slug })
  // Bumped by each `dataChanged`. A data read that began before a change answers with what came
  // before it: it must not write that answer over the change's invalidation, so the entry stays
  // stale and an open Data topic still re-reads.
  let changes = 0
  const invalidateData = () => {
    void client.invalidateQueries({ queryKey: dataKey, exact: true, refetchType: 'none' })
  }
  return {
    site: {
      read: () => client.fetchQuery({ queryKey: siteKey, queryFn: readSite }),
      fetch: async () => {
        const site = await readSite()
        client.setQueryData(siteKey, site)
        return site
      },
    },
    data: {
      // `fetchQuery` writes its answer itself, which clears a mark made meanwhile: it is marked
      // again.
      read: async () => {
        const startedAt = changes
        const data = await client.fetchQuery<AdhSiteDataResponse>({ queryKey: dataKey, queryFn: readData })
        if (changes !== startedAt) invalidateData()
        return data
      },
      fetch: async () => {
        const startedAt = changes
        const data = await readData()
        if (changes === startedAt) client.setQueryData(dataKey, data)
        return data
      },
    },
    // Marked stale only: an open Data topic re-reads on its next mount or focus, never once per
    // event of a burst.
    dataChanged: () => {
      changes += 1
      invalidateData()
    },
  }
}

/** Every site of an ecosystem; one state only when `state` is given. Off until `ecosystemId` is. */
export function useManagedSites(ecosystemId: string | undefined, state?: AdhSiteState) {
  const tenant = useTenantId()
  const client = useToolkitQueryClient()
  return useQuery(
    {
      queryKey: adhSitesKeys.managed(tenant, ecosystemId ?? '', state ?? null),
      queryFn: () => fetchManagedSites(ecosystemId!, { state }),
      enabled: Boolean(ecosystemId),
      refetchOnWindowFocus: 'always',
      refetchInterval: SITES_LIST_REFETCH_MS,
    },
    client,
  )
}

export interface UseManagedSiteOptions {
  /**
   * Until the site's own read lands, answer with its row from a list already read for the
   * ecosystem (any state), flagged `isPlaceholderData`. A row has no `document`, so only a caller
   * that draws the site's frame (name, state, buttons) asks for it: never one that seeds an editor
   * from the document.
   */
  frameFromList?: boolean
}

/** The site's row in any list of the ecosystem already in the cache; undefined when none holds it. */
function managedListRow(
  client: ReturnType<typeof useToolkitQueryClient>,
  tenant: Tenant,
  ecosystemId: string,
  slug: string,
): AdhManagedSite | undefined {
  // The prefix of every `managed(...)` entry for the ecosystem, whatever its state filter.
  const lists = client.getQueriesData<AdhManagedSite[]>({
    queryKey: [...adhSitesKeys.all, tenant, 'managed', ecosystemId],
  })
  for (const [, rows] of lists) {
    const row = rows?.find((s) => s.slug === slug)
    if (row) return row
  }
  return undefined
}

/**
 * One site, with its document. Off until both arguments are given. Polls like the lists, so an
 * open site shows the sweep's state change: the list polls use other keys and never refresh it.
 */
export function useManagedSite(
  ecosystemId: string | undefined,
  slug: string | undefined,
  options: UseManagedSiteOptions = {},
) {
  const tenant = useTenantId()
  const client = useToolkitQueryClient()
  return useQuery(
    {
      queryKey: adhSitesKeys.site(tenant, ecosystemId ?? '', slug ?? ''),
      queryFn: () => fetchManagedSite(ecosystemId!, slug!),
      enabled: Boolean(ecosystemId && slug),
      refetchOnWindowFocus: 'always',
      refetchInterval: SITES_LIST_REFETCH_MS,
      placeholderData:
        options.frameFromList && ecosystemId && slug
          ? () => managedListRow(client, tenant, ecosystemId, slug)
          : undefined,
    },
    client,
  )
}

/**
 * Warms {@link useManagedSite}'s entry for a slug before it is opened (a rail row hovered or
 * focused), and its data's: the same keys and reads, so the site view and its live page find
 * them cached and paint at once. A no-op until `ecosystemId` is given; a fresh entry is not read
 * again. A guess, through the shared `prefetchQueryQuietly`: a failed read is not retried and
 * leaves no errored entry for the view to open on.
 */
export function usePrefetchManagedSite(ecosystemId: string | undefined): (slug: string) => void {
  const tenant = useTenantId()
  const client = useToolkitQueryClient()
  return (slug: string) => {
    if (!ecosystemId || !slug) return
    void prefetchQueryQuietly(client, {
      queryKey: adhSitesKeys.site(tenant, ecosystemId, slug),
      queryFn: () => fetchManagedSite(ecosystemId, slug),
    })
    void prefetchQueryQuietly(client, {
      queryKey: adhSitesKeys.data(tenant, ecosystemId, slug),
      queryFn: () => fetchSiteData({ kind: 'manager', ecosystemId, slug }),
    })
  }
}

/** The ecosystem's Sites settings. Off until `ecosystemId` is given. */
export function useSitesSettings(ecosystemId: string | undefined) {
  const tenant = useTenantId()
  const client = useToolkitQueryClient()
  return useQuery(
    {
      queryKey: adhSitesKeys.settings(tenant, ecosystemId ?? ''),
      queryFn: () => fetchSitesSettings(ecosystemId!),
      enabled: Boolean(ecosystemId),
    },
    client,
  )
}

/**
 * How the ecosystem is named in its sites' addresses (`/<handle>/sites/<slug>`). Off until
 * `ecosystemId` is given. A manager's read: the backend refuses anybody else.
 */
export function useSiteEcosystemAddress(
  ecosystemId: string | undefined,
): UseQueryResult<AdhSiteEcosystemAddress, Error> {
  const tenant = useTenantId()
  const client = useToolkitQueryClient()
  return useQuery(
    {
      queryKey: adhSitesKeys.address(tenant, ecosystemId ?? ''),
      queryFn: () => fetchSiteEcosystemAddress(ecosystemId!),
      enabled: Boolean(ecosystemId),
    },
    client,
  )
}

/** Nothing to subscribe to: the token is re-read on each render. */
const noSubscription = () => () => {}

/**
 * Whether this browser holds an access token, for markup that depends on it. False on the server
 * and while hydrating, so the first client render matches the server's HTML; then the real state.
 * {@link isSiteReaderSignedIn} read during render would differ between the two and fail hydration.
 */
export function useSiteReaderSignedIn(): boolean {
  return useSyncExternalStore(noSubscription, isSiteReaderSignedIn, () => false)
}

/**
 * Every site an owner's handle shows the caller. Off until `owner` is given. Signed out, the
 * anonymous twin (only the owner's active public sites); the signed-in state is in the key, so a
 * sign-in re-reads the signed-in list rather than serving the anonymous one as fresh. Needs no
 * tenant or workspace provider above it: `useTenantId` reads the token itself, and answers null
 * signed out, as on a visitor's page.
 */
export function useOwnerSites(owner: string | undefined) {
  const tenant = useTenantId()
  const signedIn = isSiteReaderSignedIn()
  const client = useToolkitQueryClient()
  return useQuery(
    {
      queryKey: adhSitesKeys.owner(tenant, owner ?? '', signedIn),
      queryFn: () => fetchOwnerSites(owner!, signedIn),
      enabled: Boolean(owner),
      refetchOnWindowFocus: 'always',
      refetchInterval: SITES_LIST_REFETCH_MS,
    },
    client,
  )
}

/**
 * A site's ready files, as its manager reads them (the list re-reads every 10 minutes and on every
 * focus, to show what another client changed). Off until both arguments are given.
 */
export function useManagedSiteFiles(
  ecosystemId: string | undefined,
  slug: string | undefined,
): UseQueryResult<AdhSiteFile[], Error> {
  const tenant = useTenantId()
  const client = useToolkitQueryClient()
  return useQuery(
    {
      queryKey: adhSitesKeys.files(tenant, ecosystemId ?? '', slug ?? ''),
      queryFn: () => fetchSiteFiles({ kind: 'manager', ecosystemId: ecosystemId!, slug: slug! }),
      enabled: Boolean(ecosystemId && slug),
      refetchOnWindowFocus: 'always',
      refetchInterval: SITE_FILES_REFETCH_MS,
    },
    client,
  )
}

/** The variables of `putData`: the site, the key, its whole value, and its format (JSON when left out). */
type PutDataVars = { slug: string; key: string; value: unknown; format?: AdhSiteDataPutFormat }

/** The variables of `uploadFile`: the site, the file, and the upload's options. */
type UploadFileVars = { slug: string; file: File } & UploadManagedSiteFileOptions

export interface AdhSiteMutations {
  create: UseMutationResult<AdhManagedSite, Error, AdhManagedSiteCreate>
  update: UseMutationResult<AdhManagedSite, Error, { slug: string; patch: AdhManagedSiteUpdate }>
  setState: UseMutationResult<AdhManagedSite, Error, { slug: string; state: AdhSiteState }>
  extend: UseMutationResult<AdhManagedSite, Error, { slug: string }>
  remove: UseMutationResult<void, Error, { slug: string }>
  saveSettings: UseMutationResult<AdhSitesSettings, Error, AdhSitesSettings>
  /** Change the ecosystem's address handle; every site's `address` moves with it. */
  saveAddress: UseMutationResult<AdhSiteEcosystemAddress, Error, { handle: string }>
  clearData: UseMutationResult<void, Error, { slug: string; key: string }>
  /** Write one data key's whole value; the live page shows it with no layout save. */
  putData: UseMutationResult<void, Error, PutDataVars>
  uploadFile: UseMutationResult<AdhSiteFile, Error, UploadFileVars>
  deleteFile: UseMutationResult<void, Error, { slug: string; fileId: string }>
}

/**
 * The manager's writes on an ecosystem's sites. Each invalidates only the reads it changed, on
 * success and without waiting for the refetch: react-query awaits a returned promise before
 * settling the write, so a returned invalidation would hold the write busy until they re-read.
 * A site's record is in the ecosystem's lists, and its title, state and visibility in its owner's
 * lists; settings, files and data stand alone. The site's own key is invalidated exactly, so its
 * data, logs and files (under it) are not re-read for a change to the record.
 * A delete or a slug rename first drops the old slug's site, data, logs and files entries, which
 * would otherwise refetch into a 404. A call made before `ecosystemId` is known fails rather than
 * writing anywhere.
 */
export function useAdhSiteMutations(ecosystemId: string | undefined): AdhSiteMutations {
  const tenant = useTenantId()
  const client = useToolkitQueryClient()
  const invalidate = (queryKey: readonly unknown[], exact = false) => {
    void client.invalidateQueries({ queryKey, exact })
  }
  const lists = () => invalidate(adhSitesKeys.managedAll(tenant, ecosystemId ?? ''))
  const ownerLists = () => invalidate(adhSitesKeys.ownerAll(tenant))
  const record = (slug: string) => invalidate(adhSitesKeys.site(tenant, ecosystemId ?? '', slug), true)
  /** Drops a slug's site entry and, by prefix, its data, logs and files entries. */
  const forgetSite = (slug: string) => {
    client.removeQueries({ queryKey: adhSitesKeys.site(tenant, ecosystemId ?? '', slug) })
  }
  const eco = (): string => {
    if (!ecosystemId) throw new Error('No ecosystem for this site yet')
    return ecosystemId
  }

  const create = useMutation(
    {
      mutationFn: (body: AdhManagedSiteCreate) => createManagedSite(eco(), body),
      onSuccess: () => {
        lists()
        ownerLists()
      },
    },
    client,
  )
  const update = useMutation(
    {
      mutationFn: ({ slug, patch }: { slug: string; patch: AdhManagedSiteUpdate }) =>
        updateManagedSite(eco(), slug, patch),
      onSuccess: (_site, { slug, patch }) => {
        if (patch.slug !== undefined && patch.slug !== slug) forgetSite(slug)
        else record(slug)
        lists()
        ownerLists()
      },
    },
    client,
  )
  const setState = useMutation(
    {
      mutationFn: ({ slug, state }: { slug: string; state: AdhSiteState }) =>
        setManagedSiteState(eco(), slug, state),
      onSuccess: (_site, { slug }) => {
        record(slug)
        lists()
        ownerLists()
      },
    },
    client,
  )
  const extend = useMutation(
    {
      mutationFn: ({ slug }: { slug: string }) => extendManagedSite(eco(), slug),
      // The schedule only: no owner's list shows it.
      onSuccess: (_site, { slug }) => {
        record(slug)
        lists()
      },
    },
    client,
  )
  const remove = useMutation(
    {
      mutationFn: ({ slug }: { slug: string }) => deleteManagedSite(eco(), slug),
      onSuccess: (_, { slug }) => {
        forgetSite(slug)
        lists()
        ownerLists()
      },
    },
    client,
  )
  const saveSettings = useMutation(
    {
      mutationFn: (settings: AdhSitesSettings) => saveSitesSettings(eco(), settings),
      onSuccess: () => invalidate(adhSitesKeys.settings(tenant, ecosystemId ?? ''), true),
    },
    client,
  )
  const saveAddress = useMutation(
    {
      mutationFn: ({ handle }: { handle: string }) => saveSiteEcosystemAddress(eco(), handle),
      // Every site's `address` moves: the address, the lists, each site record of the ecosystem
      // (its own key exactly, none of the reads under it) and the owner's lists.
      onSuccess: () => {
        invalidate(adhSitesKeys.address(tenant, ecosystemId ?? ''), true)
        lists()
        void client.invalidateQueries({
          predicate: ({ queryKey }) =>
            queryKey.length === 5 &&
            queryKey[0] === adhSitesKeys.all[0] &&
            queryKey[1] === tenant &&
            queryKey[2] === 'site' &&
            queryKey[3] === ecosystemId,
        })
        ownerLists()
      },
    },
    client,
  )
  const clearData = useMutation(
    {
      mutationFn: ({ slug, key }: { slug: string; key: string }) =>
        clearManagedSiteData(eco(), slug, key),
      onSuccess: (_, { slug }) => invalidate(adhSitesKeys.data(tenant, ecosystemId ?? '', slug), true),
    },
    client,
  )
  const putData = useMutation(
    {
      mutationFn: ({ slug, key, value, format }: PutDataVars) =>
        putManagedSiteData(eco(), slug, key, value, format),
      onSuccess: (_, { slug }) => invalidate(adhSitesKeys.data(tenant, ecosystemId ?? '', slug), true),
    },
    client,
  )
  const uploadFile = useMutation(
    {
      mutationFn: ({ slug, file, ...opts }: UploadFileVars) =>
        uploadManagedSiteFile(eco(), slug, file, opts),
      onSuccess: (_, { slug }) => invalidate(adhSitesKeys.files(tenant, ecosystemId ?? '', slug), true),
    },
    client,
  )
  const deleteFile = useMutation(
    {
      mutationFn: ({ slug, fileId }: { slug: string; fileId: string }) =>
        deleteManagedSiteFile(eco(), slug, fileId),
      onSuccess: (_, { slug }) => invalidate(adhSitesKeys.files(tenant, ecosystemId ?? '', slug), true),
    },
    client,
  )
  return {
    create,
    update,
    setState,
    extend,
    remove,
    saveSettings,
    saveAddress,
    clearData,
    putData,
    uploadFile,
    deleteFile,
  }
}
