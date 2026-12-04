"use client";

// The Sites pages as a visitor sees them: someone signed out, or signed in but not a member of the
// workspace. The owner's header over the list of the sites they may see, one site with a slim owner
// and title bar, or "This site is not available". No rail level, no management control, and no
// workspace or tenant context: every read is the visitor's own (the owner list and the site's
// visitor routes, each signed out when the reader is).

import { useEffect, useRef, type ReactElement, type ReactNode } from "react";
import { Lock } from "lucide-react";
import { Avatar, AvatarFallback, AvatarImage } from "@adh-sdk/ui/components/avatar";
import { buttonVariants } from "@adh-sdk/ui/components/button";
import { Card } from "@adh-sdk/ui/components/card";
import { EmptyState } from "@adh-sdk/ui/components/empty-state";
import { cn } from "@adh-sdk/ui/lib/utils";
import { usePublicPrincipal, type ProfilePrincipal } from "@adh-sdk/adh/profile";
import {
  ownerSiteAt,
  ownerSitesBySlug,
  pathElsewhere,
  useOwnerSites,
  useSiteFeed,
  useSiteReaderSignedIn,
  type AdhOwnerSite,
} from "@adh-sdk/data/adh-sites";
import { LiveSite } from "@adh-sdk/site-renderer/live";
import { SiteVisibilityChip, siteDisplayName } from "./site-badges";
import { agoText } from "./site-time";
import { parseSitesPath } from "./sites-path";
import { useSitesNow } from "./sites-scope";
import { VisitorUnfed } from "./SiteWaiting";

export interface AdhSitesVisitorFeatureProps {
  /**
   * The handle whose sites to show, the `<owner>` in `/<owner>/sites`: an ecosystem's site handle,
   * or a workspace's handle (its own ecosystem, and every site's address before migration 0341).
   */
  owner: string;
  /** The path segments below `/<owner>/sites`. */
  path: readonly string[];
  /** Go to new segments below `/<owner>/sites`. */
  navigate: (segments: string[]) => void;
  /** The host's sign-in link, returning to this page; offered on "not available" when signed out. */
  signInHref: string;
  /**
   * The site that was asked for is served at another address now (`/<ecosystem>/sites/<site>`):
   * the host replaces the URL with this path. A public site is redirected by the host's server
   * before the page draws; this covers a site only a signed-in reader may see, and a row of the
   * list that is served under another handle, when it is opened.
   */
  onMoved?: (path: string) => void;
}

function errorText(err: unknown): string {
  return err instanceof Error ? err.message : String(err);
}

/** The owner as the page names them: the principal's display name, else `@owner`. */
function ownerName(owner: string, principal: ProfilePrincipal | null): string {
  return principal?.displayName || `@${owner}`;
}

/** The owner's avatar: their picture when they have one, else the first letter of their name. */
function OwnerAvatar({ name, principal, className }: { name: string; principal: ProfilePrincipal | null; className?: string }) {
  const initial = name.replace(/^@/, "").charAt(0).toUpperCase();
  return (
    <Avatar className={cn("shrink-0", className)}>
      {principal?.avatarUrl ? <AvatarImage src={principal.avatarUrl} alt="" /> : null}
      <AvatarFallback>{initial}</AvatarFallback>
    </Avatar>
  );
}

/**
 * Not available: a site the visitor may not see, an inactive, archived or missing one, and every
 * manager path, all alike, so the page never says which. Sign in only for a signed-out visitor; a
 * signed-in one is already the account the site would have been shared with, or is not.
 */
function NotAvailable({ signInHref }: { signInHref: string }) {
  // Through the hook, not a direct read: the server renders signed out, and hydration must match.
  const signedIn = useSiteReaderSignedIn();
  return (
    <EmptyState
      className="py-16"
      icon={<Lock aria-hidden />}
      title={<span className="text-base font-semibold text-apt-text">This site is not available</span>}
      description="It may be private, inactive, or it may not exist. If it was shared with you, sign in with the account it was shared with."
      action={
        signedIn ? undefined : (
          <a href={signInHref} className={cn(buttonVariants({ variant: "outline", size: "sm" }), "mt-3")}>
            Sign in
          </a>
        )
      }
    />
  );
}

/** One site in the visitor's list: its title (the link to it), description, visibility and the
 *  relative "Updated" time. */
function VisitorSiteCard({ site, now, onOpen }: { site: AdhOwnerSite; now: number; onOpen: () => void }) {
  return (
    <li>
      <Card className="relative gap-2 px-5 py-4 transition-colors hover:bg-apt-surface-2">
        {/* The title's button stretches over the whole card, so the card opens the site while its
            accessible name stays the site's title. */}
        <button
          type="button"
          onClick={onOpen}
          className="text-left font-semibold text-apt-text after:absolute after:inset-0 after:rounded-xl focus-visible:outline-none focus-visible:after:ring-3 focus-visible:after:ring-ring/50"
        >
          {siteDisplayName(site)}
        </button>
        {site.description ? <p className="m-0 text-sm text-apt-text-muted">{site.description}</p> : null}
        <div className="flex flex-wrap items-center gap-3 text-xs text-apt-text-dim">
          <SiteVisibilityChip visibility={site.visibility} />
          {site.updatedAt ? <span>Updated {agoText(site.updatedAt, now)}</span> : null}
        </div>
      </Card>
    </li>
  );
}

/** The list: the owner's header, then the sites the visitor may see, or "Nothing to see here". */
function VisitorList({
  owner,
  principal,
  navigate,
  onMoved,
}: {
  owner: string;
  principal: ProfilePrincipal | null;
  navigate: (segments: string[]) => void;
  onMoved?: (path: string) => void;
}) {
  const now = useSitesNow();
  const list = useOwnerSites(owner);
  const name = ownerName(owner, principal);
  // A workspace's list can hold one slug twice, once per ecosystem. With an `onMoved` every row is
  // listed, and one served under another handle opens at its own address. A host that does not
  // redirect can only open a row by its slug below this owner, which names the one the backend
  // picks, so it gets one row per slug and never a card that opens a different site.
  const rows = list.data ?? [];
  const reachable = onMoved ? rows : ownerSitesBySlug(rows, owner);
  // Only active sites are listed: an inactive or archived one would open on "not available", and
  // the list must not hint that it exists.
  const sites = reachable.filter((s) => s.state === "active");

  const open = (site: AdhOwnerSite) => {
    const elsewhere = pathElsewhere(site, owner);
    if (elsewhere && onMoved) onMoved(elsewhere);
    else navigate([site.slug]);
  };

  let body: ReactNode;
  if (list.isPending) body = <EmptyState title="Loading…" />;
  else if (list.isError)
    body = <EmptyState title="Couldn't load the sites." description={errorText(list.error)} />;
  else if (sites.length === 0)
    body = (
      <EmptyState
        className="py-8"
        title={<span className="text-base font-semibold text-apt-text">Nothing to see here</span>}
        description={`${name} has no public sites right now.`}
      />
    );
  else
    body = (
      <ul aria-label="Sites" className="m-0 flex list-none flex-col gap-3 p-0">
        {sites.map((site) => (
          // Keyed by id: a workspace's list can hold one slug twice, once per ecosystem.
          <VisitorSiteCard key={site.id} site={site} now={now} onOpen={() => open(site)} />
        ))}
      </ul>
    );

  return (
    <div className="mx-auto flex w-full max-w-3xl flex-col gap-6 p-6">
      <header className="flex items-center gap-4">
        <OwnerAvatar name={name} principal={principal} className="size-14" />
        <div className="min-w-0">
          <h2 className="m-0 truncate text-xl font-semibold text-apt-text">{name}</h2>
          <p className="m-0 text-sm text-apt-text-muted">@{owner} · Sites</p>
        </div>
      </header>
      {body}
    </div>
  );
}

/** One site: the slim owner and title bar, then the live page through the visitor routes. */
function VisitorSite({
  owner,
  slug,
  principal,
  navigate,
  signInHref,
  onMoved,
}: {
  owner: string;
  slug: string;
  principal: ProfilePrincipal | null;
  navigate: (segments: string[]) => void;
  signInHref: string;
  onMoved?: (path: string) => void;
}) {
  const target = { kind: "visitor", owner, slug } as const;
  // The site the backend answers for this address, from the same shared feed LiveSite reads (one
  // subscription, keyed by the target). An old address (the workspace's, or a handle the ecosystem
  // gave up) answers the site with the address it has now: go there. Only the backend's answer
  // says so: the visitor's list holds only the rows this reader may see, so a twin of another
  // ecosystem there is no move when the owner's own site of that slug is hidden from them.
  const feed = useSiteFeed(target);
  const movedTo = pathElsewhere(feed.site, owner);
  // The list names the site until the feed answers; a cache hit when the visitor came from it.
  // Its row is used only when it is served here: a twin elsewhere may not be this address's site.
  const list = useOwnerSites(owner);
  const listed = ownerSiteAt(list.data, owner, slug);
  const site = feed.site ?? (listed.movedTo ? undefined : listed.site);
  // Told once per address: a host passes a new `onMoved` on every render, so it is read through
  // a ref and the effect waits on the address alone.
  const onMovedRef = useRef(onMoved);
  useEffect(() => {
    onMovedRef.current = onMoved;
  });
  useEffect(() => {
    if (movedTo) onMovedRef.current?.(movedTo);
  }, [movedTo]);
  const name = ownerName(owner, principal);

  return (
    <div className="flex min-w-0 flex-col">
      <nav
        aria-label="Site"
        className="flex min-w-0 items-center gap-2 border-b border-apt-border px-4 py-2 text-sm text-apt-text-muted"
      >
        <OwnerAvatar name={name} principal={principal} className="size-5 text-[0.55rem]" />
        <button
          type="button"
          onClick={() => navigate([])}
          className="truncate text-apt-text-muted hover:text-apt-text hover:underline"
        >
          {name}
        </button>
        <span className="text-apt-text-dim" aria-hidden>
          /
        </span>
        <span className="truncate font-semibold text-apt-text">{site ? siteDisplayName(site) : slug}</span>
      </nav>
      <div className="p-6">
        <LiveSite
          target={target}
          gone={<NotAvailable signInHref={signInHref} />}
          unfed={<VisitorUnfed />}
          noPage={<VisitorUnfed />}
        />
      </div>
    </div>
  );
}

/**
 * The Sites pages for a visitor, at the same paths a member uses: `[]` the owner's list, `[slug]`
 * one site. Every other path (`archived`, `new`, a site's `settings` or `layout`) is a manager's
 * page and draws "not available".
 */
export function AdhSitesVisitorFeature({
  owner,
  path,
  navigate,
  signInHref,
  onMoved,
}: AdhSitesVisitorFeatureProps): ReactElement {
  const { principal } = usePublicPrincipal(owner);
  const view = parseSitesPath(path);

  if (view.kind === "list" && !view.archived)
    return <VisitorList owner={owner} principal={principal} navigate={navigate} onMoved={onMoved} />;
  if (view.kind === "site")
    return (
      <VisitorSite
        key={view.slug}
        owner={owner}
        slug={view.slug}
        principal={principal}
        navigate={navigate}
        signInHref={signInHref}
        onMoved={onMoved}
      />
    );
  return (
    <div className="p-6">
      <NotAvailable signInHref={signInHref} />
    </div>
  );
}
