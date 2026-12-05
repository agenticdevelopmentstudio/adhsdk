// Recipe: adhsdk ecosystem-config, the web feature-flags client (vector ecosystem-config-021).
// Only the transport is stubbed, so the URL and body the client puts on the wire are asserted.
import { describe, expect, it, vi, beforeEach } from "vitest";
import { QueryClient } from "@tanstack/react-query";

vi.mock("../../http", async (importOriginal) => ({
  ...(await importOriginal<typeof import("../../http")>()),
  authedJson: vi.fn(),
  authedRequest: vi.fn(),
  listAllV1: vi.fn(),
}));

import {
  adminEcosystemFeatureFlagsKey,
  ecosystemFeatureFlagsApi,
  ecosystemFeatureFlagsKey,
  invalidateEcosystemFeatureFlags,
} from "../feature-flags";
import { authedJson } from "../../http";

const mockedJson = vi.mocked(authedJson);

beforeEach(() => {
  mockedJson.mockReset();
});

describe("ecosystemFeatureFlagsApi.update", () => {
  it("ecosystem-config-021: addresses the flag by its key in the path and sends only the ecosystem and the change", async () => {
    mockedJson.mockResolvedValueOnce({
      key: "ui-dark-mode",
      enabled: false,
      description: "",
      created: 1767225600,
      updated: 1767225600,
    });
    const flag = await ecosystemFeatureFlagsApi.update("eco-1", "ui-dark-mode", { enabled: false });
    expect(mockedJson).toHaveBeenCalledTimes(1);
    const [url, init] = mockedJson.mock.calls[0] as [string, RequestInit];
    expect(url).toBe("/api/v1/feature_flags/ui-dark-mode");
    expect(init.method).toBe("POST");
    // The key is immutable and lives in the path; the body never carries it.
    expect(JSON.parse(String(init.body))).toEqual({ ecosystem: "eco-1", enabled: false });
    expect(flag).toMatchObject({ key: "ui-dark-mode", enabled: false });
  });
});

// The two readers of an ecosystem's flag table live in packages that cannot import each other, so
// the keys and the invalidation both of them run after a write are spelled here.
describe("invalidateEcosystemFeatureFlags", () => {
  const seeded = (): QueryClient => {
    const client = new QueryClient();
    for (const eco of ["eco-1", "eco-2"]) {
      client.setQueryData(ecosystemFeatureFlagsKey(eco), []);
      client.setQueryData(adminEcosystemFeatureFlagsKey(eco), []);
    }
    return client;
  };
  const isInvalidated = (client: QueryClient, key: readonly unknown[]) =>
    client.getQueryState(key)?.isInvalidated;

  it("spells the pane's key and the admin console's key for one ecosystem", () => {
    expect(ecosystemFeatureFlagsKey("eco-1")).toEqual(["ecosystem-feature-flags", "eco-1"]);
    // The admin list stays under the `admin` head, which is never persisted.
    expect(adminEcosystemFeatureFlagsKey("eco-1")).toEqual(["admin", "flags", "eco-1"]);
  });

  it("invalidates both readers of that ecosystem's flags, and no other ecosystem's", async () => {
    const client = seeded();
    await invalidateEcosystemFeatureFlags(client, "eco-1");
    expect(isInvalidated(client, ecosystemFeatureFlagsKey("eco-1"))).toBe(true);
    expect(isInvalidated(client, adminEcosystemFeatureFlagsKey("eco-1"))).toBe(true);
    expect(isInvalidated(client, ecosystemFeatureFlagsKey("eco-2"))).toBe(false);
    expect(isInvalidated(client, adminEcosystemFeatureFlagsKey("eco-2"))).toBe(false);
  });
});
