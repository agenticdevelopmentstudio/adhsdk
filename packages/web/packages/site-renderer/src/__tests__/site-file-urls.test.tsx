import { renderHook, waitFor } from '@testing-library/react';
import { afterEach, beforeEach, describe, expect, it, vi } from 'vitest';
import type { AdhSiteFileReadSite, AdhSiteTarget } from '@adh-sdk/data/adh-sites';
import { useSiteFileUrls } from '../site-file-urls';

const fetchSiteFileContent = vi.fn<(target: AdhSiteTarget, fileId: string, signedIn?: boolean) => Promise<Blob>>();

// The bearer read is faked; the route choice (`sitePublicFileBasePath`) is the real one.
vi.mock('@adh-sdk/data/adh-sites', async (importOriginal) => ({
  ...(await importOriginal<typeof import('@adh-sdk/data/adh-sites')>()),
  fetchSiteFileContent: (target: AdhSiteTarget, fileId: string, signedIn?: boolean) =>
    fetchSiteFileContent(target, fileId, signedIn),
}));

const TARGET: AdhSiteTarget = { kind: 'manager', ecosystemId: 'eco_1', slug: 'run' };
const PRIVATE: AdhSiteFileReadSite = { visibility: 'hub', state: 'active', address: null };

describe('useSiteFileUrls — a changing set of ids', () => {
  const createObjectURL = vi.fn<(blob: Blob) => string>();
  const revokeObjectURL = vi.fn<(url: string) => void>();
  const original = { createObjectURL: URL.createObjectURL, revokeObjectURL: URL.revokeObjectURL };

  beforeEach(() => {
    fetchSiteFileContent.mockReset();
    createObjectURL.mockReset();
    revokeObjectURL.mockReset();
    URL.createObjectURL = createObjectURL;
    URL.revokeObjectURL = revokeObjectURL;
    fetchSiteFileContent.mockImplementation(async (_target, id) => new Blob([id], { type: 'image/png' }));
    createObjectURL.mockImplementation((blob) => `blob:hub/${blob.size}-${createObjectURL.mock.calls.length}`);
  });

  afterEach(() => {
    URL.createObjectURL = original.createObjectURL;
    URL.revokeObjectURL = original.revokeObjectURL;
  });

  it('keeps the blob URLs of the ids still present and fetches only the new one', async () => {
    const { result, rerender, unmount } = renderHook(({ ids }) => useSiteFileUrls(TARGET, PRIVATE, ids), {
      initialProps: { ids: ['file_a', 'file_b'] },
    });
    await waitFor(() => expect(Object.keys(result.current.fileUrls)).toHaveLength(2));
    const before = result.current.fileUrls;

    rerender({ ids: ['file_a', 'file_b', 'file_c'] });
    await waitFor(() => expect(Object.keys(result.current.fileUrls)).toHaveLength(3));

    expect(fetchSiteFileContent.mock.calls.map((c) => c[1])).toEqual(['file_a', 'file_b', 'file_c']);
    expect(revokeObjectURL).not.toHaveBeenCalled();
    expect(result.current.fileUrls.file_a).toBe(before.file_a);
    expect(result.current.fileUrls.file_b).toBe(before.file_b);
    unmount();
  });

  it('releases only a removed id, revokes its URL and drops it from the URLs', async () => {
    const { result, rerender, unmount } = renderHook(({ ids }) => useSiteFileUrls(TARGET, PRIVATE, ids), {
      initialProps: { ids: ['file_a', 'file_b'] },
    });
    await waitFor(() => expect(Object.keys(result.current.fileUrls)).toHaveLength(2));
    const { file_a: urlA, file_b: urlB } = result.current.fileUrls;

    rerender({ ids: ['file_a'] });

    expect(revokeObjectURL.mock.calls).toEqual([[urlB]]);
    expect(result.current.fileUrls).toEqual({ file_a: urlA });

    // The removed id comes back: it is fetched again, never handed out as its revoked URL.
    rerender({ ids: ['file_a', 'file_b'] });
    expect(result.current.fileUrls.file_b).toBeUndefined();
    await waitFor(() => expect(result.current.fileUrls.file_b).toBeDefined());
    expect(result.current.fileUrls.file_b).not.toBe(urlB);
    expect(fetchSiteFileContent).toHaveBeenCalledTimes(3);

    unmount();
    expect(revokeObjectURL).toHaveBeenCalledWith(urlA);
  });

  it('releases every hold when the target changes', async () => {
    const other: AdhSiteTarget = { kind: 'manager', ecosystemId: 'eco_1', slug: 'other' };
    const { result, rerender, unmount } = renderHook(({ target }) => useSiteFileUrls(target, PRIVATE, ['file_a']), {
      initialProps: { target: TARGET },
    });
    await waitFor(() => expect(result.current.fileUrls.file_a).toBeDefined());
    const first = result.current.fileUrls.file_a;

    rerender({ target: other });

    expect(revokeObjectURL).toHaveBeenCalledWith(first);
    await waitFor(() => expect(result.current.fileUrls.file_a).toBeDefined());
    expect(result.current.fileUrls.file_a).not.toBe(first);
    expect(fetchSiteFileContent.mock.calls.map((c) => c[0])).toEqual([TARGET, other]);
    unmount();
  });
});
