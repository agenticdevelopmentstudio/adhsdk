"use client";

// The frame every topic of a site draws in the detail pane: the title row (the title only,
// hoisted into the detail header when the stack has one, a heading atop the pane otherwise), the
// topic's button bar directly under it, then the topic's own body.

import type { ReactNode } from "react";
import { useDetailTitle } from "@adh-sdk/ui/blocks/detail-title";
import { cn } from "@adh-sdk/ui/lib/utils";

/** A managed site's topics, in the order its child level lists them. */
export const SITE_TOPIC_NAMES = ["Page", "Settings", "Design", "Data", "Files", "CLI"] as const;

/** One of {@link SITE_TOPIC_NAMES}. */
export type SiteTopicName = (typeof SITE_TOPIC_NAMES)[number];

/** A topic's pane title: "Page (Narratives run)". */
export function siteTopicTitle(topic: SiteTopicName, siteName: string): string {
  return `${topic} (${siteName})`;
}

export interface SiteTopicFrameProps {
  title: string;
  /** The topic's button bar; none for a member's page. */
  bar?: ReactNode;
  children: ReactNode;
  /** The body's classes, replacing its padded column (a full-pane table draws edge to edge). */
  bodyClassName?: string;
}

/** A site topic's frame. */
export function SiteTopicFrame({ title, bar, children, bodyClassName }: SiteTopicFrameProps) {
  const node = <span className="min-w-0 truncate">{title}</span>;
  const { hoisted, portal } = useDetailTitle(node);
  return (
    <div className="flex min-h-full min-w-0 flex-col">
      {hoisted ? (
        portal
      ) : (
        <h2 className="flex min-w-0 items-center px-6 pt-6 pb-3 text-lg font-semibold text-apt-text">{node}</h2>
      )}
      {bar}
      <div className={cn("flex min-w-0 flex-col gap-4 p-6", bodyClassName)}>{children}</div>
    </div>
  );
}
