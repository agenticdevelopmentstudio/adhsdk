"use client";

import { useState, type FormEvent, type ReactElement } from "react";

import {
  SUPPORT_ATTESTATION_MIN,
  SUPPORT_BREAK_GLASS_HOURS_MAX,
  type SupportAdminGrant,
} from "@adh-sdk/data/support";
import {
  useBreakGlass,
} from "@adh-sdk/adh-admin-api/support";
import { Button } from "@adh-sdk/ui/components/button";
import { ErrorText } from "@adh-sdk/ui/components/error-text";
import { Input } from "@adh-sdk/ui/components/input";
import { Label } from "@adh-sdk/ui/components/label";
import { Textarea } from "@adh-sdk/ui/components/textarea";
import { UnsavedChangesGuard } from "@adh-sdk/ui/components/unsaved-changes-guard";
import { useRouter } from "next/navigation";

import { formatDateTime } from "../lib/timestamps";
import {
  emptySupportTarget,
  supportTargetTyped,
  supportRefusalText,
  supportTargetProblem,
  SupportTargetFields,
  toOperatorGrantRequest,
  type SupportTargetDraft,
} from "./supportTarget";

/** The longest reference 0309's route takes. */
const REFERENCE_MAX = 500;

/**
 * The Emergency access page of Customer Data Access (the backend's "break glass", design section 7):
 * an operator opens access to someone's data at once, without asking, when it can't wait. It needs
 * the person, the product for a customer, a reason, why it can't wait (at least 40 characters),
 * the incident or ticket, and 1 to 4 hours; and a second factor from a sign-in in the last ten
 * minutes (aal 2), which the page says up front. The person is told, and can still end it.
 */
export function CustomerDataEmergencyTab(): ReactElement {
  const breakGlass = useBreakGlass();
  const [draft, setDraft] = useState<SupportTargetDraft>(() => emptySupportTarget(1));
  const [attestation, setAttestation] = useState("");
  const [reference, setReference] = useState("");
  const [error, setError] = useState<string | null>(null);
  const [opened, setOpened] = useState<SupportAdminGrant | null>(null);
  const router = useRouter();
  const typed = supportTargetTyped(draft) || attestation.trim() !== "" || reference.trim() !== "";

  const submit = async (e: FormEvent) => {
    e.preventDefault();
    if (breakGlass.isPending) return;
    setError(null);
    setOpened(null);
    const problem =
      supportTargetProblem(draft, SUPPORT_BREAK_GLASS_HOURS_MAX) ??
      (attestation.trim().length < SUPPORT_ATTESTATION_MIN
        ? `Explain why this can't wait, in at least ${SUPPORT_ATTESTATION_MIN} characters.`
        : null) ??
      (reference.trim() ? null : "Give the incident or ticket number.");
    if (problem) {
      setError(problem);
      return;
    }
    try {
      const g = await breakGlass.mutateAsync({
        ...toOperatorGrantRequest(draft),
        attestation: attestation.trim(),
        attestationRef: reference.trim(),
      });
      setOpened(g);
      setDraft(emptySupportTarget(1));
      setAttestation("");
      setReference("");
    } catch (err) {
      setError(supportRefusalText(err));
    }
  };

  return (
    <form aria-label="Emergency access" noValidate onSubmit={submit} className="flex max-w-xl flex-col gap-3">
      {/* Each part of Customer Data Access is its own page, so moving to another part unmounts
          this form: ask before throwing away what was typed. */}
      <UnsavedChangesGuard when={typed} onNavigate={(href) => router.push(href)} />
      <p className="text-sm text-apt-text">
        Use this only when someone can&apos;t be asked and it can&apos;t wait, such as an outage that is hiding
        their data. Access opens at once, for up to {SUPPORT_BREAK_GLASS_HOURS_MAX} hours. The person is told and
        can end it, and every page you view is recorded.
      </p>
      <p className="text-sm font-medium text-apt-red" data-testid="aal-required">
        You need to have signed in with your second factor in the last ten minutes.
      </p>
      <SupportTargetFields
        idPrefix="break-glass"
        draft={draft}
        onChange={setDraft}
        maxHours={SUPPORT_BREAK_GLASS_HOURS_MAX}
      />
      <div className="flex flex-col gap-1">
        <Label htmlFor="break-glass-attestation">Why this can&apos;t wait</Label>
        <Textarea
          id="break-glass-attestation"
          value={attestation}
          placeholder="What is wrong, and why it can't wait for the person to answer."
          onChange={(e) => setAttestation(e.target.value)}
        />
        <span className="text-xs text-apt-text-muted">
          {attestation.trim().length} of at least {SUPPORT_ATTESTATION_MIN} characters.
        </span>
      </div>
      <div className="flex flex-col gap-1">
        <Label htmlFor="break-glass-reference">Incident or ticket</Label>
        <Input
          id="break-glass-reference"
          value={reference}
          maxLength={REFERENCE_MAX}
          placeholder="The incident or support ticket this is for"
          onChange={(e) => setReference(e.target.value)}
        />
      </div>
      <ErrorText error={error} />
      {opened && (
        <p className="text-sm text-apt-green">
          {opened.expiresAt ? `Access is open until ${formatDateTime(opened.expiresAt)}.` : "Access is open."}
        </p>
      )}
      <div>
        <Button type="submit" variant="destructive" disabled={breakGlass.isPending}>
          Open emergency access
        </Button>
      </div>
    </form>
  );
}
