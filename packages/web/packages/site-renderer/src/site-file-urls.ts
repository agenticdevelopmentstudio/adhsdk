'use client';

/**
 * `useSiteFileUrls`: where a reader loads a site's file bytes from, for the `./live` entry and the
 * manager's Files pane.
 *
 * An active public site's files are read from the anonymous public route by everyone, so its
 * content addresses (`fileBase`) go straight into `<img src>` and `<a href>`. Every other site's
 * bytes need the bearer, which an `<img>` cannot send (the hub strips its session cookie from
 * `/api/`, and the backend takes only a bearer), so they are fetched here and shown through blob
 * URLs: the ids in `fileIds` as soon as they are known, and any other one when `load` asks for it.
 *
 * A blob URL is shared by every user of the same file id and revoked when the last one goes. A
 * replaced file gets a new id, so a stale blob is never shown for it.
 */
import { useCallback, useEffect, useMemo, useRef, useState } from 'react';
import { apiUrl } from '@adh-sdk/data';
import {
  fetchSiteFileContent,
  isSiteReaderSignedIn,
  sitePublicFileBasePath,
  type AdhSiteFileReadSite,
  type AdhSiteTarget,
} from '@adh-sdk/data/adh-sites';
import { siteFileContentUrl } from './sinks';

/** One file id's blob: how many users hold it, and its URL once fetched. */
interface HeldBlob {
  users: number;
  url: string | null;
  pending: Promise<string>;
}

const held = new Map<string, HeldBlob>();

/**
 * Take a hold on a file's blob URL, fetching the bytes when nobody holds them yet. Answers the
 * hold, which `release` takes back. A failed fetch drops the entry, so the next hold tries again.
 */
function acquire(fileId: string, fetchBytes: () => Promise<Blob>): HeldBlob {
  const current = held.get(fileId);
  if (current) {
    current.users += 1;
    return current;
  }
  const entry: HeldBlob = { users: 1, url: null, pending: Promise.resolve('') };
  entry.pending = fetchBytes().then(
    (bytes) => {
      const url = URL.createObjectURL(bytes);
      if (held.get(fileId) === entry) entry.url = url;
      else URL.revokeObjectURL(url); // every user left while it loaded
      return url;
    },
    (err: unknown) => {
      if (held.get(fileId) === entry) held.delete(fileId); // a later hold tries again
      throw err;
    },
  );
  held.set(fileId, entry);
  return entry;
}

/** Drop a hold; the last one revokes the blob URL. A hold on a dropped entry is already gone. */
function release(fileId: string, entry: HeldBlob): void {
  if (held.get(fileId) !== entry) return;
  entry.users -= 1;
  if (entry.users > 0) return;
  held.delete(fileId);
  if (entry.url !== null) URL.revokeObjectURL(entry.url);
}

export interface SiteFileUrls {
  /**
   * The public content base, through the API base, for an active public site; null when this
   * site's bytes come as blob URLs. The renderer's `fileBase`.
   */
  fileBase: string | null;
  /** Blob URLs by file id, for the ids in `fileIds` that have loaded. The renderer's `fileUrls`. */
  fileUrls: Readonly<Record<string, string>>;
  /**
   * A URL for one file: its content address on a public site, else its blob URL, fetched with the
   * bearer if it is not held already. The blob is held until the component unmounts.
   */
  load(fileId: string): Promise<string>;
}

const NO_URLS: Readonly<Record<string, string>> = Object.freeze({});

/** `all` without the entries for `ids`; the same object when it has none of them. */
function withoutIds(all: Readonly<Record<string, string>>, ids: readonly string[]): Readonly<Record<string, string>> {
  if (!ids.some((id) => Object.hasOwn(all, id))) return all;
  const out = { ...all };
  for (const id of ids) delete out[id];
  return out;
}

/**
 * Where to load a site's files from. `site` is the site record (its visibility, state and
 * address), null while it loads; `fileIds` are the files to fetch now on a site that is not public
 * (a page's images, a list's thumbnails). Nothing is fetched while `target` or `site` is null.
 */
export function useSiteFileUrls(
  target: AdhSiteTarget | null,
  site: AdhSiteFileReadSite | null,
  fileIds: readonly string[],
): SiteFileUrls {
  const publicPath = target && site ? sitePublicFileBasePath(target, site) : null;
  const fileBase = publicPath === null ? null : apiUrl(publicPath);
  const blobs = target !== null && site !== null && fileBase === null;

  // Stable keys, so a new array or target object with the same content refetches nothing.
  const targetKey = target ? JSON.stringify(target) : '';
  const idsKey = [...new Set(fileIds)].sort().join('\n');
  const fetchBytes = useCallback(
    (fileId: string) => () => fetchSiteFileContent(JSON.parse(targetKey) as AdhSiteTarget, fileId, isSiteReaderSignedIn()),
    [targetKey],
  );

  const [urls, setUrls] = useState<Readonly<Record<string, string>>>(NO_URLS);

  // The holds on the ids in `fileIds`, kept across renders and diffed when the set changes: an id
  // still wanted keeps its hold and its blob URL, so an upload or a delete fetches only what is
  // new. `scope` is the site and reader they were fetched for; a different one releases them all.
  const idHolds = useRef<{ scope: string; holds: Map<string, HeldBlob> }>({ scope: '', holds: new Map() });
  const scope = blobs ? targetKey : '';

  useEffect(() => {
    const state = idHolds.current;
    if (state.scope !== scope) {
      state.holds.forEach((hold, id) => release(id, hold));
      state.holds.clear();
      state.scope = scope;
      setUrls(NO_URLS);
    }
    const wanted = new Set(scope === '' || idsKey === '' ? [] : idsKey.split('\n'));

    // Release only the ids that went, and drop their URLs: a released URL may be revoked.
    const gone: string[] = [];
    for (const [id, hold] of state.holds) {
      if (wanted.has(id)) continue;
      release(id, hold);
      state.holds.delete(id);
      gone.push(id);
    }
    if (gone.length > 0) setUrls((all) => withoutIds(all, gone));

    for (const id of wanted) {
      const kept = state.holds.get(id);
      if (kept && held.get(id) === kept) continue; // still held, loading or loaded
      // New, or its fetch failed and dropped the entry: take a hold, so it is tried again.
      const hold = acquire(id, fetchBytes(id));
      state.holds.set(id, hold);
      hold.pending.then(
        (url) => {
          if (state.holds.get(id) === hold) setUrls((all) => (all[id] === url ? all : { ...all, [id]: url }));
        },
        // A file that cannot be read stays without a URL: an image draws its unavailable box.
        () => undefined,
      );
    }
  }, [scope, idsKey, fetchBytes]);

  // Every id hold goes when the component does.
  useEffect(() => {
    const state = idHolds.current;
    return () => {
      state.holds.forEach((hold, id) => release(id, hold));
      state.holds.clear();
      state.scope = '';
    };
  }, []);

  // Files `load` fetched on demand, released when the component goes.
  const loaded = useRef(new Map<string, HeldBlob>());
  useEffect(() => {
    const holds = loaded.current;
    return () => {
      holds.forEach((hold, id) => release(id, hold));
      holds.clear();
    };
  }, []);

  const load = useCallback(
    async (fileId: string): Promise<string> => {
      if (fileBase !== null) return siteFileContentUrl(fileBase, fileId);
      if (!targetKey) throw new Error('The site is not known yet.');
      const mine = loaded.current.get(fileId);
      if (mine && held.get(fileId) === mine) return mine.pending;
      // No hold yet, or one a failed fetch dropped: take a new one.
      const hold = acquire(fileId, fetchBytes(fileId));
      loaded.current.set(fileId, hold);
      return hold.pending;
    },
    [fileBase, targetKey, fetchBytes],
  );

  const fileUrls = useMemo(() => {
    if (!blobs) return NO_URLS;
    const out: Record<string, string> = {};
    for (const id of idsKey.split('\n')) {
      if (Object.hasOwn(urls, id)) out[id] = urls[id]!;
    }
    return out;
  }, [blobs, idsKey, urls]);

  return { fileBase, fileUrls, load };
}

/**
 * Save a file a reader asked for, from its URL: a link with `download`, clicked. A blob URL of a
 * type the backend would not show inline was made `application/octet-stream`, so nothing runs.
 */
export function saveSiteFile(url: string, name: string): void {
  const link = document.createElement('a');
  link.href = url;
  link.download = name;
  link.rel = 'noopener';
  link.style.display = 'none';
  document.body.appendChild(link);
  link.click();
  link.remove();
}
