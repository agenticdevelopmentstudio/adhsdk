'use client';

/**
 * `LiveSite`: one site, live. It joins `useSiteFeed` from `@adh-sdk/data/adh-sites` to
 * `SiteRenderer`: a skeleton while the feed loads, a muted note when the site is gone, the error
 * text when it failed, and otherwise the page, redrawn as the feed's data, logs and files change.
 *
 * This is the package's `./live` entry, apart from the root, because it is the one part that
 * fetches: the root entry stays free of the data layer and its auth.
 */
import type { ReactNode } from 'react';
import { useSiteFeed, type AdhSiteTarget } from '@adh-sdk/data/adh-sites';
import { Skeleton } from '@adh-sdk/ui/components/skeleton';
import { cn } from '@adh-sdk/ui/lib/utils';
import { SiteRenderer } from './renderer';
import type { SiteDocument } from './site-document';

export interface LiveSiteProps {
  /** The site to show. Null shows the skeleton until the caller knows which site it is. */
  target: AdhSiteTarget | null;
  className?: string;
  /** Drawn instead of the default "This site is not available." note when the feed is gone (a
   *  site the reader may not see, or one that does not exist), so a host can say more. */
  gone?: ReactNode;
}

/** The feed's document (typed `unknown` on the wire), read as a site document when it has the shape of one. */
function siteDocumentOf(value: unknown): SiteDocument | null {
  if (typeof value !== 'object' || value === null) return null;
  const candidate = value as Partial<SiteDocument>;
  if (!Array.isArray(candidate.root)) return null;
  if (typeof candidate.elements !== 'object' || candidate.elements === null) return null;
  return value as SiteDocument;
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

export function LiveSite({ target, className, gone }: LiveSiteProps) {
  const feed = useSiteFeed(target);

  if (feed.status === 'gone') {
    return gone !== undefined ? <>{gone}</> : <SiteNote text="This site is not available." className={className} />;
  }
  if (feed.status === 'error') {
    return <SiteNote text={feed.error ?? 'This site could not be loaded.'} className={className} alert />;
  }
  if (feed.status === 'loading' || !feed.site) {
    return (
      <div aria-busy="true" className={cn('flex flex-col gap-3', className)}>
        <Skeleton className="h-7 w-1/3" />
        <Skeleton className="h-4 w-2/3" />
        <Skeleton className="h-24 w-full" />
        <Skeleton className="h-24 w-full" />
      </div>
    );
  }

  const document = siteDocumentOf(feed.site.document);
  if (!document) return <SiteNote text="This site has no page yet." className={className} />;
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
      className={className}
    />
  );
}
