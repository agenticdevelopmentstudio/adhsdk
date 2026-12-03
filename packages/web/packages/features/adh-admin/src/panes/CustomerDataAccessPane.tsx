"use client";

import { useState, useSyncExternalStore, type ReactElement, type ReactNode } from "react";

import { FeatureTitle } from "@adh-sdk/resource";
import { Tabs, TabsList, TabsPanel, TabsTab } from "@adh-sdk/ui/components/tabs";

import { CustomerDataEmergencyTab } from "./CustomerDataEmergencyTab";
import { CustomerDataHistoryTab } from "./CustomerDataHistoryTab";
import { CustomerDataRequestsTab } from "./CustomerDataRequestsTab";

/** The three tabs, in order. The value is what `?tab=` carries. */
export const CUSTOMER_DATA_TABS = [
  { value: "requests", label: "Permission requests" },
  { value: "emergency", label: "Emergency access" },
  { value: "history", label: "Viewing history" },
] as const;

export type CustomerDataTab = (typeof CUSTOMER_DATA_TABS)[number]["value"];

const isTab = (v: string | null): v is CustomerDataTab => CUSTOMER_DATA_TABS.some((t) => t.value === v);

/** Fired after the pane rewrites the address, which `replaceState` does not announce itself. */
const URL_CHANGED = "adh:customer-data-url";

const subscribeToUrl = (onChange: () => void) => {
  window.addEventListener("popstate", onChange);
  window.addEventListener(URL_CHANGED, onChange);
  return () => {
    window.removeEventListener("popstate", onChange);
    window.removeEventListener(URL_CHANGED, onChange);
  };
};

/** The address's query, or null on the server and while hydrating, before the address is known. */
const useSearch = (): string | null =>
  useSyncExternalStore(
    subscribeToUrl,
    () => window.location.search,
    () => null,
  );

/** Rewrite the address's query in place and tell `useSearch`. */
const writeSearch = (edit: (params: URLSearchParams) => void) => {
  const url = new URL(window.location.href);
  edit(url.searchParams);
  window.history.replaceState(window.history.state, "", url);
  window.dispatchEvent(new Event(URL_CHANGED));
};

/**
 * Customer Data Access: everything about support seeing someone's data, on one page. Permission
 * requests asks a person and lists every request; Emergency access opens access without asking;
 * Viewing history shows each page viewed under one access. The tab lives in the address, `?tab=`,
 * and so does the access whose history is shown, `?access=`, so a reload or a shared link shows
 * the same thing; the old /support-grants, /break-glass and /support-access routes can redirect to the right
 * one; it is read with `useSyncExternalStore`, not `useSearchParams`, which would need a Suspense
 * boundary in every page that renders the pane. No tab's content renders until the address is
 * known, so a redirect never draws, or fetches for, the wrong tab first.
 */
export function CustomerDataAccessPane({ help }: { help?: ReactNode } = {}): ReactElement {
  const search = useSearch();
  const query = new URLSearchParams(search ?? "");
  const fromUrl = query.get("tab");
  const tab: CustomerDataTab = isTab(fromUrl) ? fromUrl : "requests";
  const accessId = query.get("access") ?? undefined;

  // Every tab opened stays mounted, so leaving one and coming back keeps what was typed in it and
  // the page it was on. A tab is added while rendering, as React's docs prescribe for state that
  // follows a value, rather than in an effect.
  const [opened, setOpened] = useState<ReadonlySet<CustomerDataTab>>(() => new Set());
  if (search !== null && !opened.has(tab)) setOpened(new Set(opened).add(tab));
  const isOpen = (t: CustomerDataTab) => t === tab || opened.has(t);

  const show = (next: CustomerDataTab) => writeSearch((q) => q.set("tab", next));
  const showHistory = (id: string) =>
    writeSearch((q) => {
      q.set("tab", "history");
      q.set("access", id);
    });

  return (
    <div className="flex min-h-0 min-w-0 flex-1 flex-col">
      <FeatureTitle title="Customer Data Access" help={help} />
      <div className="flex min-h-0 min-w-0 flex-1 flex-col gap-4 overflow-y-auto px-6 pb-8 pt-2">
        <p className="max-w-2xl text-sm text-apt-text">
          Support sometimes needs to see a customer&apos;s data to help them. Ask the person for permission
          first. In an emergency you can open access without asking; the person is told and can end it.
          Every page viewed is recorded.
        </p>
        <Tabs value={tab} onValueChange={(v) => isTab(v as string) && show(v as CustomerDataTab)}>
          <TabsList>
            {CUSTOMER_DATA_TABS.map((t) => (
              <TabsTab key={t.value} value={t.value}>
                {t.label}
              </TabsTab>
            ))}
          </TabsList>
          {search !== null && (
            <>
              <TabsPanel value="requests" keepMounted>
                {isOpen("requests") && <CustomerDataRequestsTab onViewHistory={showHistory} />}
              </TabsPanel>
              <TabsPanel value="emergency" keepMounted>
                {isOpen("emergency") && <CustomerDataEmergencyTab />}
              </TabsPanel>
              <TabsPanel value="history" keepMounted>
                {/* Keyed by the access, so another access starts the tab afresh. */}
                {isOpen("history") && (
                  <CustomerDataHistoryTab key={accessId ?? ""} accessId={accessId} onAccessIdChange={showHistory} />
                )}
              </TabsPanel>
            </>
          )}
        </Tabs>
      </div>
    </div>
  );
}
