// @vitest-environment jsdom
// The operator-access hook at the `authedJson` boundary: it reads the legacy admin route
// `GET /api/system/operator-access`, each filter becomes its own query key beside the window's
// `limit`/`after`, blanks are left off, and the route's `{items, hasMore}` rows reach the pane as
// the event it reads.
import { createElement, type ReactNode } from "react";
import { afterEach, beforeEach, describe, expect, it, vi } from "vitest";
import { QueryClient, QueryClientProvider } from "@tanstack/react-query";
import { cleanup, renderHook, waitFor } from "@testing-library/react";

const { authedJson } = vi.hoisted(() => ({ authedJson: vi.fn() }));
// `withV1Query` is pure, so the real one builds the URLs under test; only the network is replaced.
vi.mock("../http", async (importOriginal) => ({
  ...(await importOriginal<typeof import("../http")>()),
  authedJson,
}));

import {
  operatorAccessUrl,
  useOperatorAccess,
  type OperatorAccessFilters,
} from "../admin";

const OP = "11111111-1111-4111-8111-111111111111";
const ECO = "22222222-2222-4222-8222-222222222222";

const wire = (over: Record<string, unknown> = {}) => ({
  id: "row-1",
  at: "2026-11-21 10:00:00.123+00",
  operatorAccountId: OP,
  tokenId: null,
  method: "GET",
  path: "/v1/ecosystems",
  route: "/v1/ecosystems",
  targetEcosystemId: ECO,
  requestId: "req-1",
  ip: "127.0.0.1",
  userAgent: "vitest",
  ...over,
});

beforeEach(() => {
  authedJson.mockReset();
  authedJson.mockResolvedValue({ items: [], hasMore: false });
});
afterEach(cleanup);

function run(filters?: OperatorAccessFilters) {
  const client = new QueryClient({
    defaultOptions: { queries: { retry: false } },
  });
  const wrapper = ({ children }: { children: ReactNode }) =>
    createElement(QueryClientProvider, { client }, children);
  return renderHook(() => useOperatorAccess(filters), { wrapper });
}

/** The query of the one URL the hook asked for. */
async function requested(): Promise<URLSearchParams> {
  await waitFor(() => expect(authedJson).toHaveBeenCalled());
  const url = String(authedJson.mock.calls[0]?.[0]);
  expect(url.startsWith("/api/system/operator-access?")).toBe(true);
  return new URLSearchParams(url.slice(url.indexOf("?") + 1));
}

describe("operatorAccessUrl", () => {
  it("is the bare legacy collection with no filters", () => {
    expect(operatorAccessUrl()).toBe("/api/system/operator-access");
  });

  it("drops blank filters rather than sending empty keys", () => {
    expect(
      operatorAccessUrl({
        operatorAccountId: " ",
        targetEcosystemId: "",
        from: undefined,
      }),
    ).toBe("/api/system/operator-access");
  });
});

describe("useOperatorAccess", () => {
  it("goes to the legacy route with a GET, asking for the newest 100 with no filter keys", async () => {
    run();
    const q = await requested();
    // A bare read: no init, so the method is the default GET.
    expect(authedJson.mock.calls[0]?.[1]).toBeUndefined();
    expect(q.get("limit")).toBe("100");
    expect(q.has("after")).toBe(false);
    expect(q.has("starting_after")).toBe(false);
    for (const k of [
      "operator_account_id",
      "target_ecosystem_id",
      "from",
      "to",
    ]) {
      expect(q.has(k)).toBe(false);
    }
  });

  it.each([
    [{ operatorAccountId: OP }, "operator_account_id", OP],
    [{ targetEcosystemId: ECO }, "target_ecosystem_id", ECO],
    [{ from: "2026-11-01T00:00:00.000Z" }, "from", "2026-11-01T00:00:00.000Z"],
    [{ to: "2026-11-21T00:00:00.000Z" }, "to", "2026-11-21T00:00:00.000Z"],
  ] as const)("sends %o as %s", async (filters, key, value) => {
    run(filters);
    const q = await requested();
    expect(q.get(key)).toBe(value);
    expect(q.get("limit")).toBe("100");
  });

  it("sends every filter together", async () => {
    run({
      operatorAccountId: OP,
      targetEcosystemId: ECO,
      from: "2026-11-01T00:00:00.000Z",
      to: "2026-11-21T00:00:00.000Z",
    });
    const q = await requested();
    expect(q.get("operator_account_id")).toBe(OP);
    expect(q.get("target_ecosystem_id")).toBe(ECO);
    expect(q.get("from")).toBe("2026-11-01T00:00:00.000Z");
    expect(q.get("to")).toBe("2026-11-21T00:00:00.000Z");
  });

  it("maps the route's rows onto the event, keeping nulls as null", async () => {
    authedJson.mockResolvedValue({
      items: [
        wire(),
        wire({
          id: "row-2",
          tokenId: "tok",
          route: null,
          targetEcosystemId: null,
          requestId: null,
          ip: null,
          userAgent: null,
        }),
      ],
      hasMore: true,
    });
    const { result } = run();
    await waitFor(() => expect(result.current.rows).toHaveLength(2));
    expect(result.current.rows[0]).toEqual({
      id: "row-1",
      at: "2026-11-21 10:00:00.123+00",
      operatorAccountId: OP,
      tokenId: null,
      method: "GET",
      path: "/v1/ecosystems",
      route: "/v1/ecosystems",
      targetEcosystemId: ECO,
      requestId: "req-1",
      ip: "127.0.0.1",
      userAgent: "vitest",
    });
    expect(result.current.rows[1]).toMatchObject({
      tokenId: "tok",
      route: null,
      targetEcosystemId: null,
      requestId: null,
      ip: null,
      userAgent: null,
    });
    expect(result.current.hasMore).toBe(true);
  });

  it("asks for the next page with the legacy `after` cursor, keeping the filters", async () => {
    authedJson.mockResolvedValueOnce({ items: [wire()], hasMore: true });
    authedJson.mockResolvedValueOnce({
      items: [wire({ id: "row-2" })],
      hasMore: false,
    });
    const { result } = run({ operatorAccountId: OP });
    await waitFor(() => expect(result.current.rows).toHaveLength(1));
    result.current.loadMore();
    await waitFor(() => expect(result.current.rows).toHaveLength(2));
    const url = String(authedJson.mock.calls[1]?.[0]);
    expect(url.startsWith("/api/system/operator-access?")).toBe(true);
    const q = new URLSearchParams(url.slice(url.indexOf("?") + 1));
    expect(q.get("after")).toBe("row-1");
    expect(q.get("operator_account_id")).toBe(OP);
    expect(q.has("starting_after")).toBe(false);
    expect(result.current.hasMore).toBe(false);
  });
});
