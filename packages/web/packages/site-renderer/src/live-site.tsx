'use client';

/**
 * `LiveSite`: one site, live. It joins `useSiteFeed` from `@adh-sdk/data/adh-sites` to
 * `SiteRenderer`: a skeleton while the feed loads, a muted note when the site is gone, the error
 * text when it failed, and otherwise the page, redrawn as the feed's data, logs and files change.
 *
 * The page paints once the site and its data are in. Its waiting states are the host's: `unfed`
 * for a page that reads data when nothing has been pushed to it, `renderEmptyPart` for one part
 * still without its data, and `noPage` for a site with nothing to draw. Whether nothing has been
 * pushed is decided only once the logs and files have loaded too; until then a page that reads
 * data and holds none keeps the skeleton when the host gave `unfed`, so it never flashes the
 * unfed state, nor the page's empty parts before it.
 *
 * This is the package's `./live` entry, apart from the root, because it is the one part that
 * fetches: the root entry stays free of the data layer and its auth.
 */
import type { ReactNode } from 'react';
import { useSiteFeed, type AdhSiteFeed, type AdhSiteTarget } from '@adh-sdk/data/adh-sites';
import { Skeleton } from '@adh-sdk/ui/components/skeleton';
import { cn } from '@adh-sdk/ui/lib/utils';
import { SiteRenderer, siteReadsData, type SiteEmptyPart } from './renderer';
import { siteDocumentOf, type SiteDocument } from './site-document';

export interface LiveSiteProps {
  /** The site to show. Null shows the skeleton until the caller knows which site it is. */
  target: AdhSiteTarget | null;
  className?: string;
  /** Drawn instead of the default "This site is not available." note when the feed is gone (a
   *  site the reader may not see, or one that does not exist), so a host can say more. */
  gone?: ReactNode;
  /** Drawn instead of the page when the page reads data and nothing has been pushed to it: no
   *  data key, no log line and no file. Not given, the page draws as it is. */
  unfed?: ReactNode;
  /** Drawn instead of the default "This site has no page yet." note when the site has nothing to
   *  draw: its document is not a page, or its `root` names no element. */
  noPage?: ReactNode;
  /** Passed to SiteRenderer: drawn in place of one part still without its data. */
  renderEmptyPart?: ((part: SiteEmptyPart) => ReactNode) | null;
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

function LiveSkeleton({ className }: { className?: string }) {
  return (
    <div aria-busy="true" className={cn('flex flex-col gap-3', className)}>
      <Skeleton className="h-7 w-1/3" />
      <Skeleton className="h-4 w-2/3" />
      <Skeleton className="h-24 w-full" />
      <Skeleton className="h-24 w-full" />
    </div>
  );
}

/** Whether the page draws anything: at least one id in `root` names an element. */
function hasPage(document: SiteDocument): boolean {
  return document.root.some((id) => typeof id === 'string' && Object.hasOwn(document.elements, id));
}

/** Whether the feed holds anything pushed: a data key, a log line or a file. */
function holdsPushed(feed: AdhSiteFeed): boolean {
  return (
    Object.keys(feed.data).length > 0 ||
    Object.values(feed.logs).some((lines) => lines.length > 0) ||
    Object.keys(feed.files).length > 0
  );
}

export function LiveSite({ target, className, gone, unfed, noPage, renderEmptyPart = null }: LiveSiteProps) {
  const feed = useSiteFeed(target);

  if (feed.status === 'gone') {
    return gone !== undefined ? <>{gone}</> : <SiteNote text="This site is not available." className={className} />;
  }
  if (feed.status === 'error') {
    return <SiteNote text={feed.error ?? 'This site could not be loaded.'} className={className} alert />;
  }
  if (feed.status === 'loading' || !feed.site) return <LiveSkeleton className={className} />;

  const document = siteDocumentOf(feed.site.document);
  if (!document || !hasPage(document)) {
    return noPage !== undefined ? <>{noPage}</> : <SiteNote text="This site has no page yet." className={className} />;
  }
  if (unfed !== undefined && siteReadsData(document) && !holdsPushed(feed)) {
    // Nothing pushed yet, as far as the feed knows: it decides once the logs and files are in.
    if (!feed.logsLoaded || !feed.filesLoaded) return <LiveSkeleton className={className} />;
    return <>{unfed}</>;
  }
  // The feed's log lines (AdhSiteLogLine) have LogTailLine's shape, so they pass as they are.
  return (
    <SiteRenderer
      document={document}
      data={feed.data}
      logs={feed.logs}
      files={feed.files}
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
