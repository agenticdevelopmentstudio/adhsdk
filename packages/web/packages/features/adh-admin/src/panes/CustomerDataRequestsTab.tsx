"use client";

import { useState, type FormEvent, type ReactElement } from "react";

import {
  grantState,
  grantStatus,
  isSupportOff,
  SUPPORT_HOURS_DEFAULT,
  SUPPORT_HOURS_MAX,
  type SupportAdminGrant,
  type SupportGrantStatus,
} from "@adh-sdk/data/support";
import {
  useOperatorRequestGrant,
  useOperatorRevokeGrant,
  useOperatorSupportGrants,
  type OperatorGrantFilters,
} from "@adh-sdk/adh-admin-api/support";
import { AdminGrantCard, type AdminGrantWords } from "@adh-sdk/support-access";
import { Button } from "@adh-sdk/ui/components/button";
import { ErrorText } from "@adh-sdk/ui/components/error-text";
import { Label } from "@adh-sdk/ui/components/label";
import { Select } from "@adh-sdk/ui/components/select";
import { UnsavedChangesGuard } from "@adh-sdk/ui/components/unsaved-changes-guard";
import { useRouter } from "next/navigation";

import {
  emptySupportTarget,
  supportRefusalText,
  supportTargetProblem,
  supportTargetTyped,
  SupportTargetFields,
  toOperatorGrantRequest,
  type SupportTargetDraft,
} from "./supportTarget";

/** Where a request stands, in the page's words. The keys are the backend's statuses; the Status
 *  filter and every card use these, so the filter and what it finds always say the same thing. */
const STATUS_LABEL: Record<SupportGrantStatus, string> = {
  pending: "Waiting for an answer",
  live: "Open",
  denied: "Declined",
  lapsed: "Never answered",
  expired: "Ran out",
  revoked: "Ended early",
};

const STATUSES = (Object.keys(STATUS_LABEL) as SupportGrantStatus[]).map((value) => ({
  value,
  label: STATUS_LABEL[value],
}));

/** The cards' words: the same as the filter's, and never "grant". */
const WORDS: AdminGrantWords = {
  status: (grant) => STATUS_LABEL[grantStatus(grant)],
  name: (target) => `Access to ${target}'s data`,
  revoked: "Ended early",
};

/** What the page says while the backend's `support-consented-access` switch is off. */
export const CUSTOMER_DATA_OFF = "Customer data access is turned off on this hub.";

/** Whether support could ever have viewed anything under this: it was approved, or opened in an
 *  emergency. A declined or never-answered request opened nothing, so it has no history to show. */
const openedAccess = (g: SupportAdminGrant): boolean => g.decision === "approved" || g.consent === "break_glass";

/** One list of access cards: End access on an open one, View history on any that opened access. */
function AccessList({
  grants,
  busyId,
  onEnd,
  onViewHistory,
}: {
  grants: readonly SupportAdminGrant[];
  busyId: string | null;
  onEnd: (g: SupportAdminGrant) => void;
  onViewHistory: (g: SupportAdminGrant) => void;
}) {
  const now = new Date();
  return (
    <div className="flex flex-col gap-3">
      {grants.map((g) => {
        const state = grantState(g, now);
        const who = g.targetName ?? g.targetId;
        const history = openedAccess(g);
        return (
          <AdminGrantCard key={g.id} grant={g} state={state} words={WORDS}>
            {(state === "live" || history) && (
              <div className="flex flex-wrap items-center gap-2">
                {state === "live" && (
                  <Button
                    size="sm"
                    variant="destructive-ghost"
                    disabled={busyId === g.id}
                    aria-label={`End access to ${who}`}
                    onClick={() => onEnd(g)}
                  >
                    End access
                  </Button>
                )}
                {history && (
                  <Button
                    size="sm"
                    variant="ghost"
                    aria-label={`View history for ${who}`}
                    onClick={() => onViewHistory(g)}
                  >
                    View history
                  </Button>
                )}
                {history && <span className="font-mono text-xs text-apt-text-muted">Access id {g.id}</span>}
              </div>
            )}
          </AdminGrantCard>
        );
      })}
    </div>
  );
}

/**
 * The Permission requests page of Customer Data Access (the backend's support grants): ask a person
 * for permission to see their data, and list every request and emergency opening, filtered by
 * status and kind. An open one can be ended early, and any that opened access links to its viewing
 * history. Emergency openings are listed apart. Asking needs a second factor from a sign-in in the
 * last ten minutes. While the backend's `support-consented-access` switch is off the list answers 404 and
 * the page says so.
 */
export function CustomerDataRequestsTab({
  onViewHistory,
}: {
  /** Show what was viewed under this access, on the Viewing history page. */
  onViewHistory: (accessId: string) => void;
}): ReactElement {
  const [status, setStatus] = useState<OperatorGrantFilters["status"]>(undefined);
  const [consent, setConsent] = useState<OperatorGrantFilters["consent"]>(undefined);
  const [cursors, setCursors] = useState<string[]>([]);
  const cursor = cursors.length > 0 ? cursors[cursors.length - 1] : undefined;
  const list = useOperatorSupportGrants({ status, consent, cursor });
  const request = useOperatorRequestGrant();
  const revoke = useOperatorRevokeGrant();

  const [draft, setDraft] = useState<SupportTargetDraft>(() => emptySupportTarget(SUPPORT_HOURS_DEFAULT));
  const [formError, setFormError] = useState<string | null>(null);
  const [sent, setSent] = useState(false);
  const [busyId, setBusyId] = useState<string | null>(null);
  const [listError, setListError] = useState<string | null>(null);
  const router = useRouter();

  const off = list.error && isSupportOff(list.error);
  const items = list.data?.items ?? [];
  const emergency = items.filter((g) => g.consent === "break_glass");
  const withPermission = items.filter((g) => g.consent !== "break_glass");

  const submit = async (e: FormEvent) => {
    e.preventDefault();
    if (request.isPending) return;
    setFormError(null);
    setSent(false);
    const problem = supportTargetProblem(draft, SUPPORT_HOURS_MAX);
    if (problem) {
      setFormError(problem);
      return;
    }
    try {
      await request.mutateAsync(toOperatorGrantRequest(draft));
      setDraft(emptySupportTarget(SUPPORT_HOURS_DEFAULT));
      setSent(true);
    } catch (err) {
      setFormError(supportRefusalText(err));
    }
  };

  const onEnd = async (g: SupportAdminGrant) => {
    if (busyId) return;
    setBusyId(g.id);
    setListError(null);
    try {
      await revoke.mutateAsync(g.id);
    } catch (err) {
      setListError(supportRefusalText(err));
    } finally {
      setBusyId(null);
    }
  };

  const refilter = (fn: () => void) => {
    fn();
    setCursors([]);
  };

  if (off) return <p className="text-sm text-apt-text-muted">{CUSTOMER_DATA_OFF}</p>;

  const cards = (grants: readonly SupportAdminGrant[]) => (
    <AccessList
      grants={grants}
      busyId={busyId}
      onEnd={(g) => void onEnd(g)}
      onViewHistory={(g) => onViewHistory(g.id)}
    />
  );

  return (
    <div className="flex flex-col gap-8">
      <form aria-label="Ask for permission" noValidate onSubmit={submit} className="flex max-w-xl flex-col gap-3">
        {/* Each part of Customer Data Access is its own page, so moving to another part unmounts
            this form: ask before throwing away what was typed. */}
        <UnsavedChangesGuard when={supportTargetTyped(draft)} onNavigate={(href) => router.push(href)} />
        <h2 className="text-base font-medium text-apt-text">Ask for permission</h2>
        <p className="text-sm text-apt-text-muted">
          The person gets your request and decides. You need to have signed in with your second factor in the
          last ten minutes.
        </p>
        <SupportTargetFields idPrefix="support-request" draft={draft} onChange={setDraft} maxHours={SUPPORT_HOURS_MAX} />
        <ErrorText error={formError} />
        {sent && <p className="text-sm text-apt-green">Sent. The person has been asked.</p>}
        <div>
          <Button type="submit" disabled={request.isPending}>
            Send request
          </Button>
        </div>
      </form>

      <section aria-label="Requests" className="flex flex-col gap-4">
        <div className="flex flex-wrap items-end gap-3">
          <div className="flex flex-col gap-1">
            <Label htmlFor="support-filter-status">Status</Label>
            <Select
              id="support-filter-status"
              value={status ?? ""}
              onChange={(e) =>
                refilter(() => setStatus((e.target.value || undefined) as OperatorGrantFilters["status"]))
              }
            >
              <option value="">Any status</option>
              {STATUSES.map((s) => (
                <option key={s.value} value={s.value}>
                  {s.label}
                </option>
              ))}
            </Select>
          </div>
          <div className="flex flex-col gap-1">
            <Label htmlFor="support-filter-consent">Kind</Label>
            <Select
              id="support-filter-consent"
              value={consent ?? ""}
              onChange={(e) =>
                refilter(() => setConsent((e.target.value || undefined) as OperatorGrantFilters["consent"]))
              }
            >
              <option value="">Any kind</option>
              <option value="customer">With permission</option>
              <option value="break_glass">Emergency</option>
            </Select>
          </div>
        </div>

        <ErrorText error={listError} />
        {list.error && !off && <ErrorText error={supportRefusalText(list.error)} />}
        {list.isLoading && <p className="text-sm text-apt-text-muted">Loading…</p>}
        {list.data && items.length === 0 && <p className="text-sm text-apt-text-muted">Nothing here yet.</p>}

        {emergency.length > 0 && (
          <section aria-label="Emergency access" className="flex flex-col gap-2">
            <h2 className="text-base font-medium text-apt-red">Emergency access</h2>
            {cards(emergency)}
          </section>
        )}
        {withPermission.length > 0 && (
          <section aria-label="With permission" className="flex flex-col gap-2">
            <h2 className="text-base font-medium text-apt-text">With permission</h2>
            {cards(withPermission)}
          </section>
        )}

        {(cursors.length > 0 || list.data?.nextCursor) && (
          <div className="flex items-center gap-2">
            <Button
              size="sm"
              variant="ghost"
              disabled={cursors.length === 0}
              onClick={() => setCursors((c) => c.slice(0, -1))}
            >
              Previous
            </Button>
            <Button
              size="sm"
              variant="ghost"
              disabled={!list.data?.nextCursor}
              onClick={() => {
                const next = list.data?.nextCursor;
                if (next) setCursors((c) => [...c, next]);
              }}
            >
              Next
            </Button>
          </div>
        )}
      </section>
    </div>
  );
}
