// @vitest-environment jsdom
// Customer Data Access: one page with three tabs in plain words, the tab kept in `?tab=` (so the
// old routes' redirects land on the right one), and View history on a request opening its history.
// Mocks only the data boundary (the hooks).
import { act, cleanup, fireEvent, render, screen, waitFor, within } from "@testing-library/react";
import { afterEach, beforeEach, describe, expect, it, vi } from "vitest";

const hooks = vi.hoisted(() => ({
  useOperatorSupportGrants: vi.fn(),
  useOperatorSupportAccess: vi.fn(),
}));

vi.mock("@adh-sdk/data/support", async (importOriginal) => ({
  ...(await importOriginal<typeof import("@adh-sdk/data/support")>()),
  useOperatorSupportGrants: hooks.useOperatorSupportGrants,
  useOperatorSupportAccess: hooks.useOperatorSupportAccess,
  useOperatorRequestGrant: () => ({ mutateAsync: vi.fn(), isPending: false }),
  useOperatorRevokeGrant: () => ({ mutateAsync: vi.fn(), isPending: false }),
  useBreakGlass: () => ({ mutateAsync: vi.fn(), isPending: false }),
}));

import type { SupportAdminGrant } from "@adh-sdk/data/support";
import { CustomerDataAccessPane } from "../panes/CustomerDataAccessPane";

const HOUR = 3600 * 1000;
const GRANT_ID = "5f0e1d2c-3b4a-4958-8776-655443322110";

const ENDED: SupportAdminGrant = {
  id: GRANT_ID,
  ecosystemId: "22222222-2222-4222-8222-222222222222",
  granteeKind: "operator",
  granteeName: "Ops",
  granteeRole: "Operator",
  reason: "The sync for this account stalled and I need to see why.",
  consent: "customer",
  requestedFor: 24,
  requestedAt: new Date(Date.now() - 48 * HOUR).toISOString(),
  decision: "approved",
  decidedAt: new Date(Date.now() - 47 * HOUR).toISOString(),
  expiresAt: new Date(Date.now() - HOUR).toISOString(),
  revokedAt: null,
  targetId: "11111111-1111-4111-8111-111111111111",
  targetName: "Sam",
};

const setUrl = (search: string) => window.history.replaceState(null, "", `/customer-data${search}`);

beforeEach(() => {
  setUrl("");
  hooks.useOperatorSupportGrants.mockReturnValue({ data: { items: [ENDED], nextCursor: null }, error: null, isLoading: false });
  hooks.useOperatorSupportAccess.mockReturnValue({ data: undefined, error: null, isLoading: false });
});
afterEach(cleanup);

const selected = () => screen.getAllByRole("tab").find((t) => t.getAttribute("aria-selected") === "true")?.textContent;

describe("CustomerDataAccessPane", () => {
  it("has one title and three tabs in plain words, starting on Permission requests", () => {
    render(<CustomerDataAccessPane />);
    expect(screen.getByText("Customer Data Access")).toBeTruthy();
    expect(screen.getAllByRole("tab").map((t) => t.textContent)).toEqual([
      "Permission requests",
      "Emergency access",
      "Viewing history",
    ]);
    expect(selected()).toBe("Permission requests");
    expect(screen.getByRole("form", { name: "Ask for permission" })).toBeTruthy();
  });

  it.each([
    ["emergency", "Emergency access"],
    ["history", "Viewing history"],
  ])("opens on the tab ?tab=%s names, without drawing Permission requests first", (tab, label) => {
    setUrl(`?tab=${tab}`);
    hooks.useOperatorSupportGrants.mockClear();
    render(<CustomerDataAccessPane />);
    expect(selected()).toBe(label);
    expect(hooks.useOperatorSupportGrants).not.toHaveBeenCalled();
  });

  it("shows the access the address names, so a reload or a shared link keeps it", () => {
    setUrl(`?tab=history&access=${GRANT_ID}`);
    render(<CustomerDataAccessPane />);
    expect(selected()).toBe("Viewing history");
    expect(hooks.useOperatorSupportAccess).toHaveBeenLastCalledWith({ grantId: GRANT_ID, cursor: undefined });
    expect((screen.getByLabelText("Access id") as HTMLInputElement).value).toBe(GRANT_ID);
  });

  it("keeps what was typed in a tab when the operator leaves it and comes back", async () => {
    render(<CustomerDataAccessPane />);
    const reason = () => within(screen.getByRole("form", { name: "Ask for permission" })).getByLabelText("Reason") as HTMLTextAreaElement;
    fireEvent.change(reason(), { target: { value: "Half-written reason" } });
    fireEvent.click(screen.getByRole("tab", { name: "Emergency access" }));
    await waitFor(() => expect(selected()).toBe("Emergency access"));
    fireEvent.click(screen.getByRole("tab", { name: "Permission requests" }));
    await waitFor(() => expect(selected()).toBe("Permission requests"));
    expect(reason().value).toBe("Half-written reason");
  });

  it("follows the address back and forward", async () => {
    render(<CustomerDataAccessPane />);
    setUrl("?tab=emergency");
    act(() => {
      window.dispatchEvent(new PopStateEvent("popstate"));
    });
    await waitFor(() => expect(selected()).toBe("Emergency access"));
  });

  it("ignores a ?tab= it doesn't know", () => {
    setUrl("?tab=nope");
    render(<CustomerDataAccessPane />);
    expect(selected()).toBe("Permission requests");
  });

  it("writes the tab chosen to ?tab=", async () => {
    render(<CustomerDataAccessPane />);
    fireEvent.click(screen.getByRole("tab", { name: "Emergency access" }));
    await waitFor(() => expect(window.location.search).toBe("?tab=emergency"));
    expect(screen.getByRole("form", { name: "Emergency access" })).toBeTruthy();
  });

  it("opens a request's viewing history from View history", async () => {
    render(<CustomerDataAccessPane />);
    fireEvent.click(screen.getByRole("button", { name: "View history for Sam" }));
    await waitFor(() => expect(selected()).toBe("Viewing history"));
    expect(window.location.search).toBe(`?tab=history&access=${GRANT_ID}`);
    expect(hooks.useOperatorSupportAccess).toHaveBeenLastCalledWith({ grantId: GRANT_ID, cursor: undefined });
    expect((screen.getByLabelText("Access id") as HTMLInputElement).value).toBe(GRANT_ID);
  });
});
