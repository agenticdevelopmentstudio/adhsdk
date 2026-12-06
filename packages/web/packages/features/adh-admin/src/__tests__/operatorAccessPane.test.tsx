// @vitest-environment jsdom
// The Operator access pane: renders the log's rows (who by email, the request, the target
// ecosystem, the request id) and sends a filter only when it is applied.
import { afterEach, beforeEach, describe, expect, it, vi } from "vitest";
import { QueryClient, QueryClientProvider } from "@tanstack/react-query";
import {
  cleanup,
  fireEvent,
  render,
  screen,
  waitFor,
} from "@testing-library/react";

const { authedJson } = vi.hoisted(() => ({ authedJson: vi.fn() }));
// Only the network is replaced; `withV1Query` stays real so the query the client builds is read.
vi.mock("@adh-sdk/auth/client", async (importOriginal) => ({
  ...(await importOriginal<typeof import("@adh-sdk/auth/client")>()),
  authedJson,
}));

import { OperatorAccessPane } from "../panes/OperatorAccessPane";

const OP = "11111111-1111-4111-8111-111111111111";
const OP2 = "33333333-3333-4333-8333-333333333333";
const ECO = "22222222-2222-4222-8222-222222222222";

const OPERATORS_URL = "/api/auth/capabilities/operators";
const ACCESS_PATH = "/api/system/operator-access";

// A row as the legacy operator-access route answers it: camelCase.
const row = {
  id: "row-1",
  at: "2026-11-21 10:00:00.123+00",
  operatorAccountId: OP,
  tokenId: null,
  method: "POST",
  path: "/v1/ecosystems/abc/members",
  route: "/v1/ecosystems/:id/members",
  targetEcosystemId: ECO,
  requestId: "req-abcdef1234",
  ip: null,
  userAgent: null,
};

let accessPage: { items: unknown[]; hasMore: boolean };
let operatorsFail = false;

beforeEach(() => {
  accessPage = { items: [row], hasMore: false };
  operatorsFail = false;
  authedJson.mockReset();
  authedJson.mockImplementation(async (url: string) => {
    if (url === OPERATORS_URL) {
      if (operatorsFail) throw new Error("boom");
      return {
        operators: [
          { id: OP, email: "root@example.com", name: "Root", createdAt: "2026-11-01T00:00:00.000Z", holdsAdmin: true },
          { id: OP2, email: "second@example.com", name: "Second", createdAt: "2026-11-01T00:00:00.000Z", holdsAdmin: false },
        ],
      };
    }
    if (url.startsWith(ACCESS_PATH)) return accessPage;
    return {};
  });
});
afterEach(cleanup);

function mount() {
  const client = new QueryClient({
    defaultOptions: { queries: { retry: false } },
  });
  render(
    <QueryClientProvider client={client}>
      <OperatorAccessPane />
    </QueryClientProvider>,
  );
}

/** The URLs of the log reads so far (the operator list shares authedJson). */
const accessCalls = () =>
  authedJson.mock.calls.filter((c) => String(c[0]).startsWith(ACCESS_PATH));

function lastQuery(): URLSearchParams {
  const url = String(accessCalls().at(-1)?.[0]);
  return new URLSearchParams(url.slice(url.indexOf("?") + 1));
}

describe("OperatorAccessPane", () => {
  it("renders who, the request, the target ecosystem and the request id", async () => {
    mount();
    expect(
      await screen.findByText("POST /v1/ecosystems/abc/members"),
    ).toBeTruthy();
    // Who resolves to the operator's email once the operator list arrives.
    await waitFor(() =>
      expect(
        screen
          .getAllByText("root@example.com")
          .some((el) => el.tagName === "SPAN"),
      ).toBe(true),
    );
    expect(screen.getByText(ECO.slice(0, 8))).toBeTruthy();
    expect(screen.getByText("req-abcd")).toBeTruthy();
  });

  it("sends the operator and ecosystem filters only when applied, and clears them", async () => {
    mount();
    await screen.findByText("POST /v1/ecosystems/abc/members");
    expect(lastQuery().has("operator_account_id")).toBe(false);

    await screen.findByRole("option", { name: "second@example.com" });
    const before = accessCalls().length;
    fireEvent.change(screen.getByLabelText("Operator"), {
      target: { value: OP2 },
    });
    fireEvent.change(screen.getByLabelText("Ecosystem id"), {
      target: { value: ` ${ECO} ` },
    });
    // Editing alone asks for nothing new: the window is keyed on the applied filters.
    await new Promise((r) => setTimeout(r, 20));
    expect(accessCalls().length).toBe(before);

    fireEvent.click(screen.getByRole("button", { name: "Apply filters" }));
    await waitFor(() =>
      expect(lastQuery().get("operator_account_id")).toBe(OP2),
    );
    expect(lastQuery().get("target_ecosystem_id")).toBe(ECO);
    expect(lastQuery().get("limit")).toBe("100");

    fireEvent.click(screen.getByRole("button", { name: "Clear" }));
    await waitFor(() =>
      expect(lastQuery().has("operator_account_id")).toBe(false),
    );
    expect(lastQuery().has("target_ecosystem_id")).toBe(false);
  });

  it("at the gateway's 200-row cap, says to narrow rather than calling it the whole log", async () => {
    const rows = Array.from({ length: 200 }, (_, i) => ({ ...row, id: `row-${i}` }));
    accessPage = { items: rows, hasMore: true };
    mount();
    await screen.findAllByText("POST /v1/ecosystems/abc/members");
    const caption = await screen.findByText(/200 entries/);
    expect(caption.textContent).not.toContain("the whole log");
    expect(caption.textContent).toContain("narrow them to reach older entries");
    expect(screen.queryByRole("button", { name: "Load older entries" })).toBeNull();
  });

  it("offers a former operator seen in the rows as a filter", async () => {
    const FORMER = "44444444-4444-4444-8444-444444444444";
    accessPage = {
      items: [row, { ...row, id: "row-2", operatorAccountId: FORMER }],
      hasMore: false,
    };
    mount();
    await screen.findByRole("option", { name: "second@example.com" });
    const option = await screen.findByRole("option", {
      name: "44444444 (not a current operator)",
    });
    expect(option.getAttribute("value")).toBe(FORMER);
    fireEvent.change(screen.getByLabelText("Operator"), {
      target: { value: FORMER },
    });
    fireEvent.click(screen.getByRole("button", { name: "Apply filters" }));
    await waitFor(() =>
      expect(lastQuery().get("operator_account_id")).toBe(FORMER),
    );
  });

  it("marks edits that are not applied yet, until Apply", async () => {
    mount();
    await screen.findByText("POST /v1/ecosystems/abc/members");
    await screen.findByRole("option", { name: "second@example.com" });
    expect(screen.queryByText(/Not applied yet/)).toBeNull();
    fireEvent.change(screen.getByLabelText("Operator"), {
      target: { value: OP2 },
    });
    expect(screen.getByText(/Not applied yet/)).toBeTruthy();
    fireEvent.click(screen.getByRole("button", { name: "Apply filters" }));
    await waitFor(() => expect(screen.queryByText(/Not applied yet/)).toBeNull());
  });

  it("says so when the operator list fails to load", async () => {
    operatorsFail = true;
    mount();
    await screen.findByText("POST /v1/ecosystems/abc/members");
    expect(
      (await screen.findByText(/load the operator list/)).textContent,
    ).toMatch(/short account/);
  });

  it("re-reads the log when the filters in force are applied again", async () => {
    mount();
    await screen.findByText("POST /v1/ecosystems/abc/members");
    const before = accessCalls().length;
    fireEvent.click(screen.getByRole("button", { name: "Apply filters" }));
    await waitFor(() =>
      expect(accessCalls().length).toBeGreaterThan(before),
    );
    expect(lastQuery().has("operator_account_id")).toBe(false);
  });

  it("refuses a partial ecosystem id beside the field, keeping the list", async () => {
    mount();
    await screen.findByText("POST /v1/ecosystems/abc/members");
    const before = accessCalls().length;
    fireEvent.change(screen.getByLabelText("Ecosystem id"), {
      target: { value: "22222222" },
    });
    fireEvent.click(screen.getByRole("button", { name: "Apply filters" }));
    expect((await screen.findByRole("alert")).textContent).toMatch(
      /whole ecosystem id/,
    );
    expect(
      screen.getByLabelText("Ecosystem id").getAttribute("aria-invalid"),
    ).toBe("true");
    await new Promise((r) => setTimeout(r, 20));
    expect(accessCalls().length).toBe(before);
    expect(screen.getByText("POST /v1/ecosystems/abc/members")).toBeTruthy();
  });

  it("refuses a From at or after To", async () => {
    mount();
    await screen.findByText("POST /v1/ecosystems/abc/members");
    const before = accessCalls().length;
    fireEvent.change(screen.getByLabelText("From"), {
      target: { value: "2026-11-21T10:00" },
    });
    fireEvent.change(screen.getByLabelText("To"), {
      target: { value: "2026-11-01T10:00" },
    });
    fireEvent.click(screen.getByRole("button", { name: "Apply filters" }));
    expect((await screen.findByRole("alert")).textContent).toBe(
      "From must be earlier than To.",
    );
    await new Promise((r) => setTimeout(r, 20));
    expect(accessCalls().length).toBe(before);
  });

  it("sends a time range as ISO text", async () => {
    mount();
    await screen.findByText("POST /v1/ecosystems/abc/members");
    fireEvent.change(screen.getByLabelText("From"), {
      target: { value: "2026-11-01T09:30" },
    });
    fireEvent.click(screen.getByRole("button", { name: "Apply filters" }));
    await waitFor(() => expect(lastQuery().has("from")).toBe(true));
    expect(lastQuery().get("from")).toBe(
      new Date("2026-11-01T09:30").toISOString(),
    );
    expect(lastQuery().has("to")).toBe(false);
  });
});
