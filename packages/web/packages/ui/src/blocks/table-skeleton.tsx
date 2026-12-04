"use client";

// A full-pane table's loading state: a header bar and a few pulsing rows in the table's own
// shape, so the pane does not jump when the rows arrive. `label` is what a screen reader hears
// ("Loading data"), since the pulsing blocks say nothing.

import { Skeleton } from "../components/skeleton";
import { cn } from "../lib/utils";

export interface TableSkeletonProps {
  /** The status a screen reader announces while the table loads. */
  label: string;
  /** How many placeholder rows to draw. */
  rows?: number;
  className?: string;
}

/** Placeholder rows standing in for a table that is still loading. */
export function TableSkeleton({ label, rows = 5, className }: TableSkeletonProps) {
  return (
    <div
      role="status"
      aria-label={label}
      className={cn("flex flex-col gap-2 rounded-lg border border-apt-border p-3", className)}
    >
      <Skeleton className="h-4 w-1/3" />
      {Array.from({ length: rows }, (_, i) => (
        <Skeleton key={i} className="h-7 w-full" />
      ))}
    </div>
  );
}
