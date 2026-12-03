// @vitest-environment jsdom
// Customer Data Access: its three parts are each a page (the admin rail lists them), the bare page
// forwards a `?tab=` link from when they were tabs, View history on a request opens the Viewing
// history page for that access, and that page keeps the access in `?access=`. Mocks only the data
// boundary (the hooks) and the router.
import { act, cleanup, fireEvent, render, screen, waitFor } from "@testing-library/react";
import { afterEach, beforeEach, describe, expect, it, vi } from "vitest";

const router = vi.hoisted(() => ({ push: vi.fn(), replace: vi.fn() }));
vi.mock("next/navigation", () => ({ useRouter: () => router }));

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
import {
  CustomerDataAccessPane,
  CustomerDataEmergencyPane,
  CustomerDataHistoryPane,
  CustomerDataRequestsPane,
} from "../panes/CustomerDataAccessPane";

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

const setUrl = (path: string) => window.history.replaceState(null, "", path);

beforeEach(() => {
  setUrl("/customer-data");
  router.push.mockClear();
  router.replace.mockClear();
  hooks.useOperatorSupportGrants.mockReturnValue({ data: { items: [ENDED], nextCursor: null }, error: null, isLoading: false });
  hooks.useOperatorSupportAccess.mockReturnValue({ data: undefined, error: null, isLoading: false });
});
afterEach(cleanup);

const title = () => screen.getAllByRole("heading", { level: 2 })[0]?.textContent;

describe("CustomerDataAccessPane (the bare /customer-data page)", () => {
  it("renders nothing of its own: the rail's nudge fills the detail", () => {
    const { container } = render(<CustomerDataAccessPane />);
    expect(container.textContent).toBe("");
    expect(router.replace).not.toHaveBeenCalled();
  });

  it.each([
    ["?tab=requests", "/customer-data/requests"],
    ["?tab=emergency", "/customer-data/emergency"],
    ["?tab=history", "/customer-data/history"],
    [`?tab=history&access=${GRANT_ID}`, `/customer-data/history?access=${GRANT_ID}`],
  ])("forwards the old tab link %s to %s", async (search, to) => {
    setUrl(`/customer-data${search}`);
    render(<CustomerDataAccessPane />);
    await waitFor(() => expect(router.replace).toHaveBeenCalledWith(to));
  });

  it("ignores a ?tab= it doesn't know", () => {
    setUrl("/customer-data?tab=nope");
    render(<CustomerDataAccessPane />);
    expect(router.replace).not.toHaveBeenCalled();
  });
});

describe("the three parts", () => {
  it("Permission requests: its title, the ask form, and no other part's fetch", () => {
    render(<CustomerDataRequestsPane />);
    expect(title()).toBe("Permission requests");
    expect(screen.getByRole("form", { name: "Ask for permission" })).toBeTruthy();
    expect(hooks.useOperatorSupportAccess).not.toHaveBeenCalled();
  });

  it("Emergency access: its title and form, without fetching the requests", () => {
    hooks.useOperatorSupportGrants.mockClear();
    render(<CustomerDataEmergencyPane />);
    expect(title()).toBe("Emergency access");
    expect(screen.getByRole("form", { name: "Emergency access" })).toBeTruthy();
    expect(hooks.useOperatorSupportGrants).not.toHaveBeenCalled();
  });

  it("View history on a request opens the Viewing history page for that access", () => {
    render(<CustomerDataRequestsPane />);
    fireEvent.click(screen.getByRole("button", { name: "View history for Sam" }));
    expect(router.push).toHaveBeenCalledWith(`/customer-data/history?access=${GRANT_ID}`);
  });

  it("Viewing history shows the access the address names, so a reload or a shared link keeps it", () => {
    setUrl(`/customer-data/history?access=${GRANT_ID}`);
    render(<CustomerDataHistoryPane />);
    expect(title()).toBe("Viewing history");
    expect(hooks.useOperatorSupportAccess).toHaveBeenLastCalledWith({ grantId: GRANT_ID, cursor: undefined });
    expect((screen.getByLabelText("Access id") as HTMLInputElement).value).toBe(GRANT_ID);
  });

  it("Viewing history writes a pasted access to ?access= and shows it", async () => {
    setUrl("/customer-data/history");
    render(<CustomerDataHistoryPane />);
    fireEvent.change(screen.getByLabelText("Access id"), { target: { value: GRANT_ID } });
    fireEvent.click(screen.getByRole("button", { name: "Show history" }));
    await waitFor(() => expect(window.location.search).toBe(`?access=${GRANT_ID}`));
    expect(hooks.useOperatorSupportAccess).toHaveBeenLastCalledWith({ grantId: GRANT_ID, cursor: undefined });
  });

  it("Viewing history follows the address back and forward", async () => {
    setUrl("/customer-data/history");
    render(<CustomerDataHistoryPane />);
    setUrl(`/customer-data/history?access=${GRANT_ID}`);
    act(() => {
      window.dispatchEvent(new PopStateEvent("popstate"));
    });
    await waitFor(() =>
      expect((screen.getByLabelText("Access id") as HTMLInputElement).value).toBe(GRANT_ID),
    );
  });
});
