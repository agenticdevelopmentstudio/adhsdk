"use client";

import { useEffect, useSyncExternalStore, type ReactElement, type ReactNode } from "react";
import { useRouter } from "next/navigation";

import { FeatureTitle } from "@adh-sdk/resource";

import { CUSTOMER_DATA_SUBTOPICS, type CustomerDataSubtopicId } from "../adminTopics";
import { CustomerDataEmergencyTab } from "./CustomerDataEmergencyTab";
import { CustomerDataHistoryTab } from "./CustomerDataHistoryTab";
import { CustomerDataRequestsTab } from "./CustomerDataRequestsTab";

/** Where Customer Data Access lives on the admin site; each part is a page under it. */
const BASE = "/customer-data";

/** The page that shows one access's viewing history. */
export const customerDataHistoryHref = (accessId: string): string =>
  `${BASE}/history?access=${encodeURIComponent(accessId)}`;

const isPart = (v: string | null): v is CustomerDataSubtopicId =>
  CUSTOMER_DATA_SUBTOPICS.some((p) => p.id === v);

/** Fired after the history page rewrites the address, which `replaceState` does not announce. */
const URL_CHANGED = "adh:customer-data-url";

const subscribeToUrl = (onChange: () => void) => {
  window.addEventListener("popstate", onChange);
  window.addEventListener(URL_CHANGED, onChange);
  return () => {
    window.removeEventListener("popstate", onChange);
    window.removeEventListener(URL_CHANGED, onChange);
  };
};

/** The address's query, or null on the server and while hydrating, before the address is known.
 *  Read with `useSyncExternalStore`, not `useSearchParams`, which would need a Suspense boundary
 *  in every page that renders these panes. */
const useSearch = (): string | null =>
  useSyncExternalStore(
    subscribeToUrl,
    () => window.location.search,
    () => null,
  );

/**
 * Customer Data Access itself, the page at /customer-data. Its three parts are the admin rail's
 * topic list under it, so with none chosen the rail's own nudge fills the detail and this renders
 * nothing. It only forwards a link from when the parts were tabs on this one page
 * (`?tab=requests|emergency|history`, with `&access=` for a history) to the part's own page.
 */
export function CustomerDataAccessPane(_props: { help?: ReactNode } = {}): null {
  const router = useRouter();
  const search = useSearch();
  useEffect(() => {
    if (search === null) return;
    const query = new URLSearchParams(search);
    const tab = query.get("tab");
    if (!isPart(tab)) return;
    const access = query.get("access");
    router.replace(tab === "history" && access ? customerDataHistoryHref(access) : `${BASE}/${tab}`);
  }, [search, router]);
  return null;
}

/** The frame every part shares: the part's title, then its body scrolling under it. */
function PartFrame({
  part,
  help,
  children,
}: {
  part: CustomerDataSubtopicId;
  help?: ReactNode;
  children: ReactNode;
}): ReactElement {
  const title = CUSTOMER_DATA_SUBTOPICS.find((p) => p.id === part)!.label;
  return (
    <div className="flex min-h-0 min-w-0 flex-1 flex-col">
      <FeatureTitle title={title} help={help} />
      <div className="flex min-h-0 min-w-0 flex-1 flex-col gap-4 overflow-y-auto px-6 pb-8 pt-2">{children}</div>
    </div>
  );
}

/** Permission requests: ask a person to let support see their data, and every request so far.
 *  View history on a request opens the Viewing history page for that access. */
export function CustomerDataRequestsPane({ help }: { help?: ReactNode } = {}): ReactElement {
  const router = useRouter();
  return (
    <PartFrame part="requests" help={help}>
      <CustomerDataRequestsTab onViewHistory={(id) => router.push(customerDataHistoryHref(id))} />
    </PartFrame>
  );
}

/** Emergency access: open access at once, without asking. The person is told and can end it. */
export function CustomerDataEmergencyPane({ help }: { help?: ReactNode } = {}): ReactElement {
  return (
    <PartFrame part="emergency" help={help}>
      <CustomerDataEmergencyTab />
    </PartFrame>
  );
}

/**
 * Viewing history: every page viewed under one access. The access is in the address,
 * `?access=`, so a reload or a shared link shows the same history. Nothing renders until the
 * address is known, so the page never fetches without the access it names.
 */
export function CustomerDataHistoryPane({ help }: { help?: ReactNode } = {}): ReactElement {
  const search = useSearch();
  const accessId = new URLSearchParams(search ?? "").get("access") ?? undefined;
  const show = (id: string) => {
    const url = new URL(window.location.href);
    url.searchParams.set("access", id);
    window.history.replaceState(window.history.state, "", url);
    window.dispatchEvent(new Event(URL_CHANGED));
  };
  return (
    <PartFrame part="history" help={help}>
      {search !== null && (
        // Keyed by the access, so another access starts the page afresh.
        <CustomerDataHistoryTab key={accessId ?? ""} accessId={accessId} onAccessIdChange={show} />
      )}
    </PartFrame>
  );
}
