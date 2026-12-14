/**
 * The host the Sites flow specs open: ONE real pane (Data, Files, Archived, or a site's Settings,
 * Design or CLI topic), a site's Page topic (`page`: the live page as its manager sees it), the New site wizard
 * (`wizard`, opened on Starting point), or the visitor's site
 * (`visitor`: `AdhSitesVisitorFeature` on `/acme/sites/narratives-run`, signed out), inside the
 * Sites scope, over the real data tier and the toolkit query client. Nothing is mocked here; the
 * spec answers every `/api/...` call the pane makes with `page.route`.
 *
 *   ?pane=data|files|archived|settings|design|cli|page|wizard|visitor
 *
 * The site is `narratives-run` in ecosystem `eco-1`. Every navigation the pane asks for is written
 * into `output[name="navigated"]`, so a spec can read it.
 */
import { StrictMode, useState } from "react";
import { createRoot } from "react-dom/client";
import { ToolkitQueryProvider } from "@adh-sdk/data/query";
import { AdhSitesVisitorFeature } from "../../src/AdhSitesVisitorFeature";
import { ArchivedSitesPane } from "../../src/ArchivedSitesPane";
import { NewSiteWizard } from "../../src/NewSiteWizard";
import { SiteDataPane } from "../../src/SiteDataPane";
import { SiteFilesPane } from "../../src/SiteFilesPane";
import { SiteCliPane } from "../../src/SiteCliPane";
import { SiteDesignPane } from "../../src/SiteDesignPane";
import { SiteSettingsPane } from "../../src/SiteSettingsPane";
import { SiteViewPane } from "../../src/SiteViewPane";
import { SitesScopeContext, type SitesScopeValue } from "../../src/sites-scope";
import type { SitesView } from "../../src/sites-path";
import "./fixture.css";

const pane = new URLSearchParams(window.location.search).get("pane") ?? "data";

function Host() {
  const [navigated, setNavigated] = useState("");
  const scope: SitesScopeValue = {
    ecosystemId: "eco-1",
    canManage: true,
    owner: "acme",
    siteHandle: "acme",
    workspaceSlug: "acme",
    navigate: (view: SitesView) => setNavigated(JSON.stringify(view)),
    now: Date.now(),
  };
  return (
    <ToolkitQueryProvider>
      <SitesScopeContext.Provider value={scope}>
        <output name="navigated" hidden>
          {navigated}
        </output>
        <div className="h-dvh overflow-auto">
          {pane === "files" ? (
            <SiteFilesPane slug="narratives-run" />
          ) : pane === "archived" ? (
            <ArchivedSitesPane />
          ) : pane === "settings" ? (
            <SiteSettingsPane slug="narratives-run" />
          ) : pane === "design" ? (
            <SiteDesignPane slug="narratives-run" />
          ) : pane === "cli" ? (
            <SiteCliPane slug="narratives-run" />
          ) : pane === "wizard" ? (
            <NewSiteWizard
              takenSlugs={new Set()}
              onClose={() => setNavigated("closed")}
              onCreated={(site) => setNavigated(JSON.stringify({ created: site.slug }))}
            />
          ) : pane === "page" ? (
            <SiteViewPane slug="narratives-run" />
          ) : pane === "visitor" ? (
            <AdhSitesVisitorFeature
              owner="acme"
              path={["narratives-run"]}
              navigate={(segments) => setNavigated(JSON.stringify(segments))}
              signInHref="/sign-in"
            />
          ) : (
            <SiteDataPane slug="narratives-run" />
          )}
        </div>
      </SitesScopeContext.Provider>
    </ToolkitQueryProvider>
  );
}

createRoot(document.getElementById("root")!).render(
  <StrictMode>
    <Host />
  </StrictMode>,
);
