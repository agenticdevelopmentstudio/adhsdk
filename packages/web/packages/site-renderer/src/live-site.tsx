'use client';

/**
 * `LiveSite`: one site, live. It joins `useSiteFeed` from `@adh-sdk/data/adh-sites` to
 * `SiteRenderer`: a skeleton while the feed loads, a muted note when the site is gone, the error
 * text when it failed, and otherwise the page, redrawn as the feed's data, logs and files change.
 *
 * The page paints once the site and its data are in. Its waiting states are the host's: `unfed`
 * for a page that reads data when nothing has been pushed to it, `renderEmptyPart` for one part
 * still without its data, and `noPage` for a site with nothing to draw. The page waits on data when
 * `siteAwaitedReads` finds a part that needs it: a data key bound without a typed `$literal` (a
 * literal draws without data), or a log stream it shows. "Pushed to it" means to anything it reads
 * (`siteDataReads`): any data key it binds, a literal beside it or not, or a line on a log stream it
 * shows. A key it never binds, a line on another stream, or a file feed none of its parts. For a page that
 * shows a log stream, that is decided only once the logs have loaded; until then a page that holds
 * none keeps the skeleton when the host gave `unfed`, so it never flashes the unfed state, nor the
 * page's empty parts before it.
 *
 * Files come through `useSiteFileUrls`. An active public site's images and links load from the
 * anonymous public route's content addresses, for every reader. Any other site's bytes need the
 * bearer: the images the page shows are fetched as it loads and drawn from blob URLs, and a file
 * link is fetched when it is clicked, then saved.
 *
 * This is the package's `./live` entry, apart from the root, because it is the one part that
 * fetches: the root entry stays free of the data layer and its auth.
 */
import { useMemo, type ReactNode } from 'react';
import { useSiteFeed, type AdhSiteFeed, type AdhSiteTarget } from '@adh-sdk/data/adh-sites';
import { LiveSiteSkeleton as LiveSkeleton } from './live-skeleton';
import { cn } from '@adh-sdk/ui/lib/utils';
import { SiteRenderer, siteAwaitedReads, siteDataReads, siteImageRefs, type SiteDataReads, type SiteEmptyPart } from './renderer';
import { siteDocumentOf, type SiteDocument } from './site-document';
import { saveSiteFile, useSiteFileUrls } from './site-file-urls';
import { siteFileName } from './catalog/safety';
import { resolveFileRef } from './sinks';

export type { SiteFileUrls } from './site-file-urls';
export { saveSiteFile, useSiteFileUrls } from './site-file-urls';
export { siteFileContentUrl } from './sinks';

export interface LiveSiteProps {
  /** The site to show. Null shows the skeleton until the caller knows which site it is. */
  target: AdhSiteTarget | null;
  className?: string;
  /** Drawn instead of the default "This site is not available." note when the feed is gone (a
   *  site the reader may not see, or one that does not exist), so a host can say more. */
  gone?: ReactNode;
  /** Drawn instead of the page when the page reads data and nothing has been pushed to it: none
   *  of the data keys it binds (a binding carrying a `$literal` does not count: its typed text
   *  draws without data), and no line on a log stream it shows. Not given, the page draws as it
   *  is. */
  unfed?: ReactNode;
  /** Drawn instead of the default "This site has no page yet." note when the site has nothing to
   *  draw: its document is not a page, or its `root` names no element. */
  noPage?: ReactNode;
  /** Passed to SiteRenderer: drawn in place of one part still without its data. */
  renderEmptyPart?: ((part: SiteEmptyPart) => ReactNode) | null;
  /**
   * A page to draw instead of the site's stored one, with the site's live data, logs and files: a
   * layout being edited and not yet saved (the manager's Design topic previews its draft this
   * way). Absent or null: the stored page.
   */
  document?: SiteDocument | null;
}

function SiteNote({ text, className, alert }: { text: string; className?: string; alert?: boolean }) {
  return (
    <p
      role={alert ? 'alert' : undefined}
      className={cn('m-0 text-sm', alert ? 'text-apt-red' : 'text-apt-text-muted', className)}
    >
      {text}
    </p>
  );
}

/** Whether the page draws anything: at least one id in `root` names an element. */
function hasPage(document: SiteDocument): boolean {
  return document.root.some((id) => typeof id === 'string' && Object.hasOwn(document.elements, id));
}

/** Whether the feed holds anything pushed to what the page reads: one of its data keys, or a line
 *  on one of its log streams. */
function holdsPushed(feed: AdhSiteFeed, reads: SiteDataReads): boolean {
  return (
    reads.keys.some((key) => Object.hasOwn(feed.data, key)) ||
    reads.streams.some((stream) => (Object.hasOwn(feed.logs, stream) ? feed.logs[stream]!.length > 0 : false))
  );
}

const NO_IDS: readonly string[] = Object.freeze([]);

export function LiveSite({
  target,
  className,
  gone,
  unfed,
  noPage,
  renderEmptyPart = null,
  document: draft = null,
}: LiveSiteProps) {
  const feed = useSiteFeed(target);

  // Each site file's id by path, and the ids of the files the page's images show.
  const fileIds = useMemo(() => {
    const out: Record<string, string> = {};
    for (const [path, file] of Object.entries(feed.files)) out[path] = file.id;
    return out;
  }, [feed.files]);
  // Each site file's size by id: what a file list shows beside each name.
  const fileSizes = useMemo(() => {
    const out: Record<string, number> = {};
    for (const file of Object.values(feed.files)) out[file.id] = file.sizeBytes;
    return out;
  }, [feed.files]);
  const document = draft ?? (feed.site ? siteDocumentOf(feed.site.document) : null);
  const imageIds = useMemo(() => {
    if (!document) return NO_IDS;
    const ids: string[] = [];
    for (const ref of siteImageRefs(document, feed.data)) {
      const { fileId } = resolveFileRef(ref, fileIds, null);
      if (fileId !== undefined) ids.push(fileId);
    }
    return ids;
  }, [document, feed.data, fileIds]);
  const { fileBase, fileUrls, load } = useSiteFileUrls(target, feed.site, imageIds);
  // A file link on a site whose bytes need the bearer: fetch it on the click, then save it.
  const onFileOpen = useMemo(() => {
    if (fileBase !== null) return null;
    return (fileId: string) => {
      const path = Object.keys(fileIds).find((p) => fileIds[p] === fileId) ?? fileId;
      load(fileId).then(
        (url) => saveSiteFile(url, siteFileName(path) || fileId),
        (err: unknown) => console.error('site file could not be fetched', err),
      );
    };
  }, [fileBase, fileIds, load]);

  if (feed.status === 'gone') {
    return gone !== undefined ? <>{gone}</> : <SiteNote text="This site is not available." className={className} />;
  }
  if (feed.status === 'error') {
    return <SiteNote text={feed.error ?? 'This site could not be loaded.'} className={className} alert />;
  }
  if (feed.status === 'loading' || !feed.site) return <LiveSkeleton className={className} />;

  if (!document || !hasPage(document)) {
    return noPage !== undefined ? <>{noPage}</> : <SiteNote text="This site has no page yet." className={className} />;
  }
  // Whether the page waits at all is asked of its awaited reads (a key bound only beside a
  // `$literal` draws without data); whether it is fed is asked of every read, so a push to such a
  // key still counts as one.
  const awaited = unfed !== undefined ? siteAwaitedReads(document) : null;
  if (awaited && (awaited.keys.length > 0 || awaited.streams.length > 0) && !holdsPushed(feed, siteDataReads(document))) {
    // Nothing pushed to the page yet, as far as the feed knows: a page that shows a log stream
    // decides once the logs are in. Files feed no part, so they are not waited on.
    if (awaited.streams.length > 0 && !feed.logsLoaded) return <LiveSkeleton className={className} />;
    return <>{unfed}</>;
  }
  // The feed's log lines (AdhSiteLogLine) have LogTailLine's shape, so they pass as they are.
  return (
    <SiteRenderer
      document={document}
      data={feed.data}
      logs={feed.logs}
      fileIds={fileIds}
      fileBase={fileBase}
      fileUrls={fileUrls}
      fileSizes={fileSizes}
      onFileOpen={onFileOpen}
      themeKey={feed.site.themeKey}
      colorMode={feed.site.colorMode}
      // The heading is the site's. A rename is a PATCH of the site record, which bumps its
      // revision and sends a `site` stream event (adhbackend routes/sites.ts, PATCH
      // /:ecosystemId/:site); the feed re-reads a site whose revision moved (data feed.ts,
      // the 'site' case, or a poll without a stream), and the title redraws from it.
      site={{ title: feed.site.title, slug: feed.site.slug, description: feed.site.description }}
      renderEmptyPart={renderEmptyPart}
      className={className}
    />
  );
}
