/**
 * The sinks every adapter routes a value through before it reaches the page. The backend's
 * validator checks a document's literals but never sees pushed data, so the renderer applies the
 * same rules here to every value, literal or bound, with the backend's own functions from the
 * synced `./catalog/safety`.
 */
import { SITE_FILE_PATH_PREFIX, isSafeFileRef, isSafeLink, markdownFaults } from './catalog/safety';

/** The href to emit for a link value, or undefined when the link rule refuses it (or it is no string). */
export function siteSafeHref(value: unknown): string | undefined {
  if (typeof value !== 'string') return undefined;
  return isSafeLink(value) ? value : undefined;
}

/**
 * A site file's content address on the hub: `<fileBase>/files/<id>/content`, the id encoded.
 * `fileBase` is the site's read base (the public route's, for an active public site), already
 * through the host's API base; the root entry never computes it.
 */
export function siteFileContentUrl(fileBase: string, fileId: string): string {
  return `${fileBase}/files/${encodeURIComponent(fileId)}/content`;
}

/** Where a file reference points: a URL, or why there is none. */
export interface SiteFileRefResolution {
  /**
   * The URL to load: an `https:` reference as written, or a site file's blob URL or content
   * address. Absent for a site file whose bytes are not loaded yet (no blob and no `fileBase`).
   */
  url?: string;
  /** The site file's id, for a `/files/<name>` reference the site holds a file for. */
  fileId?: string;
  /** The file rule refused the value (or it is no string). */
  refused: boolean;
  /** A site file path the site holds no file for. */
  missing: boolean;
}

/**
 * Resolve a file reference. It must pass `isSafeFileRef`. A `/files/<name>` path maps through
 * `files` (path to file id, keyed by the path as written or by its name after `/files/`), then to
 * the id's entry in `fileUrls` (a blob URL) when there is one, else to its content address under
 * `fileBase`; with neither, it has an id and no URL. An `https:` URL passes as is.
 */
export function resolveFileRef(
  value: unknown,
  files: Readonly<Record<string, string>>,
  fileBase: string | null,
  fileUrls: Readonly<Record<string, string>> = NO_URLS,
): SiteFileRefResolution {
  if (typeof value !== 'string' || !isSafeFileRef(value)) {
    return { refused: true, missing: false };
  }
  if (value.startsWith(SITE_FILE_PATH_PREFIX)) {
    const name = value.slice(SITE_FILE_PATH_PREFIX.length);
    const fileId = lookup(files, value) ?? lookup(files, name);
    if (fileId === undefined) return { refused: false, missing: true };
    const url = lookup(fileUrls, fileId) ?? (fileBase === null ? undefined : siteFileContentUrl(fileBase, fileId));
    return url === undefined ? { fileId, refused: false, missing: false } : { url, fileId, refused: false, missing: false };
  }
  return { url: value, refused: false, missing: false };
}

const NO_URLS: Readonly<Record<string, string>> = Object.freeze({});

function lookup(files: Readonly<Record<string, string>>, key: string): string | undefined {
  return Object.hasOwn(files, key) ? files[key] : undefined;
}

/** Whether a markdown text may render as markdown: true only when `markdownFaults` finds nothing. */
export function markdownIsSafe(text: string): boolean {
  return markdownFaults(text).length === 0;
}
