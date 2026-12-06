// @vitest-environment jsdom
// The provider-template client at the http boundary: the admin writes, the probe and the catalog
// sync go to their legacy routes with the legacy method and camelCase bodies, each legacy answer
// comes back in the `/v1` shape the panes read, and the public reads stay on `/v1`.
import { beforeEach, describe, expect, it, vi } from "vitest";
import { createElement, type ReactNode } from "react";
import { QueryClient, QueryClientProvider } from "@tanstack/react-query";
import { renderHook, waitFor } from "@testing-library/react";

const { authedJson, authedRequest } = vi.hoisted(() => ({
  authedJson: vi.fn(),
  authedRequest: vi.fn(),
}));
vi.mock("../http", async (importOriginal) => ({
  ...(await importOriginal<typeof import("../http")>()),
  authedJson,
  authedRequest,
}));

const {
  useCreateProviderTemplate,
  useDeleteProviderTemplate,
  useRunSync,
  useSyncStatus,
  useTemplateSyncKeys,
  useUpdateProviderTemplate,
  useVerifyProviderTemplate,
} = await import("../llm-providers");

const legacyTemplate = {
  id: "pt1",
  providerKind: "external",
  name: "Bedrock",
  baseUrl: "https://bedrock.example",
  documentationUrl: null,
  statusUrl: null,
  connectionSpec: {
    specVersion: 1,
    urlVars: [{ name: "region" }],
    auth: { type: "oauth2", tokenUrl: "https://auth.example/token" },
    defaultQuery: { a: "1" },
  },
  availableVia: { note: "", templates: [] },
  modalities: ["chat"],
  createdAt: "2026-01-01T00:00:00.000Z",
  updatedAt: "2026-01-02T00:00:00.000Z",
  models: [
    {
      id: "m1",
      name: "model-a",
      description: null,
      metadata: null,
      source: "synced",
      lastSyncedAt: "2026-01-02T00:00:00Z",
      createdAt: "2026-01-01T00:00:00.000Z",
    },
  ],
};

const v1Template = {
  id: "pt1",
  provider_kind: "external",
  name: "Bedrock",
  base_url: "https://bedrock.example",
  documentation_url: null,
  status_url: null,
  connection_spec: {
    spec_version: 1,
    url_vars: [{ name: "region" }],
    auth: { type: "oauth2", token_url: "https://auth.example/token" },
    default_query: { a: "1" },
  },
  available_via: { note: "", templates: [] },
  modalities: ["chat"],
  created: 1767225600,
  updated: 1767312000,
  models: [
    {
      id: "m1",
      name: "model-a",
      description: null,
      metadata: null,
      source: "synced",
      last_synced_at: "2026-01-02T00:00:00Z",
      created: 1767225600,
    },
  ],
};

function wrapper({ children }: { children: ReactNode }) {
  const client = new QueryClient({ defaultOptions: { queries: { retry: false } } });
  return createElement(QueryClientProvider, { client }, children);
}

beforeEach(() => {
  authedJson.mockReset();
  authedRequest.mockReset();
});

describe("each admin call goes to its legacy route, with the legacy method", () => {
  it("create POSTs the legacy body to /persona/provider-templates", async () => {
    authedJson.mockResolvedValue(legacyTemplate);
    const { result } = renderHook(() => useCreateProviderTemplate(), { wrapper });
    await result.current.mutateAsync({
      provider_kind: "openai",
      name: "OpenAI",
      base_url: "https://api.openai.com/v1",
      sync_keys: { models_dev: "openai", arena_vendor: "OpenAI" },
      models: ["gpt-x"],
    });
    const [url, init] = authedJson.mock.calls[0];
    expect(url).toBe("/api/persona/provider-templates");
    expect(init.method).toBe("POST");
    expect(JSON.parse(init.body)).toEqual({
      syncKeys: { modelsDev: "openai", arenaVendor: "OpenAI" },
      models: ["gpt-x"],
      providerKind: "openai",
      name: "OpenAI",
      baseUrl: "https://api.openai.com/v1",
    });
  });

  it("update PUTs only the fields given, and a null connection spec clears it", async () => {
    authedJson.mockResolvedValue(legacyTemplate);
    const { result } = renderHook(() => useUpdateProviderTemplate(), { wrapper });
    await result.current.mutateAsync({ id: "pt1", name: "Renamed", connection_spec: null });
    const [url, init] = authedJson.mock.calls[0];
    expect(url).toBe("/api/persona/provider-templates/pt1");
    expect(init.method).toBe("PUT");
    expect(JSON.parse(init.body)).toEqual({ name: "Renamed", connectionSpec: null });
  });

  it("delete DELETEs /persona/provider-templates/{id}", async () => {
    authedRequest.mockResolvedValue(new Response(JSON.stringify({ ok: true })));
    const { result } = renderHook(() => useDeleteProviderTemplate(), { wrapper });
    await result.current.mutateAsync("pt1");
    expect(authedRequest).toHaveBeenCalledWith("/api/persona/provider-templates/pt1", {
      method: "DELETE",
    });
  });

  it("verify POSTs { apiKey, baseUrl } to the legacy probe", async () => {
    authedJson.mockResolvedValue({ ok: true, models: [{ id: "m" }] });
    const { result } = renderHook(() => useVerifyProviderTemplate(), { wrapper });
    const out = await result.current.mutateAsync({
      id: "pt1",
      apiKey: "sk-1",
      baseUrl: " https://x ",
    });
    expect(out).toEqual({ ok: true, models: [{ id: "m" }] });
    expect(authedJson).toHaveBeenCalledWith("/api/persona/provider-templates/pt1/verify", {
      method: "POST",
      body: JSON.stringify({ apiKey: "sk-1", baseUrl: "https://x" }),
    });
  });

  it("verify leaves a blank base URL out", async () => {
    authedJson.mockResolvedValue({ ok: false, error: "401" });
    const { result } = renderHook(() => useVerifyProviderTemplate(), { wrapper });
    await result.current.mutateAsync({ id: "pt1", apiKey: "sk-1", baseUrl: "  " });
    expect(authedJson.mock.calls[0][1].body).toBe(JSON.stringify({ apiKey: "sk-1" }));
  });

  it("sync POSTs /persona/provider-templates/sync and answers snake_case outcomes", async () => {
    authedJson.mockResolvedValue({
      outcomes: [
        { source: "openrouter", ok: true, templatesTouched: 2, modelsUpserted: 5, modelsDeleted: 1 },
      ],
    });
    const { result } = renderHook(() => useRunSync(), { wrapper });
    const out = await result.current.mutateAsync();
    expect(authedJson).toHaveBeenCalledWith("/api/persona/provider-templates/sync", {
      method: "POST",
    });
    expect(out).toEqual({
      outcomes: [
        {
          source: "openrouter",
          ok: true,
          templates_touched: 2,
          models_upserted: 5,
          models_deleted: 1,
        },
      ],
    });
  });
});

describe("legacy answers come back in the /v1 shape", () => {
  it("a created template: snake_case fields, nested spec and models, unix-second times", async () => {
    authedJson.mockResolvedValue(legacyTemplate);
    const { result } = renderHook(() => useCreateProviderTemplate(), { wrapper });
    const out = await result.current.mutateAsync({
      provider_kind: "external",
      name: "Bedrock",
      base_url: "https://bedrock.example",
    });
    expect(out).toEqual(v1Template);
  });

  it("an updated template with no connection spec", async () => {
    authedJson.mockResolvedValue({ ...legacyTemplate, connectionSpec: null });
    const { result } = renderHook(() => useUpdateProviderTemplate(), { wrapper });
    const out = await result.current.mutateAsync({ id: "pt1", name: "x" });
    expect(out).toEqual({ ...v1Template, connection_spec: null });
  });
});

describe("the sync reads go to the admin routes", () => {
  it("sync status reads /persona/provider-templates/sync-status and snake-cases the runs", async () => {
    authedJson.mockResolvedValue({
      sources: [{ source: "openrouter", lastRunAt: "2026-01-02T00:00:00Z", ok: true, detail: null }],
    });
    const { result } = renderHook(() => useSyncStatus(), { wrapper });
    await waitFor(() => expect(result.current.isSuccess).toBe(true));
    expect(authedJson).toHaveBeenCalledWith("/api/persona/provider-templates/sync-status");
    expect(result.current.data).toEqual({
      sources: [{ source: "openrouter", last_run_at: "2026-01-02T00:00:00Z", ok: true, detail: null }],
    });
  });

  it("sync status leaves the free-form detail map's keys as the route sent them", async () => {
    authedJson.mockResolvedValue({
      sources: [
        {
          source: "openrouter",
          lastRunAt: "2026-01-02T00:00:00Z",
          ok: true,
          detail: { modelsUpserted: 12, templatesTouched: 3 },
        },
      ],
    });
    const { result } = renderHook(() => useSyncStatus(), { wrapper });
    await waitFor(() => expect(result.current.isSuccess).toBe(true));
    expect(result.current.data?.sources[0]).toEqual({
      source: "openrouter",
      last_run_at: "2026-01-02T00:00:00Z",
      ok: true,
      detail: { modelsUpserted: 12, templatesTouched: 3 },
    });
  });

  it("one template's sync keys read /persona/provider-templates/{id}/sync-keys", async () => {
    authedJson.mockResolvedValue({ syncKeys: { modelsDev: "openai", arenaVendor: "OpenAI" } });
    const { result } = renderHook(() => useTemplateSyncKeys("pt1"), { wrapper });
    await waitFor(() => expect(result.current.isSuccess).toBe(true));
    expect(authedJson).toHaveBeenCalledWith("/api/persona/provider-templates/pt1/sync-keys");
    expect(result.current.data).toEqual({
      sync_keys: { sync_keys: { models_dev: "openai", arena_vendor: "OpenAI" } },
    });
  });

  it("a template that never syncs answers a null mapping", async () => {
    authedJson.mockResolvedValue({ syncKeys: null });
    const { result } = renderHook(() => useTemplateSyncKeys("pt1"), { wrapper });
    await waitFor(() => expect(result.current.isSuccess).toBe(true));
    expect(result.current.data).toEqual({ sync_keys: { sync_keys: null } });
  });
});
