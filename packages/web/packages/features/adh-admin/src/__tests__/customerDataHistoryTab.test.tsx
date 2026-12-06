// @vitest-environment jsdom
// Customer Data Access's Viewing history tab: nothing is read until an access id is given, a bad
// id is refused beside the field, the pages viewed list with method and path, paging, an id handed
// in from outside, and the switch off. Mocks only the hook.
import { useState } from "react";
import { cleanup, fireEvent, render, screen, within } from "@testing-library/react";
import { afterEach, beforeEach, describe, expect, it, vi } from "vitest";

const hooks = vi.hoisted(() => ({ useOperatorSupportAccess: vi.fn() }));

vi.mock("@adh-sdk/adh-admin-api/support", async (importOriginal) => ({
  ...(await importOriginal<typeof import("@adh-sdk/adh-admin-api/support")>()),
  useOperatorSupportAccess: hooks.useOperatorSupportAccess,
}));

import { AuthHttpError } from "@adh-sdk/auth/client";
import type { SupportAccess } from "@adh-sdk/data/support";
import { CustomerDataHistoryTab } from "../panes/CustomerDataHistoryTab";

/** The tab is controlled by its page; this holds the access id the way the page does. */
function Harness({ initial }: { initial?: string }) {
  const [accessId, setAccessId] = useState<string | undefined>(initial);
  return <CustomerDataHistoryTab accessId={accessId} onAccessIdChange={setAccessId} />;
}

const GRANT = "5f0e1d2c-3b4a-4958-8776-655443322110";

const read = (id: string, path: string): SupportAccess => ({
  id,
  grantId: GRANT,
  granteeName: null,
  route: "/support/grants/:id/data/:schema/:table",
  path,
  method: "GET",
  at: "2026-11-20T12:00:00.000Z",
});

const logIs = (items: SupportAccess[] | undefined, nextCursor: string | null = null, error: unknown = null) =>
  hooks.useOperatorSupportAccess.mockImplementation((f: { grantId?: string }) =>
    f.grantId
      ? { data: items ? { items, nextCursor } : undefined, error, isLoading: false }
      : { data: undefined, error: null, isLoading: false },
  );

const apply = (id: string) => {
  fireEvent.change(screen.getByLabelText("Access id"), { target: { value: id } });
  fireEvent.click(screen.getByRole("button", { name: "Show history" }));
};

beforeEach(() => {
  hooks.useOperatorSupportAccess.mockReset();
  logIs([read("r1", `/v1/support/grants/${GRANT}/data/content/notes`), read("r2", `/v1/support/grants/${GRANT}/data/content/tasks`)]);
});
afterEach(cleanup);

describe("CustomerDataHistoryTab", () => {
  it("asks for an access before reading", () => {
    render(<Harness />);
    expect(hooks.useOperatorSupportAccess).toHaveBeenLastCalledWith({ grantId: undefined, cursor: undefined });
    expect(screen.getByText(/Choose View history on a request/)).toBeTruthy();
  });

  it("refuses an id that isn't an access id", () => {
    render(<Harness />);
    apply("not-a-grant");
    expect(screen.getByRole("alert").textContent).toMatch(/isn't an access id/);
    expect(hooks.useOperatorSupportAccess).toHaveBeenLastCalledWith({ grantId: undefined, cursor: undefined });
  });

  it("lists the pages viewed under the access given", () => {
    render(<Harness />);
    apply(` ${GRANT.toUpperCase()} `);
    expect(hooks.useOperatorSupportAccess).toHaveBeenLastCalledWith({ grantId: GRANT, cursor: undefined });
    const rows = within(screen.getByRole("table", { name: "Pages viewed" })).getAllByRole("row");
    expect(rows).toHaveLength(3);
    expect(rows[1]!.textContent).toContain("GET");
    expect(rows[1]!.textContent).toContain("/content/notes");
  });

  it("pages by the next cursor", () => {
    logIs([read("r1", "/v1/x")], "r1");
    render(<Harness />);
    apply(GRANT);
    fireEvent.click(screen.getByRole("button", { name: "Next" }));
    expect(hooks.useOperatorSupportAccess).toHaveBeenLastCalledWith({ grantId: GRANT, cursor: "r1" });
  });

  it("says when nothing was viewed", () => {
    logIs([]);
    render(<Harness />);
    apply(GRANT);
    expect(screen.getByText("Nothing was viewed under this access.")).toBeTruthy();
  });

  it("says when the log answers 404", () => {
    logIs(undefined, null, new AuthHttpError(404, "Not found"));
    render(<Harness />);
    apply(GRANT);
    expect(screen.getByText(/turned off on this hub/)).toBeTruthy();
  });

  it("reads the access handed in from outside, and shows its id in the box", () => {
    render(<Harness initial={GRANT} />);
    expect(hooks.useOperatorSupportAccess).toHaveBeenLastCalledWith({ grantId: GRANT, cursor: undefined });
    expect((screen.getByLabelText("Access id") as HTMLInputElement).value).toBe(GRANT);
    expect(within(screen.getByRole("table", { name: "Pages viewed" })).getAllByRole("row")).toHaveLength(3);
  });
});
