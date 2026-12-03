"use client";

// One site in the detail panel. For a manager: the title and the site's controls, hoisted into the
// detail header, the inactive or archived banner, and the live page through the manager routes.
// For a member: the title and the live page through the visitor routes, no controls.

import type { ReactNode } from "react";
import { ArrowLeft, PanelsTopLeft } from "lucide-react";
import { Button } from "@adh-sdk/ui/components/button";
import { EmptyState } from "@adh-sdk/ui/components/empty-state";
import { ErrorText } from "@adh-sdk/ui/components/error-text";
import { useDetailTitle } from "@adh-sdk/ui/blocks/detail-title";
import { isNotFound } from "@adh-sdk/data";
import {
  useAdhSiteMutations,
  useManagedSite,
  ownerSiteAt,
  useOwnerSites,
  type AdhSiteMutations,
} from "@adh-sdk/data/adh-sites";
import { LiveSite } from "@adh-sdk/site-renderer/live";
import { SiteHeaderControls } from "./SiteHeaderControls";
import { SiteStateBanner } from "./SiteStateBanner";
import { useSitesContext } from "./sites-scope";

export interface SiteViewPaneProps {
  slug: string;
}

/** One site in the detail panel. */
export function SiteViewPane({ slug }: SiteViewPaneProps) {
  const { canManage } = useSitesContext();
  return canManage ? <ManagedSiteView slug={slug} /> : <MemberSiteView slug={slug} />;
}

/** The message of the write that failed last, so a newer failure replaces an older one. */
function latestError(mutations: AdhSiteMutations): string | undefined {
  const failed = [mutations.setState, mutations.update, mutations.extend].filter((m) => m.error);
  failed.sort((a, b) => b.submittedAt - a.submittedAt);
  return failed[0]?.error?.message;
}

/** The pane's title row: the title on the left and, for a manager, the controls right-aligned.
 *  Hoisted into the detail header when the stack has one, drawn atop the pane otherwise. Render
 *  `head` first in the pane, whatever its body. */
function useSiteTitle(title: string, controls: ReactNode): ReactNode {
  const node = (
    <span className="flex w-full min-w-0 items-center gap-3">
      <span className="min-w-0 truncate">{title}</span>
      {controls ? <span className="ml-auto flex shrink-0 items-center">{controls}</span> : null}
    </span>
  );
  const { hoisted, portal } = useDetailTitle(node);
  return hoisted ? (
    portal
  ) : (
    <h2 className="flex min-w-0 items-center text-lg font-semibold text-apt-text">{node}</h2>
  );
}

/** "This site doesn't exist", with the way back to the list. */
function MissingSite() {
  const { navigate } = useSitesContext();
  return (
    <EmptyState
      icon={<PanelsTopLeft aria-hidden />}
      title={<span className="text-base font-semibold text-apt-text">This site doesn&apos;t exist</span>}
      description="It may have been deleted or renamed."
      action={
        <Button variant="outline" size="sm" onClick={() => navigate({ kind: "list" })}>
          <ArrowLeft aria-hidden />
          Back to Sites
        </Button>
      }
    />
  );
}

function ManagedSiteView({ slug }: { slug: string }) {
  const { ecosystemId } = useSitesContext();
  const query = useManagedSite(ecosystemId, slug);
  const mutations = useAdhSiteMutations(ecosystemId);
  const site = query.data;
  const missing = query.isError && isNotFound(query.error);

  const head = useSiteTitle(
    site?.title || slug,
    site ? <SiteHeaderControls site={site} mutations={mutations} /> : null,
  );

  return (
    <div className="flex min-w-0 flex-col gap-4 p-6">
      {head}
      {missing ? (
        <MissingSite />
      ) : (
        <>
          <ErrorText error={latestError(mutations)} className="-mt-2 text-xs" />
          {/* A failed background refetch keeps the cached site on screen with the error inline;
              the full error replaces the page only when there is nothing cached to draw. */}
          {query.isError && !site ? (
            <ErrorText error={query.error.message} />
          ) : (
            <>
              {query.isError && <ErrorText error={query.error.message} className="-mt-2 text-xs" />}
              {site && <SiteStateBanner site={site} mutations={mutations} />}
              <LiveSite target={{ kind: "manager", ecosystemId, slug }} />
            </>
          )}
        </>
      )}
    </div>
  );
}

function MemberSiteView({ slug }: { slug: string }) {
  const { owner } = useSitesContext();
  // The feature's rail reads the same list, so this is a cache hit; it names the site and tells a
  // missing one apart from one still loading.
  const owned = useOwnerSites(owner);
  // The list can hold the slug twice, once per ecosystem: the same row the rail shows.
  const { site } = ownerSiteAt(owned.data, owner, slug);
  const missing = owned.isSuccess && !site;

  const head = useSiteTitle(site?.title || slug, null);

  return (
    <div className="flex min-w-0 flex-col gap-4 p-6">
      {head}
      {missing ? (
        <MissingSite />
      ) : (
        // Read by the site's own address once the list names it: the workspace's handle answers
        // the workspace's own ecosystem first, which may hold another site of the same slug.
        <LiveSite target={{ kind: "visitor", owner: site?.address?.ecosystem ?? owner, slug }} />
      )}
    </div>
  );
}
