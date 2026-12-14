"use client";

// What a site shows before its data arrives (phase 6 of the Sites redesign). LiveSite decides when
// (unfed, no page, an empty part); these are the what.
//
// - A manager whose page has had nothing pushed sees one panel: "This site has no data yet", a
//   line per part named for what a visitor will see, the way to the Data topic, and "Listening.".
// - Once some data has arrived, each part still empty draws its own block in its place, saying it
//   has no data yet, with the way to the Data topic.
// - Neither shows a command or names the command line or MCP: those are the CLI topic's.
// - A visitor or member sees "Nothing has been published here yet", never a key, and an empty part
//   draws nothing.
// - A site with nothing to draw says its layout is empty; a manager gets the way to Design.

import { useMemo, type ReactNode } from "react";
import { Database, LayoutTemplate, PanelsTopLeft } from "lucide-react";
import { Button } from "@adh-sdk/ui/components/button";
import { EmptyState } from "@adh-sdk/ui/components/empty-state";
import { useSiteFeed } from "@adh-sdk/data/adh-sites";
import { siteDocumentOf, type SiteEmptyPart } from "@adh-sdk/site-renderer";
import { siteDisplayName } from "./site-badges";
import { siteEmptyPartsOf, sitePartCommands, type SitePart } from "./site-push-commands";
import { useSitesContext } from "./sites-scope";

/** The numbers a count line spells out; larger ones are written as digits. */
const NUMBER_WORDS = ["zero", "one", "two", "three", "four", "five", "six", "seven", "eight", "nine"];

/** "It has three parts." / "It has one part.": small numbers spelled out, as prose does. */
export function partCountLine(count: number): string {
  const number = NUMBER_WORDS[count] ?? String(count);
  return `It has ${number} ${count === 1 ? "part" : "parts"}.`;
}

/**
 * The parts of a managed site's page, each with its commands, from the same shared feed LiveSite
 * reads (one subscription per site): empty until the site's document has arrived. A null site
 * reads nothing, so a pane that is not drawing the page opens no feed for it.
 */
export function useManagedSiteParts(site: { ecosystemId: string; slug: string } | null): SitePart[] {
  const feed = useSiteFeed(site ? { kind: "manager", ecosystemId: site.ecosystemId, slug: site.slug } : null);
  const document = feed.site ? siteDocumentOf(feed.site.document) : null;
  const ecosystemId = site?.ecosystemId ?? null;
  const slug = site?.slug ?? null;
  return useMemo(
    () => (document && ecosystemId !== null && slug !== null ? sitePartCommands({ ecosystemId, slug, document }) : []),
    [document, ecosystemId, slug],
  );
}

/** The way from a waiting state to the site's Data topic, where each part's data is written. */
function OpenDataButton({ onOpenData }: { onOpenData: () => void }) {
  return (
    <Button variant="outline" size="sm" className="self-start" onClick={onOpenData}>
      <Database data-icon="inline-start" aria-hidden />
      Open Data
    </Button>
  );
}

/** One line of the unfed panel: the part's name, its line, and "no data yet". */
function UnfedPartBlock({ part }: { part: SitePart }) {
  return (
    <li className="flex min-w-0 flex-wrap items-baseline gap-x-2">
      <span className="font-semibold text-apt-text">{part.name}</span>
      <span className="text-apt-text-muted">{part.line}</span>
      <span className="ml-auto text-xs text-apt-text-dim">no data yet</span>
    </li>
  );
}

/**
 * A manager's page when it reads data and nothing has been pushed: the site's title (and its
 * description, when it has one), then the panel with a line per part and the way to Data.
 */
export function ManagerUnfed({ ecosystemId, slug }: { ecosystemId: string; slug: string }) {
  const { navigate } = useSitesContext();
  const feed = useSiteFeed({ kind: "manager", ecosystemId, slug });
  const parts = useManagedSiteParts({ ecosystemId, slug });
  const site = feed.site;
  return (
    <div className="flex min-w-0 flex-col gap-4">
      {site && (
        <header className="flex flex-col gap-1">
          <h1 className="m-0 text-2xl font-semibold text-apt-text">{siteDisplayName(site)}</h1>
          {site.description ? <p className="m-0 text-sm text-apt-text-muted">{site.description}</p> : null}
        </header>
      )}
      <section
        aria-label="This site has no data yet"
        className="flex min-w-0 flex-col gap-4 rounded-lg border border-dashed border-apt-border p-5 text-sm"
      >
        <div className="flex flex-col gap-1">
          <h2 className="m-0 text-base font-semibold text-apt-text">This site has no data yet</h2>
          <p className="m-0 text-apt-text-muted">
            The page is live, and it is empty because nothing has been sent to it. {partCountLine(parts.length)} Fill
            them in from the Data topic, and each part appears here at once.
          </p>
        </div>
        <ul className="m-0 flex list-none flex-col gap-2 p-0">
          {parts.map((part) => (
            <UnfedPartBlock key={part.ref} part={part} />
          ))}
        </ul>
        <OpenDataButton onOpenData={() => navigate({ kind: "data", slug })} />
        <p className="m-0 text-apt-text-dim">Listening. This page redraws by itself the moment the first value arrives.</p>
      </section>
    </div>
  );
}

/**
 * A manager's `renderEmptyPart`: "<Name> has no data yet." for the part it is still waiting on
 * (the first key its missing props are bound to, `siteEmptyPartsOf`), in the element's place, with
 * the way to the Data topic (`onOpenData`). An image or file link nobody has chosen a file for
 * says "<Name>: No file chosen", and a file list holding no files "<Name>: No files in this list
 * yet". An element that reads no part (a heading with no text) draws nothing.
 */
export function managerEmptyPart(
  parts: readonly SitePart[],
  onOpenData: () => void,
): (empty: SiteEmptyPart) => ReactNode {
  return function ManagerEmptyPart(empty) {
    if (empty.noFile || empty.noFiles) {
      return (
        <div className="flex min-w-0 flex-col gap-2 rounded-lg border border-dashed border-apt-border p-4 text-sm">
          <p className="m-0 text-apt-text-muted">
            <span className="font-semibold text-apt-text">{empty.name}</span>:{" "}
            {empty.noFiles ? "No files in this list yet" : "No file chosen"}
          </p>
        </div>
      );
    }
    const waiting = siteEmptyPartsOf(parts, empty);
    const first = waiting[0];
    if (!first) return null;
    return (
      <div className="flex min-w-0 flex-col gap-2 rounded-lg border border-dashed border-apt-border p-4 text-sm">
        <p className="m-0 text-apt-text-muted">
          <span className="font-semibold text-apt-text">{first.name}</span> has no data yet.
        </p>
        <OpenDataButton onOpenData={onOpenData} />
      </div>
    );
  };
}

/** A visitor's or member's page when it reads data and nothing has been published to it. */
export function VisitorUnfed() {
  return (
    <EmptyState
      icon={<PanelsTopLeft aria-hidden />}
      title={<span className="text-base font-semibold text-apt-text">Nothing has been published here yet</span>}
      description="This page is set up but has not been sent anything to show. It fills in by itself when something arrives, so you can leave it open."
    />
  );
}

/** A manager's site with nothing to draw: its layout is empty. The button opens its Design topic. */
export function ManagerNoPage({ slug }: { slug: string }) {
  const { navigate } = useSitesContext();
  return (
    <EmptyState
      icon={<PanelsTopLeft aria-hidden />}
      title={<span className="text-base font-semibold text-apt-text">This site has no page yet</span>}
      description="Its layout is empty, so there is nothing to draw. Add elements in its Design."
      action={
        <Button variant="outline" size="sm" onClick={() => navigate({ kind: "design", slug })}>
          <LayoutTemplate data-icon="inline-start" aria-hidden />
          Open Design
        </Button>
      }
    />
  );
}
