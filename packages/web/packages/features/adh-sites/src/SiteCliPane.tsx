"use client";

// A site's CLI topic, at `[<slug>, "cli"]`: "CLI (<name>)" over the topic's button bar (Open
// Site), then the `adh` commands for this site, each in a code block with its copy button and the
// site's own `-E <ecosystem> <slug>` (./site-push-commands.ts `siteCliCommands`), and the one line
// about a model doing the same through MCP. The one place in the feature that names the command
// line or MCP: the other topics, the wizard and the waiting states do not. Managers only.

import type { ReactElement } from "react";
import { isNotFound } from "@adh-sdk/data";
import { useManagedSite, type AdhManagedSite } from "@adh-sdk/data/adh-sites";
import { siteDocumentOf } from "@adh-sdk/site-renderer";
import { ButtonBar, TableSkeleton } from "@adh-sdk/ui/blocks";
import { CodeSnippet } from "@adh-sdk/ui/components/code-snippet";
import { siteAddressUrl, usePageOrigin } from "./site-address";
import { siteDisplayName } from "./site-badges";
import { siteCliCommands } from "./site-push-commands";
import { OpenSiteButton } from "./OpenSiteButton";
import { PaneReadError } from "./site-pane-parts";
import { SiteTopicFrame, siteTopicTitle } from "./SiteTopicFrame";
import { MissingSite } from "./SiteViewPane";
import { useSitesContext } from "./sites-scope";

export interface SiteCliPaneProps {
  slug: string;
}

/** The topic's one line on MCP. */
export const SITE_CLI_MCP_LINE = "A model connected through MCP can do the same with its sites tools.";

/** A site's CLI topic. Waits for the site's own read: the commands come from its page. */
export function SiteCliPane({ slug }: SiteCliPaneProps): ReactElement {
  const { ecosystemId } = useSitesContext();
  const query = useManagedSite(ecosystemId, slug, { frameFromList: true });
  const site = query.data;
  const title = siteTopicTitle("CLI", site ? siteDisplayName(site) : slug);
  if (query.isError && isNotFound(query.error)) {
    return (
      <SiteTopicFrame title={title}>
        <MissingSite />
      </SiteTopicFrame>
    );
  }
  if (!site || query.isPlaceholderData || site.document === undefined) {
    return (
      <SiteTopicFrame title={title}>
        {query.isError ? (
          <PaneReadError
            title="Couldn't load this site"
            error={query.error.message}
            onRetry={() => void query.refetch()}
          />
        ) : (
          <TableSkeleton label="Loading the commands" />
        )}
      </SiteTopicFrame>
    );
  }
  return <SiteCliTopic site={site} />;
}

function SiteCliTopic({ site }: { site: AdhManagedSite }): ReactElement {
  const { ecosystemId, siteHandle } = useSitesContext();
  const siteUrl = siteAddressUrl(usePageOrigin(), site, siteHandle);
  const document = siteDocumentOf(site.document) ?? { schemaVersion: 1, root: [], elements: {} };
  const commands = siteCliCommands({ ecosystemId, slug: site.slug, document });
  return (
    <SiteTopicFrame
      title={siteTopicTitle("CLI", siteDisplayName(site))}
      bar={
        <ButtonBar ariaLabel="CLI actions">
          <OpenSiteButton url={siteUrl} />
        </ButtonBar>
      }
    >
      <p className="m-0 text-sm text-apt-text-muted">
        Send this site its data from a terminal with the <code className="font-mono">adh</code> command line. Each
        command is ready to copy.
      </p>
      <ul aria-label="Commands" className="m-0 flex list-none flex-col gap-4 p-0">
        {commands.map((c) => (
          <li key={c.ref} data-command={c.ref} className="flex min-w-0 flex-col gap-1.5">
            <span className="text-xs text-apt-text-muted">{c.label}</span>
            <CodeSnippet code={c.command} wrap />
          </li>
        ))}
      </ul>
      <p className="m-0 text-sm text-apt-text-muted">{SITE_CLI_MCP_LINE}</p>
    </SiteTopicFrame>
  );
}
