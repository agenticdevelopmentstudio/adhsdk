// @vitest-environment jsdom
// The Reserved Identifiers pane over a list the route says is incomplete: the legacy route caps
// its merged list and flags the cut with `truncated`, and past the cap an empty search is not
// evidence that a name is free, so the pane has to say the list is incomplete.
// Only the network is replaced (`@adh-sdk/auth/client`).
import { afterEach, beforeEach, describe, expect, it, vi } from "vitest";
import { QueryClient, QueryClientProvider } from "@tanstack/react-query";
import { cleanup, render, screen } from "@testing-library/react";

const { authedJson } = vi.hoisted(() => ({ authedJson: vi.fn() }));
vi.mock("@adh-sdk/auth/client", async (importOriginal) => ({
  ...(await importOriginal<typeof import("@adh-sdk/auth/client")>()),
  authedJson,
}));
vi.mock("next/navigation", () => ({ useRouter: () => ({ push: vi.fn() }) }));

import { ReservedIdentifiersPane } from "./ReservedIdentifiersPane";

const held = (rdid: string) => ({
  rdid,
  entityType: "ecosystem",
  entityId: `id-${rdid}`,
  reason: "orphan",
  heldSince: "2026-01-01T00:00:00Z",
  releasable: true,
});

function serve(truncated: boolean) {
  authedJson.mockResolvedValue({
    items: [held("ecosystem.acme")],
    page: 1,
    pageSize: 200,
    total: 1,
    truncated,
  });
}

async function mount() {
  const client = new QueryClient({ defaultOptions: { queries: { retry: false } } });
  render(
    <QueryClientProvider client={client}>
      <ReservedIdentifiersPane />
    </QueryClientProvider>,
  );
  await screen.findByText("ecosystem.acme");
}

beforeEach(() => authedJson.mockReset());
afterEach(cleanup);

describe("a truncated list", () => {
  it("warns that not every held name is shown", async () => {
    serve(true);
    await mount();
    expect(screen.getByText("Not every held name is shown")).toBeTruthy();
  });

  it("shows no warning when the route answered every held name", async () => {
    serve(false);
    await mount();
    expect(screen.queryByText("Not every held name is shown")).toBeNull();
  });
});
