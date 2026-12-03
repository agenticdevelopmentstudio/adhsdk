"use client";

import type { ReactNode, ReactElement } from "react";

import type { SupportAdminGrant, SupportGrantState } from "@adh-sdk/data/support";
import { Badge } from "@adh-sdk/ui/components/badge";

import { endedLabel, grantTime, hoursPhrase } from "./GrantCard";

/** The words a card uses for where a grant stands and what it is. A page with its own vocabulary
 *  passes its own; the defaults are the product admin's. */
export interface AdminGrantWords {
  /** The status badge. */
  status: (grant: SupportAdminGrant, state: SupportGrantState) => string;
  /** The card's accessible name, from whose content it covers. */
  name: (target: string) => string;
  /** The word before the time an access was ended early. */
  revoked: string;
}

export const ADMIN_GRANT_WORDS: AdminGrantWords = {
  status: (grant, state) =>
    state === "pending" ? "Waiting for consent" : state === "live" ? "Live" : endedLabel(grant),
  name: (target) => `Support grant for ${target}`,
  revoked: "Revoked",
};

/**
 * One grant as the side that asked for it sees it: a product admin, or an operator. Whose content
 * it covers, who asked, why, for how long and where it stands; the caller's actions go in
 * `children`. An ended grant is greyed, except a revoked break-glass grant, which is drawn in red:
 * an emergency opening that someone had to shut is the one ended grant an operator must not miss.
 * GrantCard is the person's own view of the same grant.
 */
export function AdminGrantCard({
  grant,
  state,
  words = ADMIN_GRANT_WORDS,
  children,
}: {
  grant: SupportAdminGrant;
  state: SupportGrantState;
  words?: AdminGrantWords;
  /** The actions: open and revoke on a live grant. */
  children?: ReactNode;
}): ReactElement {
  const breakGlass = grant.consent === "break_glass";
  const revokedBreakGlass = breakGlass && grant.revokedAt !== null;
  const target = grant.targetName ?? grant.targetId;
  const border = revokedBreakGlass ? "border-apt-red" : "border-apt-border";
  const faded = state === "ended" && !revokedBreakGlass ? "opacity-60" : "";
  return (
    <article
      aria-label={words.name(target)}
      data-state={state}
      data-revoked-break-glass={revokedBreakGlass ? "true" : undefined}
      className={`flex flex-col gap-2 rounded-md border p-4 ${border} ${faded}`}
    >
      <header className="flex flex-wrap items-center gap-2">
        <span className="text-sm font-medium text-apt-text">{target}</span>
        <span className="text-xs text-apt-text-muted">
          asked by {grant.granteeName}, {grant.granteeRole}
        </span>
        <Badge variant={state === "pending" ? "accent" : state === "live" ? "success" : revokedBreakGlass ? "error" : "neutral"}>
          {words.status(grant, state)}
        </Badge>
        {breakGlass && <Badge variant="error">Emergency access</Badge>}
      </header>

      <p className="text-sm text-apt-text">{grant.reason}</p>

      <p className={`text-xs ${revokedBreakGlass ? "text-apt-red" : "text-apt-text-muted"}`}>
        {`Asked ${grantTime(grant.requestedAt)} for ${hoursPhrase(grant.requestedFor)}.`}
        {state === "live" && grant.expiresAt ? ` Ends ${grantTime(grant.expiresAt)}.` : ""}
        {grant.revokedAt ? ` ${words.revoked} ${grantTime(grant.revokedAt)}.` : ""}
      </p>

      {children}
    </article>
  );
}
