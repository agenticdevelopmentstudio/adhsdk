"use client";

import { Suspense, type ReactElement, type ReactNode } from "react";
import { useRouter, useSearchParams } from "next/navigation";

import { FeatureTitle } from "@adh-sdk/resource";

import {
  CUSTOMER_DATA_OVERVIEW,
  CUSTOMER_DATA_SUBTOPICS,
  type CustomerDataSubtopicId,
} from "../adminTopics";
import { CustomerDataEmergencyTab } from "./CustomerDataEmergencyTab";
import { CustomerDataHistoryTab } from "./CustomerDataHistoryTab";
import { CustomerDataRequestsTab } from "./CustomerDataRequestsTab";

/** Where Customer Data Access lives on the admin site; each part is a page under it. */
const BASE = "/hub/customer-data";

/** The page that shows one access's viewing history. */
export const customerDataHistoryHref = (accessId: string): string =>
  `${BASE}/history?access=${encodeURIComponent(accessId)}`;

/**
 * Customer Data Access itself, the page at /hub/customer-data. Its three parts are the admin rail's
 * topic list under it, so with none chosen the rail shows the section's overview in the detail
 * and this renders nothing. A link from when the parts were tabs on this one page
 * (`?tab=requests|emergency|history`) never reaches it: the site's redirects send it to the part
 * before anything renders (the `admin` entry's `extraRedirects` in the site registry).
 */
export function CustomerDataAccessPane(): null {
  return null;
}

/** The frame every part shares: the part's title, what the section is for, then the part's body
 *  scrolling under it. The notice is here, not only in the rail's overview, because a link or an
 *  old address lands straight on a part. */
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
      <div className="flex min-h-0 min-w-0 flex-1 flex-col gap-4 overflow-y-auto px-6 pb-8 pt-2">
        <p className="max-w-2xl text-sm text-apt-text">{CUSTOMER_DATA_OVERVIEW}</p>
        {children}
      </div>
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

/** The history for the access the address names. `useSearchParams` follows the router, so the
 *  access View history pushed is the one shown on the first render after it, and a pasted access
 *  written back with `router.replace` re-renders here like any other navigation. */
function HistoryForAddress(): ReactElement {
  const router = useRouter();
  const accessId = useSearchParams().get("access") ?? undefined;
  return (
    // Keyed by the access, so another access starts the page afresh.
    <CustomerDataHistoryTab
      key={accessId ?? ""}
      accessId={accessId}
      onAccessIdChange={(id) => router.replace(customerDataHistoryHref(id))}
    />
  );
}

/**
 * Viewing history: every page viewed under one access. The access is in the address,
 * `?access=`, so a reload or a shared link shows the same history. The Suspense boundary is what
 * `useSearchParams` needs on a prerendered page; nothing renders until the address is known, so
 * the page never fetches without the access it names.
 */
export function CustomerDataHistoryPane({ help }: { help?: ReactNode } = {}): ReactElement {
  return (
    <PartFrame part="history" help={help}>
      <Suspense fallback={null}>
        <HistoryForAddress />
      </Suspense>
    </PartFrame>
  );
}
