"use client";

import { useEffect, useState, type ReactElement, type ReactNode } from "react";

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

/**
 * Customer Data Access: everything about support seeing someone's data, on one page. Permission
 * requests asks a person and lists every request; Emergency access opens access without asking;
 * Viewing history shows each page viewed under one access. The tab is kept in `?tab=` so the old
 * /support-grants, /break-glass and /support-access routes can redirect to the right one. It is
 * read from `window.location` after mount, not `useSearchParams`, which would need a Suspense
 * boundary in every page that renders the pane.
 */
export function CustomerDataAccessPane({ help }: { help?: ReactNode } = {}): ReactElement {
  const [tab, setTab] = useState<CustomerDataTab>("requests");
  const [accessId, setAccessId] = useState<string | undefined>(undefined);

  useEffect(() => {
    const fromUrl = new URLSearchParams(window.location.search).get("tab");
    if (isTab(fromUrl)) setTab(fromUrl);
  }, []);

  const show = (next: CustomerDataTab) => {
    setTab(next);
    const url = new URL(window.location.href);
    url.searchParams.set("tab", next);
    window.history.replaceState(window.history.state, "", url);
  };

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
          <TabsPanel value="requests">
            <CustomerDataRequestsTab
              onViewHistory={(id) => {
                setAccessId(id);
                show("history");
              }}
            />
          </TabsPanel>
          <TabsPanel value="emergency">
            <CustomerDataEmergencyTab />
          </TabsPanel>
          <TabsPanel value="history">
            <CustomerDataHistoryTab accessId={accessId} onAccessIdChange={setAccessId} />
          </TabsPanel>
        </Tabs>
      </div>
    </div>
  );
}
