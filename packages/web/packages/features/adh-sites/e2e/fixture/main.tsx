/**
 * The host the Sites flow specs open: ONE real pane (Data, Files or Archived), or a site's settings
 * dialog, inside the Sites scope, over the real data tier and the toolkit query client. Nothing is mocked here; the spec
 * answers every `/api/ecosystem/sites/eco-1/...` call the pane makes with `page.route`.
 *
 *   ?pane=data|files|archived|settings
 *
 * The site is `narratives-run` in ecosystem `eco-1`. Every navigation the pane asks for is written
 * into `output[name="navigated"]`, so a spec can read it.
 */
import { StrictMode, useState } from "react";
import { createRoot } from "react-dom/client";
import { ToolkitQueryProvider } from "@adh-sdk/data/query";
import { ArchivedSitesPane } from "../../src/ArchivedSitesPane";
import { SiteDataPane } from "../../src/SiteDataPane";
import { SiteFilesPane } from "../../src/SiteFilesPane";
import { SiteSettingsDialog } from "../../src/SiteSettingsDialog";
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
            <SiteSettingsDialog slug="narratives-run" />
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
