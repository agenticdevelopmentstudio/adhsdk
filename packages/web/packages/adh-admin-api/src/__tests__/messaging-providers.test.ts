// @vitest-environment jsdom
// The platform's messaging providers at the http boundary: each hook calls its legacy admin route
// with that route's method, the camelCase answers reach the pane as the snake_case rows it reads,
// every mutation refreshes the providers list, and the pane's row model offers a webhook-secret
// rotate to Postmark only.
import { beforeEach, describe, expect, it, vi } from "vitest";
import { createElement, type ReactNode } from "react";
import { QueryClient, QueryClientProvider } from "@tanstack/react-query";
import { renderHook, waitFor } from "@testing-library/react";

const { authedJson, authedRequest, listAllV1 } = vi.hoisted(() => ({
  authedJson: vi.fn(),
  authedRequest: vi.fn(),
  listAllV1: vi.fn(),
}));
vi.mock("../http", async (importOriginal) => ({
  ...(await importOriginal<typeof import("../http")>()),
  authedJson,
  authedRequest,
  listAllV1,
}));

const { AuthHttpError } = await import("@adh-sdk/auth/client");
const {
  MESSAGING_PROVIDERS_KEY,
  messagingProviderRows,
  useMessagingProviders,
  useRemoveMessagingProvider,
  useRotateMessagingWebhookSecret,
  useSetMessagingProvider,
  useTestMessagingProvider,
} = await import("../admin");

type Wire = Parameters<typeof messagingProviderRows>[0][number];

const HUB = "00000000-0000-4000-8000-00000000a001";

function harness() {
  const client = new QueryClient({ defaultOptions: { queries: { retry: false } } });
  const invalidate = vi.spyOn(client, "invalidateQueries");
  const wrapper = ({ children }: { children: ReactNode }) =>
    createElement(QueryClientProvider, { client }, children);
  return { client, invalidate, wrapper };
}

/** Whether `invalidateQueries` was called with the providers list key. */
function invalidatedProviders(invalidate: ReturnType<typeof harness>["invalidate"]): boolean {
  return invalidate.mock.calls.some(
    ([filters]) => JSON.stringify(filters?.queryKey) === JSON.stringify(MESSAGING_PROVIDERS_KEY),
  );
}

/** A row in the pane's (snake_case) shape, for the row model. */
const config = (o: Partial<Wire> & { provider_id: string }): Wire =>
  ({
    id: `id-${o.provider_id}`,
    ecosystem_id: HUB,
    name: o.provider_id,
    rdid: null,
    config: {},
    has_secret: true,
    active: true,
    ...o,
  }) as Wire;

/** A config as the legacy route answers it (camelCase, ISO timestamps). */
const legacyConfig = (o: Record<string, unknown> & { providerId: string }) => ({
  id: `id-${o.providerId}`,
  ecosystemId: HUB,
  name: o.providerId,
  rdid: null,
  config: { fromEmail: "noreply@example.com" },
  hasSecret: true,
  updatedBy: null,
  createdAt: "2026-11-01T00:00:00.000Z",
  updatedAt: "2026-11-02T00:00:00.000Z",
  ...o,
});

beforeEach(() => {
  authedJson.mockReset();
  authedRequest.mockReset();
  listAllV1.mockReset();
  authedJson.mockResolvedValue(legacyConfig({ providerId: "postmark" }));
  authedRequest.mockResolvedValue(undefined);
  listAllV1.mockResolvedValue([]);
});

describe("each messaging provider call goes to its legacy route, with the legacy method", () => {
  it("lists with GET /api/messaging/providers", async () => {
    authedJson.mockResolvedValue({ data: [] });
    const { wrapper } = harness();
    const { result } = renderHook(() => useMessagingProviders(), { wrapper });
    await waitFor(() => expect(result.current.isSuccess).toBe(true));
    expect(authedJson).toHaveBeenCalledWith("/api/messaging/providers");
    expect(listAllV1).not.toHaveBeenCalled();
  });

  it("sets with PUT /api/messaging/providers/{providerId}", async () => {
    const { wrapper } = harness();
    const { result } = renderHook(() => useSetMessagingProvider(), { wrapper });
    await result.current.mutateAsync({ providerId: "twilio", fields: { accountSid: "AC1" } });
    expect(authedJson.mock.calls[0]?.[0]).toBe("/api/messaging/providers/twilio");
    expect(authedJson.mock.calls[0]?.[1]).toMatchObject({ method: "PUT" });
  });

  it("removes with DELETE /api/messaging/providers/{providerId}", async () => {
    const { wrapper } = harness();
    const { result } = renderHook(() => useRemoveMessagingProvider(), { wrapper });
    await result.current.mutateAsync("postmark");
    expect(authedRequest).toHaveBeenCalledWith("/api/messaging/providers/postmark", {
      method: "DELETE",
    });
  });

  it("tests with POST /api/messaging/providers/{providerId}/test", async () => {
    authedJson.mockResolvedValue({ status: "sent" });
    const { wrapper } = harness();
    const { result } = renderHook(() => useTestMessagingProvider(), { wrapper });
    await result.current.mutateAsync({ providerId: "postmark" });
    expect(authedJson.mock.calls[0]?.[0]).toBe("/api/messaging/providers/postmark/test");
    expect(authedJson.mock.calls[0]?.[1]).toMatchObject({ method: "POST" });
  });

  it("rotates with POST /api/messaging/providers/{providerId}/rotate-webhook-secret", async () => {
    const { wrapper } = harness();
    const { result } = renderHook(() => useRotateMessagingWebhookSecret(), { wrapper });
    await result.current.mutateAsync("postmark");
    expect(authedJson).toHaveBeenCalledWith(
      "/api/messaging/providers/postmark/rotate-webhook-secret",
      { method: "POST" },
    );
  });
});

describe("useMessagingProviders", () => {
  it("unwraps `data` and maps each camelCase row onto the pane's snake_case row", async () => {
    authedJson.mockResolvedValue({
      data: [
        {
          ...legacyConfig({ providerId: "postmark" }),
          active: true,
          deliverabilityWebhook: {
            url: "https://hub.example/webhooks/postmark",
            secretHeader: "X-Webhook-Secret",
            secret: null,
            instruction: "Paste this into Postmark.",
          },
        },
        { ...legacyConfig({ providerId: "twilio", hasSecret: false }), active: false },
      ],
    });
    const { wrapper } = harness();
    const { result } = renderHook(() => useMessagingProviders(), { wrapper });
    await waitFor(() => expect(result.current.isSuccess).toBe(true));
    expect(result.current.data?.map((c) => c.provider_id)).toEqual(["postmark", "twilio"]);
    expect(result.current.data?.[0]).toEqual({
      id: "id-postmark",
      ecosystem_id: HUB,
      provider_id: "postmark",
      name: "postmark",
      rdid: null,
      config: { fromEmail: "noreply@example.com" },
      has_secret: true,
      updated_by: null,
      created: 1793491200,
      updated: 1793577600,
      deliverability_webhook: {
        url: "https://hub.example/webhooks/postmark",
        secret_header: "X-Webhook-Secret",
        secret: null,
        instruction: "Paste this into Postmark.",
      },
      active: true,
    });
    expect(result.current.data?.[1]).toMatchObject({ has_secret: false, active: false });
  });
});

describe("the provider mutations", () => {
  it("sets a provider with a PUT on its item path, sending the fields, and refreshes the list", async () => {
    const { wrapper, invalidate } = harness();
    const { result } = renderHook(() => useSetMessagingProvider(), { wrapper });
    const saved = await result.current.mutateAsync({
      providerId: "twilio",
      fields: { accountSid: "AC1", authToken: "t", fromNumber: "+15551234567" },
    });
    expect(authedJson).toHaveBeenCalledWith("/api/messaging/providers/twilio", {
      method: "PUT",
      body: JSON.stringify({
        fields: { accountSid: "AC1", authToken: "t", fromNumber: "+15551234567" },
      }),
    });
    expect(saved).toMatchObject({ provider_id: "postmark", has_secret: true });
    await waitFor(() => expect(invalidatedProviders(invalidate)).toBe(true));
  });

  it("sends `enabled` only when the caller sets it", async () => {
    const { wrapper } = harness();
    const { result } = renderHook(() => useSetMessagingProvider(), { wrapper });
    await result.current.mutateAsync({ providerId: "postmark", fields: {}, enabled: false });
    expect(authedJson).toHaveBeenCalledWith("/api/messaging/providers/postmark", {
      method: "PUT",
      body: JSON.stringify({ fields: {}, enabled: false }),
    });
  });

  it("removes a provider with a DELETE and refreshes the list", async () => {
    const { wrapper, invalidate } = harness();
    const { result } = renderHook(() => useRemoveMessagingProvider(), { wrapper });
    await result.current.mutateAsync("postmark");
    expect(authedRequest).toHaveBeenCalledWith("/api/messaging/providers/postmark", {
      method: "DELETE",
    });
    await waitFor(() => expect(invalidatedProviders(invalidate)).toBe(true));
  });

  it("tests a provider with a POST to /test, sending `to` only when given", async () => {
    authedJson.mockResolvedValue({ status: "sent", providerId: "pm-1" });
    const { wrapper, invalidate } = harness();
    const { result } = renderHook(() => useTestMessagingProvider(), { wrapper });
    const sent = await result.current.mutateAsync({ providerId: "postmark" });
    expect(sent).toEqual({ status: "sent", provider_id: "pm-1" });
    expect(authedJson).toHaveBeenLastCalledWith("/api/messaging/providers/postmark/test", {
      method: "POST",
      body: JSON.stringify({}),
    });
    // A refused send answers 422 with the result body, and authedJson throws on any non-ok status.
    authedJson.mockRejectedValue(
      new AuthHttpError(422, "bad number", undefined, { status: "failed", error: "bad number" }),
    );
    invalidate.mockClear();
    const failed = await result.current.mutateAsync({ providerId: "twilio", to: "+15550001111" });
    expect(failed).toEqual({ status: "failed", error: "bad number" });
    expect(authedJson).toHaveBeenLastCalledWith("/api/messaging/providers/twilio/test", {
      method: "POST",
      body: JSON.stringify({ to: "+15550001111" }),
    });
    await waitFor(() => expect(invalidatedProviders(invalidate)).toBe(true));
    // The failed send is logged too, so the message log refreshes.
    expect(invalidate).toHaveBeenCalledWith({ queryKey: ["admin", "messaging", "log"] });
  });

  it("a test send's other errors still reject", async () => {
    const { wrapper } = harness();
    const { result } = renderHook(() => useTestMessagingProvider(), { wrapper });
    authedJson.mockRejectedValue(new AuthHttpError(404, "no such provider", undefined, { error: "x" }));
    await expect(result.current.mutateAsync({ providerId: "nope" })).rejects.toThrow(
      "no such provider",
    );
    authedJson.mockRejectedValue(new AuthHttpError(422, "invalid", undefined, { error: "bad to" }));
    await expect(result.current.mutateAsync({ providerId: "twilio", to: "x" })).rejects.toThrow(
      "invalid",
    );
  });

  it("rotates the webhook secret with a POST to /rotate-webhook-secret, hands back the new secret, and refreshes the list", async () => {
    authedJson.mockResolvedValue(
      legacyConfig({
        providerId: "postmark",
        deliverabilityWebhook: {
          url: "https://hub.example/webhooks/postmark",
          secretHeader: "X-Webhook-Secret",
          secret: "new-secret",
          instruction: "Paste this into Postmark.",
        },
      }),
    );
    const { wrapper, invalidate } = harness();
    const { result } = renderHook(() => useRotateMessagingWebhookSecret(), { wrapper });
    const rotated = await result.current.mutateAsync("postmark");
    expect(authedJson).toHaveBeenCalledWith(
      "/api/messaging/providers/postmark/rotate-webhook-secret",
      { method: "POST" },
    );
    expect(rotated.deliverability_webhook?.secret).toBe("new-secret");
    expect(rotated.deliverability_webhook?.secret_header).toBe("X-Webhook-Secret");
    await waitFor(() => expect(invalidatedProviders(invalidate)).toBe(true));
  });

  it("does not refresh the list when a write fails", async () => {
    authedRequest.mockRejectedValue(new Error("not found"));
    const { wrapper, invalidate } = harness();
    const { result } = renderHook(() => useRemoveMessagingProvider(), { wrapper });
    await expect(result.current.mutateAsync("twilio")).rejects.toThrow(/not found/);
    expect(invalidatedProviders(invalidate)).toBe(false);
  });
});

describe("messagingProviderRows", () => {
  it("has one row per provider, Postmark first, set or not", () => {
    const rows = messagingProviderRows([config({ provider_id: "postmark" })]);
    expect(rows.map((r) => r.providerId)).toEqual(["postmark", "twilio"]);
    expect(rows[0]!.config?.provider_id).toBe("postmark");
    expect(rows[1]!.config).toBeNull();
  });

  it("offers rotate-webhook-secret for Postmark and never for Twilio", () => {
    const rows = messagingProviderRows([
      config({ provider_id: "postmark" }),
      config({ provider_id: "twilio" }),
    ]);
    const byId = Object.fromEntries(rows.map((r) => [r.providerId, r]));
    expect(byId.postmark!.canRotateWebhookSecret).toBe(true);
    expect(byId.twilio!.canRotateWebhookSecret).toBe(false);
  });

  it("shows the active row when a provider has more than one", () => {
    const rows = messagingProviderRows([
      config({ provider_id: "twilio", id: "old", active: false }),
      config({ provider_id: "twilio", id: "live", active: true }),
    ]);
    expect(rows[1]!.config?.id).toBe("live");
  });

  it("ignores providers other than Postmark and Twilio", () => {
    const rows = messagingProviderRows([config({ provider_id: "sendgrid" })]);
    expect(rows.every((r) => r.config === null)).toBe(true);
  });

  it("requires a recipient for a Twilio test only", () => {
    const rows = messagingProviderRows([]);
    expect(rows.map((r) => r.testNeedsRecipient)).toEqual([false, true]);
  });
});
