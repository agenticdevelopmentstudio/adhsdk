// @vitest-environment jsdom
// The authentication-settings API layer at the `authedJson` boundary: every admin call goes to
// its legacy route in the admin document, with the legacy method; request bodies go out in the
// legacy camelCase, and the legacy camelCase responses come back in the snake_case shapes the
// panes read.
import { beforeEach, describe, expect, it, vi } from "vitest";
import { createElement, type ReactNode } from "react";
import { QueryClient, QueryClientProvider } from "@tanstack/react-query";
import { renderHook, waitFor } from "@testing-library/react";

const { authedJson, authedRequest, listAllV1 } = vi.hoisted(() => ({
  authedJson: vi.fn(),
  authedRequest: vi.fn(),
  listAllV1: vi.fn(),
}));
vi.mock("../http", () => ({ authedJson, authedRequest, listAllV1 }));

import {
  ADMIN_CONSOLE_CLIENT_SLUG,
  getClient,
  useAuthMethods,
  useClient,
  useClients,
  useCreateClient,
  useCreateProvider,
  useDeleteClient,
  useDeleteProvider,
  useLinkProvider,
  useProvider,
  useProviderTemplates,
  useProviders,
  useRotateClientToken,
  useUnlinkProvider,
  useUpdateAuthMethod,
  useUpdateClient,
  useUpdateProvider,
} from "../auth-config";

beforeEach(() => {
  authedJson.mockReset();
  authedRequest.mockReset();
  listAllV1.mockReset();
  authedJson.mockResolvedValue({});
  authedRequest.mockResolvedValue(undefined);
});

function harness() {
  const client = new QueryClient({
    defaultOptions: { queries: { retry: false }, mutations: { retry: false } },
  });
  const wrapper = ({ children }: { children: ReactNode }) =>
    createElement(QueryClientProvider, { client }, children);
  return { client, wrapper };
}

async function query<T>(hook: () => { isSuccess: boolean; data: T | undefined }): Promise<T> {
  const { wrapper } = harness();
  const { result } = renderHook(hook, { wrapper });
  await waitFor(() => expect(result.current.isSuccess).toBe(true));
  return result.current.data as T;
}

function mutation<V, R>(hook: () => { mutateAsync: (v: V) => Promise<R> }) {
  const { wrapper } = harness();
  const { result } = renderHook(hook, { wrapper });
  return (vars: V) => result.current.mutateAsync(vars);
}

const legacyProvider = {
  id: "p1",
  slug: "google",
  name: "Google",
  authType: "oauth2_code",
  authorizeUrl: "https://accounts.example/authorize",
  tokenUrl: null,
  clientId: "cid",
  scopes: ["openid", "email"],
  identityMapping: {
    subjectField: "sub",
    emailField: "email",
    nameField: "name",
    avatarField: "picture",
    idTokenJwksUrl: "https://accounts.example/jwks",
    clientSecretJwt: { teamId: "T", keyId: "K", audience: "A" },
  },
};

const snakeProvider = {
  id: "p1",
  slug: "google",
  name: "Google",
  auth_type: "oauth2_code",
  authorize_url: "https://accounts.example/authorize",
  token_url: null,
  client_id: "cid",
  scopes: ["openid", "email"],
  identity_mapping: {
    subject_field: "sub",
    email_field: "email",
    name_field: "name",
    avatar_field: "picture",
    id_token_jwks_url: "https://accounts.example/jwks",
    client_secret_jwt: { team_id: "T", key_id: "K", audience: "A" },
  },
};

const legacyClient = {
  id: "c1",
  slug: "hub",
  name: "Hub",
  allowedReturnOrigins: ["https://hub.example"],
  originsManaged: false,
  defaultEcosystemId: "eco",
  isInternal: false,
  appTokenPrefix: "adh_",
};

const snakeClient = {
  id: "c1",
  slug: "hub",
  name: "Hub",
  allowed_return_origins: ["https://hub.example"],
  origins_managed: false,
  default_ecosystem_id: "eco",
  is_internal: false,
  app_token_prefix: "adh_",
};

describe("each admin call goes to its legacy route, with the legacy method", () => {
  it("GET /auth/methods, a bare array, not walked as a /v1 list", async () => {
    authedJson.mockResolvedValue([{ method: "password", enabled: true }]);
    const data = await query(() => useAuthMethods());
    expect(authedJson).toHaveBeenCalledWith("/api/auth/methods");
    expect(listAllV1).not.toHaveBeenCalled();
    expect(data).toEqual([{ method: "password", enabled: true }]);
  });

  it("PATCH /auth/methods/{method}", async () => {
    await mutation(() => useUpdateAuthMethod())({ method: "oauth-google", enabled: false });
    expect(authedJson).toHaveBeenCalledWith("/api/auth/methods/oauth-google", {
      method: "PATCH",
      body: JSON.stringify({ enabled: false }),
    });
  });

  it("GET /oauth/provider-templates, keeping the slugs and converting each template", async () => {
    authedJson.mockResolvedValue({
      templates: {
        google: {
          slug: "google",
          name: "Google",
          authType: "oidc_id_token",
          defaultScopes: ["openid"],
          identityMapping: {
            subjectField: "sub",
            emailField: "email",
            nameField: "name",
            avatarField: "picture",
          },
        },
      },
    });
    const data = await query(() => useProviderTemplates());
    expect(authedJson).toHaveBeenCalledWith("/api/oauth/provider-templates");
    expect(data).toEqual({
      templates: {
        google: {
          slug: "google",
          name: "Google",
          auth_type: "oidc_id_token",
          default_scopes: ["openid"],
          identity_mapping: {
            subject_field: "sub",
            email_field: "email",
            name_field: "name",
            avatar_field: "picture",
          },
        },
      },
    });
  });

  it("GET /oauth/providers, a bare array, in the snake_case shape", async () => {
    authedJson.mockResolvedValue([legacyProvider]);
    const data = await query(() => useProviders());
    expect(authedJson).toHaveBeenCalledWith("/api/oauth/providers");
    expect(listAllV1).not.toHaveBeenCalled();
    expect(data).toEqual([snakeProvider]);
  });

  it("GET /oauth/providers/{slug}", async () => {
    authedJson.mockResolvedValue(legacyProvider);
    const data = await query(() => useProvider("google"));
    expect(authedJson).toHaveBeenCalledWith("/api/oauth/providers/google");
    expect(data).toEqual(snakeProvider);
  });

  it("POST /oauth/providers, with a camelCase body", async () => {
    authedJson.mockResolvedValue(legacyProvider);
    const created = await mutation(() => useCreateProvider())({
      template_slug: "apple",
      slug: "apple",
      client_id: "cid",
      client_secret: "secret",
      identity_mapping: {
        subject_field: "sub",
        email_field: "email",
        name_field: "name",
        avatar_field: "picture",
        client_secret_jwt: { team_id: "T", key_id: "K", audience: "A" },
      },
    });
    expect(authedJson).toHaveBeenCalledWith("/api/oauth/providers", {
      method: "POST",
      body: JSON.stringify({
        templateSlug: "apple",
        slug: "apple",
        clientId: "cid",
        clientSecret: "secret",
        identityMapping: {
          subjectField: "sub",
          emailField: "email",
          nameField: "name",
          avatarField: "picture",
          clientSecretJwt: { teamId: "T", keyId: "K", audience: "A" },
        },
      }),
    });
    expect(created).toEqual(snakeProvider);
  });

  it("PATCH /oauth/providers/{slug}, the path from the original slug, the body camelCase", async () => {
    authedJson.mockResolvedValue(legacyProvider);
    await mutation(() => useUpdateProvider())({
      slug: "google",
      display_name: "Google Workspace",
      client_secret: "new",
    });
    expect(authedJson).toHaveBeenCalledWith("/api/oauth/providers/google", {
      method: "PATCH",
      body: JSON.stringify({ displayName: "Google Workspace", clientSecret: "new" }),
    });
  });

  it("DELETE /oauth/providers/{slug}", async () => {
    await mutation(() => useDeleteProvider())("google");
    expect(authedRequest).toHaveBeenCalledWith("/api/oauth/providers/google", {
      method: "DELETE",
    });
  });

  it("GET /oauth/clients, a bare array, in the snake_case shape", async () => {
    authedJson.mockResolvedValue([legacyClient]);
    const data = await query(() => useClients());
    expect(authedJson).toHaveBeenCalledWith("/api/oauth/clients");
    expect(listAllV1).not.toHaveBeenCalled();
    expect(data).toEqual([snakeClient]);
  });

  it("GET /oauth/clients/{slug}, through the hook and getClient", async () => {
    const legacy = {
      client: legacyClient,
      providers: [{ id: "p1", slug: "google", name: "Google", authType: "oauth2_code" }],
    };
    const snake = {
      client: snakeClient,
      providers: [{ id: "p1", slug: "google", name: "Google", auth_type: "oauth2_code" }],
    };
    authedJson.mockResolvedValue(legacy);
    expect(await query(() => useClient("hub"))).toEqual(snake);
    expect(authedJson).toHaveBeenLastCalledWith("/api/oauth/clients/hub");
    expect(await getClient(ADMIN_CONSOLE_CLIENT_SLUG)).toEqual(snake);
    expect(authedJson).toHaveBeenLastCalledWith(`/api/oauth/clients/${ADMIN_CONSOLE_CLIENT_SLUG}`);
  });

  it("POST /oauth/clients, with a camelCase body, the app token back in snake_case", async () => {
    authedJson.mockResolvedValue({ client: legacyClient, appToken: "adh_secret" });
    const created = await mutation(() => useCreateClient())({
      slug: "hub",
      name: "Hub",
      allowed_return_origins: ["https://hub.example"],
      default_ecosystem_id: "hub",
    });
    expect(authedJson).toHaveBeenCalledWith("/api/oauth/clients", {
      method: "POST",
      body: JSON.stringify({
        slug: "hub",
        name: "Hub",
        allowedReturnOrigins: ["https://hub.example"],
        defaultEcosystemId: "hub",
      }),
    });
    expect(created).toEqual({ client: snakeClient, app_token: "adh_secret" });
  });

  it("PATCH /oauth/clients/{slug}, a partial camelCase body", async () => {
    authedJson.mockResolvedValue(legacyClient);
    const updated = await mutation(() => useUpdateClient())({
      slug: "hub",
      name: "Hub Two",
      allowed_return_origins: ["https://two.example"],
    });
    expect(authedJson).toHaveBeenCalledWith("/api/oauth/clients/hub", {
      method: "PATCH",
      body: JSON.stringify({ name: "Hub Two", allowedReturnOrigins: ["https://two.example"] }),
    });
    expect(updated).toEqual(snakeClient);
  });

  it("DELETE /oauth/clients/{slug}", async () => {
    await mutation(() => useDeleteClient())("hub");
    expect(authedRequest).toHaveBeenCalledWith("/api/oauth/clients/hub", { method: "DELETE" });
  });

  it("PUT /oauth/clients/{slug}/providers/{providerSlug}", async () => {
    authedJson.mockResolvedValue({ clientSlug: "hub", providerSlug: "google", hasOverrides: true });
    const linked = await mutation(() => useLinkProvider())({
      clientSlug: "hub",
      providerSlug: "google",
      clientIdOverride: "cid2",
      clientSecretOverride: "sec2",
    });
    expect(authedJson).toHaveBeenCalledWith("/api/oauth/clients/hub/providers/google", {
      method: "PUT",
      body: JSON.stringify({ clientIdOverride: "cid2", clientSecretOverride: "sec2" }),
    });
    expect(linked).toEqual({ client_slug: "hub", provider_slug: "google", has_overrides: true });
  });

  it("DELETE /oauth/clients/{slug}/providers/{providerSlug}", async () => {
    await mutation(() => useUnlinkProvider())({ clientSlug: "hub", providerSlug: "google" });
    expect(authedRequest).toHaveBeenCalledWith("/api/oauth/clients/hub/providers/google", {
      method: "DELETE",
    });
  });

  it("POST /oauth/clients/{slug}/rotate-token", async () => {
    authedJson.mockResolvedValue({ appToken: "adh_new", appTokenPrefix: "adh_" });
    const rotated = await mutation(() => useRotateClientToken())("hub");
    expect(authedJson).toHaveBeenCalledWith("/api/oauth/clients/hub/rotate-token", {
      method: "POST",
    });
    expect(rotated).toEqual({ app_token: "adh_new", app_token_prefix: "adh_" });
  });
});
