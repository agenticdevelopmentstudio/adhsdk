// @vitest-environment jsdom
//
// The idle warmer writes the exact key useBillingContext reads — the shared `billingContextKey`
// under the data package's `resourceListQueryKey` — as the list of one the hook caches, and never
// throws on a failing loader.
import { afterEach, describe, expect, it, vi } from "vitest";

vi.mock("../api/billing", () => ({ getBillingContext: vi.fn() }));

import { resourceListQueryKey, type WorkspaceWarmContext } from "@adh-sdk/data";
import { getToolkitQueryClient } from "@adh-sdk/data/query";
import { getBillingContext } from "../api/billing";
import { billingContextKey, warmBilling } from "../useBillingContext";

const client = getToolkitQueryClient();
const ctx: WorkspaceWarmContext = {
  client,
  tenantId: "t1",
  slug: "acme",
  defaultEcosystemId: null,
  hubEcosystemId: null,
};
const KEY = resourceListQueryKey("t1", billingContextKey("acme"));

afterEach(() => {
  client.clear();
  vi.clearAllMocks();
});

describe("warmBilling", () => {
  it("writes the context, as a list of one, under the key the hook reads", async () => {
    const context = { ecosystemId: "e1", billingEnabled: true, canManage: true, stripeStatus: "connected" };
    vi.mocked(getBillingContext).mockResolvedValue(context as never);

    await warmBilling(ctx);

    expect(billingContextKey("acme")).toBe("billing:context:acme");
    expect(client.getQueryData(KEY)).toEqual([context]);
  });

  it("never throws when the loader fails, and leaves no failed entry behind", async () => {
    vi.mocked(getBillingContext).mockRejectedValue(new Error("boom"));

    await expect(warmBilling(ctx)).resolves.toBeUndefined();
    expect(client.getQueryState(KEY)).toBeUndefined();
  });
});
