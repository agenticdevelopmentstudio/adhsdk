/**
 * `LiveSiteSkeleton`: the rows a live site draws while it loads (a title, a line and two blocks).
 * LiveSite draws it while the feed reads the site; a host draws it while the code that shows the
 * site is still on its way, so the page keeps its shape when it arrives.
 *
 * This is the package's `./skeleton` entry, apart from `./live`, because it imports nothing but
 * `@adh-sdk/ui`: a host's loading fallback can draw it without pulling in the renderer or the data
 * layer. It holds no state, so it needs no `'use client'` and draws in a Server Component too.
 */
import { Skeleton } from '@adh-sdk/ui/components/skeleton';
import { cn } from '@adh-sdk/ui/lib/utils';

export function LiveSiteSkeleton({ className }: { className?: string }) {
  return (
    <div aria-busy="true" className={cn('flex flex-col gap-3', className)}>
      <Skeleton className="h-7 w-1/3" />
      <Skeleton className="h-4 w-2/3" />
      <Skeleton className="h-24 w-full" />
      <Skeleton className="h-24 w-full" />
    </div>
  );
}
