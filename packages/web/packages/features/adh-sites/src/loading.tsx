// The Sites loading states, one definition each, for the feature and for a host's loading fallback
// alike: the `./loading` entry (`@adh-sdk/adh-sites/loading`). A host that code-splits the feature
// draws these while its chunk is on the way, and the feature draws the same while it reads, so the
// page keeps its shape when the chunk arrives.
//
// This module imports only `@adh-sdk/ui` pieces and the site renderer's `./skeleton` (itself ui
// only), never the feature's barrel, the data layer or the renderer: a fallback must not pull in
// the chunk it stands in for. It holds no state and has no `"use client"`, so a Server Component
// can draw it too.

import type { ReactNode } from "react";
import { TableSkeleton } from "@adh-sdk/ui/blocks/table-skeleton";
import { EmptyState } from "@adh-sdk/ui/components/empty-state";
import { Skeleton } from "@adh-sdk/ui/components/skeleton";
import { LiveSiteSkeleton } from "@adh-sdk/site-renderer/skeleton";

/** A member's Sites while the workspace's sites are read: what is happening, over a skeleton. */
export function SitesLoading() {
  return (
    <div className="flex flex-col gap-4 p-6">
      <EmptyState title="Loading sites…" description="Reading this workspace's sites." />
      <TableSkeleton label="Loading sites" rows={3} />
    </div>
  );
}

/** The visitor's list page: the owner's header over the list's body, in a centred column. */
export function VisitorListFrame({
  header,
  children,
  loading = false,
}: {
  header: ReactNode;
  children: ReactNode;
  /** The whole page is a placeholder: it is announced as loading. */
  loading?: boolean;
}) {
  return (
    <div
      role={loading ? "status" : undefined}
      aria-label={loading ? "Loading sites" : undefined}
      className="mx-auto flex w-full max-w-3xl flex-col gap-6 p-6"
    >
      {header}
      {children}
    </div>
  );
}

/** The visitor's list body while the owner's sites are read. */
export function VisitorListLoadingBody() {
  return <EmptyState title="Loading…" />;
}

/** The visitor's list before anything is known: the owner's header with its avatar and two lines,
 *  as placeholders, over the list's loading body. */
export function VisitorListLoading() {
  return (
    <VisitorListFrame
      loading
      header={
        <div className="flex items-center gap-4">
          <Skeleton className="size-14 shrink-0 rounded-full" />
          <div className="flex min-w-0 flex-col gap-2">
            <Skeleton className="h-6 w-40" />
            <Skeleton className="h-4 w-24" />
          </div>
        </div>
      }
    >
      <VisitorListLoadingBody />
    </VisitorListFrame>
  );
}

/** The slim bar over a visitor's site: the owner and the site's title. A `nav` once it holds them;
 *  a plain row while it holds placeholders. */
export function VisitorSiteBar({ children, loading = false }: { children: ReactNode; loading?: boolean }) {
  const className = "flex min-w-0 items-center gap-2 border-b border-apt-border px-4 py-2 text-sm text-apt-text-muted";
  return loading ? (
    <div className={className}>{children}</div>
  ) : (
    <nav aria-label="Site" className={className}>
      {children}
    </nav>
  );
}

/** A visitor's site page: its bar over the padded page. */
export function VisitorSiteFrame({
  bar,
  children,
  loading = false,
}: {
  bar: ReactNode;
  children: ReactNode;
  /** The whole page is a placeholder: it is announced as loading. */
  loading?: boolean;
}) {
  return (
    <div
      role={loading ? "status" : undefined}
      aria-label={loading ? "Loading the site" : undefined}
      className="flex min-w-0 flex-col"
    >
      {bar}
      <div className="p-6">{children}</div>
    </div>
  );
}

/** A visitor's site before anything is known: the slim bar with placeholders for the owner and the
 *  title, over the rows the live site draws while it loads. */
export function VisitorSiteLoading() {
  return (
    <VisitorSiteFrame
      loading
      bar={
        <VisitorSiteBar loading>
          <Skeleton className="size-5 shrink-0 rounded-full" />
          <Skeleton className="h-4 w-40" />
        </VisitorSiteBar>
      }
    >
      <LiveSiteSkeleton />
    </VisitorSiteFrame>
  );
}
