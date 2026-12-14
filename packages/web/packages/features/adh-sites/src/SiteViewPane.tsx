"use client";

// One site in the detail panel. For a manager it is the Page topic: "Page (<name>)" in the title
// row, the site's button bar under it, the summary line, the inactive notice, and the live page
// through the manager routes. For a member: the site's name, a bar with Open Site alone, and the
// live page through the visitor routes. Before its data arrives the page shows the waiting states in
// ./SiteWaiting.tsx: a manager's names each part and offers the way to the Data topic.

import { useMemo } from "react";
import { ArrowLeft, PanelsTopLeft } from "lucide-react";
import { ButtonBar } from "@adh-sdk/ui/blocks";
import { Button } from "@adh-sdk/ui/components/button";
import { EmptyState } from "@adh-sdk/ui/components/empty-state";
import { ErrorText } from "@adh-sdk/ui/components/error-text";
import { isNotFound } from "@adh-sdk/data";
import {
  useAdhSiteMutations,
  useManagedSite,
  ownerSiteAt,
  useOwnerSites,
  type AdhSiteMutations,
} from "@adh-sdk/data/adh-sites";
import { LiveSite } from "@adh-sdk/site-renderer/live";
import { siteDisplayName } from "./site-badges";
import { OpenSiteButton } from "./OpenSiteButton";
import { siteAddressUrl, usePageOrigin } from "./site-address";
import { SiteButtonBar } from "./SiteButtonBar";
import { SiteStateBanner } from "./SiteStateBanner";
import { SiteSummaryLine } from "./SiteSummaryLine";
import { PaneReadError } from "./site-pane-parts";
import { SiteTopicFrame, siteTopicTitle } from "./SiteTopicFrame";
import { useSitesContext } from "./sites-scope";
import { ManagerNoPage, ManagerUnfed, VisitorUnfed, managerEmptyPart, useManagedSiteParts } from "./SiteWaiting";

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

/** "This site doesn't exist", with the way back to the list. */
export function MissingSite() {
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
  const { ecosystemId, navigate } = useSitesContext();
  // The frame (name, bar, summary) draws from the list's row until the site's own read lands.
  const query = useManagedSite(ecosystemId, slug, { frameFromList: true });
  const mutations = useAdhSiteMutations(ecosystemId);
  const site = query.data;
  const missing = query.isError && isNotFound(query.error);
  // The page (and so its feed) draws only when the site is neither missing nor failed with
  // nothing cached: the parts read the feed only then, so a missing site opens no stream.
  const failed = query.isError && !site;
  const showsPage = !missing && !failed;
  const parts = useManagedSiteParts(showsPage ? { ecosystemId, slug } : null);
  const renderEmptyPart = useMemo(
    () => managerEmptyPart(parts, () => navigate({ kind: "data", slug })),
    [parts, navigate, slug],
  );

  return (
    <SiteTopicFrame
      title={siteTopicTitle("Page", site ? siteDisplayName(site) : slug)}
      bar={site && !missing ? <SiteButtonBar site={site} mutations={mutations} /> : null}
    >
      {missing ? (
        <MissingSite />
      ) : (
        <>
          {site && <SiteSummaryLine site={site} />}
          <ErrorText error={latestError(mutations)} className="text-xs" />
          {/* A failed background refetch keeps the cached site on screen with the error inline;
              the full error replaces the page only when there is nothing cached to draw. */}
          {failed ? (
            <PaneReadError
              title="Couldn't load this site"
              error={query.error.message}
              onRetry={() => void query.refetch()}
            />
          ) : (
            <>
              {query.isError && <ErrorText error={query.error.message} className="text-xs" />}
              {site && <SiteStateBanner site={site} />}
              <LiveSite
                target={{ kind: "manager", ecosystemId, slug }}
                unfed={<ManagerUnfed ecosystemId={ecosystemId} slug={slug} />}
                noPage={<ManagerNoPage slug={slug} />}
                renderEmptyPart={renderEmptyPart}
              />
            </>
          )}
        </>
      )}
    </SiteTopicFrame>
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
  const origin = usePageOrigin();
  // The site's public address, once the list names it: the one it answers, else its handle's.
  const url = site ? siteAddressUrl(origin, site, site.address?.ecosystem ?? owner) : null;

  return (
    <SiteTopicFrame
      title={site ? siteDisplayName(site) : slug}
      // The page alone otherwise: Open Site is the member's one action.
      bar={
        missing ? null : (
          <ButtonBar ariaLabel="Site actions">
            <OpenSiteButton url={url} />
          </ButtonBar>
        )
      }
    >
      {missing ? (
        <MissingSite />
      ) : (
        // Read by the site's own address once the list names it: the workspace's handle answers
        // the workspace's own ecosystem first, which may hold another site of the same slug.
        <LiveSite
          target={{ kind: "visitor", owner: site?.address?.ecosystem ?? owner, slug }}
          unfed={<VisitorUnfed />}
          noPage={<VisitorUnfed />}
        />
      )}
    </SiteTopicFrame>
  );
}
