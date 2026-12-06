// @vitest-environment jsdom
// Customer Data Access's Permission requests tab: every request, filtered by status and kind,
// emergency access listed apart and an emergency ended early drawn in red, End access on an open
// one, View history on any that opened access, and the request on someone's behalf with its checks
// and the step-up refusal. Mocks only the data boundary (the
// hooks); the rules (grantState, supportRequestProblem, isStepUpRequired) are the real ones.
import { cleanup, fireEvent, render, screen, waitFor, within } from "@testing-library/react";
import { afterEach, beforeEach, describe, expect, it, vi } from "vitest";

const hooks = vi.hoisted(() => ({
  useOperatorSupportGrants: vi.fn(),
  request: vi.fn(),
  revoke: vi.fn(),
}));

// The form asks before a navigation throws away what was typed, through the router.
vi.mock("next/navigation", () => ({ useRouter: () => ({ push: vi.fn(), replace: vi.fn() }) }));

vi.mock("@adh-sdk/adh-admin-api/support", async (importOriginal) => ({
  ...(await importOriginal<typeof import("@adh-sdk/adh-admin-api/support")>()),
  useOperatorSupportGrants: hooks.useOperatorSupportGrants,
  useOperatorRequestGrant: () => ({ mutateAsync: hooks.request, isPending: false }),
  useOperatorRevokeGrant: () => ({ mutateAsync: hooks.revoke, isPending: false }),
}));

import { AuthHttpError } from "@adh-sdk/auth/client";
import type { SupportAdminGrant } from "@adh-sdk/data/support";
import { CustomerDataRequestsTab } from "../panes/CustomerDataRequestsTab";

const HOUR = 3600 * 1000;
const ago = (ms: number) => new Date(Date.now() - ms).toISOString();
const ahead = (ms: number) => new Date(Date.now() + ms).toISOString();
const TARGET = "11111111-1111-4111-8111-111111111111";
const ECO = "22222222-2222-4222-8222-222222222222";
const REASON = "The sync for this account stalled and I need to see why.";

const grant = (over: Partial<SupportAdminGrant> & { id: string }): SupportAdminGrant => ({
  ecosystemId: ECO,
  granteeKind: "operator",
  granteeName: "Ops",
  granteeRole: "Operator",
  reason: REASON,
  consent: "customer",
  requestedFor: 24,
  requestedAt: ago(HOUR),
  decision: "approved",
  decidedAt: ago(HOUR),
  expiresAt: ahead(10 * HOUR),
  revokedAt: null,
  targetId: TARGET,
  targetName: "Sam",
  ...over,
});

const LIVE = grant({ id: "g-live", targetName: "Sam" });
const BG_REVOKED = grant({
  id: "g-bg-revoked",
  targetName: "Kai",
  consent: "break_glass",
  requestedFor: 2,
  revokedAt: ago(HOUR / 2),
});
const BG_LIVE = grant({ id: "g-bg-live", targetName: "Lee", consent: "break_glass", requestedFor: 1 });
const PENDING = grant({
  id: "g-pending",
  targetName: "Pat",
  decision: null,
  decidedAt: null,
  expiresAt: null,
});
const DENIED = grant({ id: "g-denied", targetName: "Ann", decision: "denied", expiresAt: null });

const listIs = (items: SupportAdminGrant[] | undefined, nextCursor: string | null = null, error: unknown = null) =>
  hooks.useOperatorSupportGrants.mockReturnValue({
    data: items ? { items, nextCursor } : undefined,
    error,
    isLoading: !items && !error,
  });

const form = () => screen.getByRole("form", { name: "Ask for permission" });
const fill = (over: Partial<Record<"kind" | "target" | "ecosystem" | "reason" | "hours", string>> = {}) => {
  const f = form();
  if (over.kind) fireEvent.change(within(f).getByLabelText("Whose data"), { target: { value: over.kind } });
  fireEvent.change(within(f).getByLabelText("Person's id"), { target: { value: over.target ?? TARGET } });
  const eco = within(f).queryByLabelText("Product id");
  if (eco) fireEvent.change(eco, { target: { value: over.ecosystem ?? ECO } });
  fireEvent.change(within(f).getByLabelText("Reason"), { target: { value: over.reason ?? REASON } });
  fireEvent.change(within(f).getByLabelText("How long (hours)"), { target: { value: over.hours ?? "24" } });
};
const send = () => fireEvent.click(within(form()).getByRole("button", { name: "Send request" }));

beforeEach(() => {
  hooks.request.mockReset().mockResolvedValue(LIVE);
  hooks.revoke.mockReset().mockResolvedValue(undefined);
  listIs([LIVE, BG_REVOKED, BG_LIVE, DENIED]);
});
afterEach(cleanup);

describe("CustomerDataRequestsTab: the list", () => {
  it("lists emergency access apart from access with permission", () => {
    render(<CustomerDataRequestsTab onViewHistory={() => {}} />);
    const bg = screen.getByRole("region", { name: "Emergency access" });
    const consented = screen.getByRole("region", { name: "With permission" });
    expect(within(bg).getAllByRole("article").map((a) => a.getAttribute("aria-label"))).toEqual([
      "Access to Kai's data",
      "Access to Lee's data",
    ]);
    expect(within(consented).getAllByRole("article")).toHaveLength(2);
  });

  it("draws an emergency access ended early in red, and no other", () => {
    render(<CustomerDataRequestsTab onViewHistory={() => {}} />);
    const revoked = screen.getByRole("article", { name: "Access to Kai's data" });
    expect(revoked.getAttribute("data-revoked-break-glass")).toBe("true");
    expect(revoked.className).toContain("border-apt-red");
    expect(revoked.className).not.toContain("opacity-60");
    expect(within(revoked).getByText("Ended early").className).toContain("text-apt-red");
    for (const name of ["Access to Lee's data", "Access to Sam's data", "Access to Ann's data"]) {
      const card = screen.getByRole("article", { name });
      expect(card.getAttribute("data-revoked-break-glass")).toBeNull();
      expect(card.className).not.toContain("border-apt-red");
    }
    // An ordinary ended access is greyed, not red.
    expect(screen.getByRole("article", { name: "Access to Ann's data" }).className).toContain("opacity-60");
  });

  it("badges each card in the Status filter's words, never \"grant\"", () => {
    const LAPSED = grant({ id: "g-lapsed", targetName: "Lou", decision: null, decidedAt: null, expiresAt: null, status: "lapsed" });
    const EXPIRED = grant({ id: "g-expired", targetName: "Eve", expiresAt: ago(HOUR) });
    listIs([LIVE, BG_REVOKED, PENDING, DENIED, LAPSED, EXPIRED]);
    render(<CustomerDataRequestsTab onViewHistory={() => {}} />);
    const filter = screen.getByLabelText("Status") as HTMLSelectElement;
    const words = Array.from(filter.options).map((o) => o.textContent);
    for (const [who, badge] of [
      ["Sam", "Open"],
      ["Kai", "Ended early"],
      ["Pat", "Waiting for an answer"],
      ["Ann", "Declined"],
      ["Lou", "Never answered"],
      ["Eve", "Ran out"],
    ] as const) {
      const card = screen.getByRole("article", { name: `Access to ${who}'s data` });
      expect(within(card).getByText(badge)).toBeTruthy();
      expect(words).toContain(badge);
      expect(card.textContent).not.toMatch(/grant|Revoked|Lapsed|Expired|Denied/);
    }
  });

  it("shows the access id beside View history, for the Viewing history tab", () => {
    render(<CustomerDataRequestsTab onViewHistory={() => {}} />);
    const card = screen.getByRole("article", { name: "Access to Sam's data" });
    expect(within(card).getByText("Access id g-live")).toBeTruthy();
  });

  it("ends an open access, and offers End access on open ones only", async () => {
    render(<CustomerDataRequestsTab onViewHistory={() => {}} />);
    expect(screen.queryByRole("button", { name: "End access to Kai" })).toBeNull();
    expect(screen.queryByRole("button", { name: "End access to Ann" })).toBeNull();
    fireEvent.click(screen.getByRole("button", { name: "End access to Lee" }));
    await waitFor(() => expect(hooks.revoke).toHaveBeenCalledWith("g-bg-live"));
  });

  it("offers View history only where access was opened, and hands back the access id", () => {
    const LAPSED = grant({ id: "g-lapsed", targetName: "Lou", decision: null, decidedAt: null, expiresAt: null, status: "lapsed" });
    listIs([LIVE, BG_REVOKED, PENDING, DENIED, LAPSED]);
    const onViewHistory = vi.fn();
    render(<CustomerDataRequestsTab onViewHistory={onViewHistory} />);
    for (const who of ["Pat", "Ann", "Lou"]) {
      expect(screen.queryByRole("button", { name: `View history for ${who}` })).toBeNull();
    }
    expect(screen.getByRole("button", { name: "View history for Sam" })).toBeTruthy();
    fireEvent.click(screen.getByRole("button", { name: "View history for Kai" }));
    expect(onViewHistory).toHaveBeenCalledWith("g-bg-revoked");
  });

  it("labels the status filter in plain words", () => {
    render(<CustomerDataRequestsTab onViewHistory={() => {}} />);
    const labels = Array.from((screen.getByLabelText("Status") as HTMLSelectElement).options).map((o) => o.text);
    expect(labels).toEqual([
      "Any status",
      "Waiting for an answer",
      "Open",
      "Declined",
      "Never answered",
      "Ran out",
      "Ended early",
    ]);
  });

  it("filters by status and kind", () => {
    render(<CustomerDataRequestsTab onViewHistory={() => {}} />);
    fireEvent.change(screen.getByLabelText("Status"), { target: { value: "revoked" } });
    expect(hooks.useOperatorSupportGrants).toHaveBeenLastCalledWith({
      status: "revoked",
      consent: undefined,
      cursor: undefined,
    });
    fireEvent.change(screen.getByLabelText("Kind"), { target: { value: "break_glass" } });
    expect(hooks.useOperatorSupportGrants).toHaveBeenLastCalledWith({
      status: "revoked",
      consent: "break_glass",
      cursor: undefined,
    });
  });

  it("pages by the next cursor", () => {
    listIs([LIVE], "g-live");
    render(<CustomerDataRequestsTab onViewHistory={() => {}} />);
    fireEvent.click(screen.getByRole("button", { name: "Next" }));
    expect(hooks.useOperatorSupportGrants).toHaveBeenLastCalledWith({
      status: undefined,
      consent: undefined,
      cursor: "g-live",
    });
  });

  it("says customer data access is off when the list answers 404", () => {
    listIs(undefined, null, new AuthHttpError(404, "Not found"));
    render(<CustomerDataRequestsTab onViewHistory={() => {}} />);
    expect(screen.getByText("Customer data access is turned off on this hub.")).toBeTruthy();
    expect(screen.queryByRole("form")).toBeNull();
  });
});

describe("CustomerDataRequestsTab: asking on someone's behalf", () => {
  it("sends a customer's request with the product", async () => {
    render(<CustomerDataRequestsTab onViewHistory={() => {}} />);
    fill({ hours: "48" });
    send();
    await waitFor(() =>
      expect(hooks.request).toHaveBeenCalledWith({
        targetKind: "customer",
        targetId: TARGET,
        ecosystemId: ECO,
        reason: REASON,
        hours: 48,
      }),
    );
  });

  it("sends a hub user's request with no product", async () => {
    render(<CustomerDataRequestsTab onViewHistory={() => {}} />);
    fill({ kind: "account" });
    expect(within(form()).queryByLabelText("Product id")).toBeNull();
    send();
    await waitFor(() =>
      expect(hooks.request).toHaveBeenCalledWith({
        targetKind: "account",
        targetId: TARGET,
        ecosystemId: undefined,
        reason: REASON,
        hours: 24,
      }),
    );
  });

  it.each([
    ["a target that is not a uuid", { target: "sam" }, /person's id isn't valid/],
    ["a customer with no product", { ecosystem: "" }, /full id of their product/],
    ["a short reason", { reason: "short" }, /at least 10/],
    ["more than seven days", { hours: "169" }, /1 to 168/],
  ])("refuses %s before sending", (_n, over, text) => {
    render(<CustomerDataRequestsTab onViewHistory={() => {}} />);
    fill(over);
    send();
    expect(within(form()).getByRole("alert").textContent).toMatch(text);
    expect(hooks.request).not.toHaveBeenCalled();
  });

  it("says to sign in again on step_up_required", async () => {
    hooks.request.mockRejectedValueOnce(new AuthHttpError(403, "x", "step_up_required"));
    render(<CustomerDataRequestsTab onViewHistory={() => {}} />);
    fill();
    send();
    expect((await within(form()).findByRole("alert")).textContent).toMatch(/second factor/);
  });
});
