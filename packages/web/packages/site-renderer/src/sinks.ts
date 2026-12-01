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

/** Where a file reference points: a URL, or why there is none. */
export interface SiteFileRefResolution {
  /** The URL to load: an `https:` reference as written, or a site file's presigned URL. */
  url?: string;
  /** The file rule refused the value (or it is no string). */
  refused: boolean;
  /** A site file path the site holds no file for. */
  missing: boolean;
}

/**
 * Resolve a file reference. It must pass `isSafeFileRef`. A `/files/<name>` path maps through
 * `files` (keyed by the path as written, or by its name after `/files/`); an `https:` URL passes as
 * is.
 */
export function resolveFileRef(
  value: unknown,
  files: Readonly<Record<string, string>>,
): SiteFileRefResolution {
  if (typeof value !== 'string' || !isSafeFileRef(value)) {
    return { refused: true, missing: false };
  }
  if (value.startsWith(SITE_FILE_PATH_PREFIX)) {
    const name = value.slice(SITE_FILE_PATH_PREFIX.length);
    const url = lookup(files, value) ?? lookup(files, name);
    return url === undefined ? { refused: false, missing: true } : { url, refused: false, missing: false };
  }
  return { url: value, refused: false, missing: false };
}

function lookup(files: Readonly<Record<string, string>>, key: string): string | undefined {
  return Object.hasOwn(files, key) ? files[key] : undefined;
}

/** Whether a markdown text may render as markdown: true only when `markdownFaults` finds nothing. */
export function markdownIsSafe(text: string): boolean {
  return markdownFaults(text).length === 0;
}
