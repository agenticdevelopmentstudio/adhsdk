"use client";

// The pieces the Sites feature's full-pane tables share (Data, Files, Archived): the class that
// lets a topic's body hold a table edge to edge, the footer line pinned under the table, the
// failed-read state with "Try again", and the rule that keeps a table to one selected row.

import type { ReactNode } from "react";
import { Button } from "@adh-sdk/ui/components/button";
import { EmptyState } from "@adh-sdk/ui/components/empty-state";

/** A topic body that holds one full-pane table and its footer, edge to edge. */
export const FULL_PANE_BODY = "flex-1 gap-0 p-0";

/** The table's own classes inside {@link FULL_PANE_BODY}: it takes the height the footer leaves. */
export const FULL_PANE_TABLE = "min-h-0 flex-1 rounded-none border-x-0 border-b-0";

/** The line under a full-pane table: counts, sizes and a hint, joined by " · ". */
export function PaneFoot({ parts }: { parts: ReactNode[] }) {
  return (
    <div className="border-t border-apt-border px-4 py-2 text-xs text-apt-text-muted">
      {parts.map((part, i) => (
        <span key={i}>
          {i > 0 ? " · " : null}
          {part}
        </span>
      ))}
    </div>
  );
}

/** A failed read: the shared empty state, the error, and "Try again", which reads again. */
export function PaneReadError({
  title,
  error,
  onRetry,
}: {
  title: string;
  error: string | undefined;
  onRetry: () => void;
}) {
  return (
    <EmptyState
      className="m-6"
      title={title}
      description={error}
      action={
        <Button variant="outline" size="sm" onClick={onRetry}>
          Try again
        </Button>
      }
    />
  );
}

/**
 * A table's next selection, kept to one row: the row just added when a click or shift-click
 * would select several, else what the table asked for (one row, or none).
 */
export function singleSelection(previous: Set<string>, next: Set<string>): Set<string> {
  if (next.size <= 1) return next;
  const added = [...next].find((id) => !previous.has(id)) ?? [...next][next.size - 1];
  return added === undefined ? new Set() : new Set([added]);
}

/**
 * A button with a tooltip that shows while it is disabled: a disabled button takes no pointer
 * events, so the title sits on a wrapper.
 */
export function WithTitle({ title, children }: { title: string | undefined; children: ReactNode }) {
  return (
    <span title={title} className="inline-flex">
      {children}
    </span>
  );
}
