// @vitest-environment jsdom
// Customer Data Access: its three parts are each a page (the admin rail lists them), each says
// what the section is for, a form with something typed in asks before it is left, View history on
// a request opens the Viewing history page for that access, and that page keeps the access in
// `?access=`. (A `?tab=` link from when the parts were tabs is the site's redirect, pinned in
// adh-registry's build-fields test.) Mocks only the data boundary (the hooks) and the router,
// whose address is `search` below: `replace` and `push` move it, as Next's router does.
import { act, cleanup, fireEvent, render, screen } from "@testing-library/react";
import { afterEach, beforeEach, describe, expect, it, vi } from "vitest";

const nav = vi.hoisted(() => ({ search: "" }));
const router = vi.hoisted(() => ({ push: vi.fn(), replace: vi.fn() }));
vi.mock("next/navigation", () => ({
  useRouter: () => router,
  useSearchParams: () => new URLSearchParams(nav.search),
}));

const hooks = vi.hoisted(() => ({
  useOperatorSupportGrants: vi.fn(),
  useOperatorSupportAccess: vi.fn(),
}));

vi.mock("@adh-sdk/adh-admin-api/support", async (importOriginal) => ({
  ...(await importOriginal<typeof import("@adh-sdk/adh-admin-api/support")>()),
  useOperatorSupportGrants: hooks.useOperatorSupportGrants,
  useOperatorSupportAccess: hooks.useOperatorSupportAccess,
  useOperatorRequestGrant: () => ({ mutateAsync: vi.fn(), isPending: false }),
  useOperatorRevokeGrant: () => ({ mutateAsync: vi.fn(), isPending: false }),
  useBreakGlass: () => ({ mutateAsync: vi.fn(), isPending: false }),
}));

import type { SupportAdminGrant } from "@adh-sdk/data/support";
import { confirmNavigation } from "@adh-sdk/ui/lib/navigation-guard";
import { CUSTOMER_DATA_OVERVIEW } from "../adminTopics";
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

/** Where the router is: only the query matters to these pages. */
const setUrl = (path: string) => {
  nav.search = path.includes("?") ? path.slice(path.indexOf("?")) : "";
};

beforeEach(() => {
  setUrl("/hub/customer-data");
  router.push.mockReset();
  router.replace.mockReset();
  router.replace.mockImplementation((href: string) => setUrl(href));
  hooks.useOperatorSupportGrants.mockReturnValue({ data: { items: [ENDED], nextCursor: null }, error: null, isLoading: false });
  hooks.useOperatorSupportAccess.mockReturnValue({ data: undefined, error: null, isLoading: false });
});
afterEach(cleanup);

const title = () => screen.getAllByRole("heading", { level: 2 })[0]?.textContent;

describe("CustomerDataAccessPane (the bare /hub/customer-data page)", () => {
  it("renders nothing of its own: the rail's overview fills the detail", () => {
    const { container } = render(<CustomerDataAccessPane />);
    expect(container.textContent).toBe("");
  });
});

describe("the three parts", () => {
  it("Permission requests: its title, the ask form, and no other part's fetch", () => {
    render(<CustomerDataRequestsPane />);
    expect(title()).toBe("Permission requests");
    expect(screen.getByRole("form", { name: "Ask for permission" })).toBeTruthy();
    expect(hooks.useOperatorSupportAccess).not.toHaveBeenCalled();
  });

  it.each([
    ["Permission requests", CustomerDataRequestsPane],
    ["Emergency access", CustomerDataEmergencyPane],
    ["Viewing history", CustomerDataHistoryPane],
  ])("%s says what the section is for, since a link can land straight on it", (_name, Pane) => {
    render(<Pane />);
    expect(screen.getByText(CUSTOMER_DATA_OVERVIEW)).toBeTruthy();
  });

  it.each([
    ["Permission requests", CustomerDataRequestsPane, "Reason"],
    ["Emergency access", CustomerDataEmergencyPane, "Reason"],
  ])("%s asks before throwing away what was typed", async (_name, Pane, field) => {
    render(<Pane />);
    // Nothing typed: leaving is not questioned.
    await expect(confirmNavigation()).resolves.toBe(true);
    fireEvent.change(screen.getByLabelText(field), { target: { value: "Their sync stalled" } });
    let answer: Promise<boolean> | undefined;
    act(() => {
      answer = confirmNavigation();
    });
    fireEvent.click(await screen.findByRole("button", { name: /stay/i }));
    await expect(answer).resolves.toBe(false);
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
    expect(router.push).toHaveBeenCalledWith(`/hub/customer-data/history?access=${GRANT_ID}`);
  });

  it("Viewing history shows the access the address names, so a reload or a shared link keeps it", () => {
    setUrl(`/hub/customer-data/history?access=${GRANT_ID}`);
    render(<CustomerDataHistoryPane />);
    expect(title()).toBe("Viewing history");
    expect(hooks.useOperatorSupportAccess).toHaveBeenLastCalledWith({ grantId: GRANT_ID, cursor: undefined });
    expect((screen.getByLabelText("Access id") as HTMLInputElement).value).toBe(GRANT_ID);
  });

  it("Viewing history writes a pasted access to ?access= and shows it", () => {
    setUrl("/hub/customer-data/history");
    const { rerender } = render(<CustomerDataHistoryPane />);
    fireEvent.change(screen.getByLabelText("Access id"), { target: { value: GRANT_ID } });
    fireEvent.click(screen.getByRole("button", { name: "Show history" }));
    expect(router.replace).toHaveBeenCalledWith(`/hub/customer-data/history?access=${GRANT_ID}`);
    rerender(<CustomerDataHistoryPane />);
    expect(hooks.useOperatorSupportAccess).toHaveBeenLastCalledWith({ grantId: GRANT_ID, cursor: undefined });
  });

  it("Viewing history follows the router to another access", () => {
    setUrl("/hub/customer-data/history");
    const { rerender } = render(<CustomerDataHistoryPane />);
    setUrl(`/hub/customer-data/history?access=${GRANT_ID}`);
    rerender(<CustomerDataHistoryPane />);
    expect((screen.getByLabelText("Access id") as HTMLInputElement).value).toBe(GRANT_ID);
  });
});
