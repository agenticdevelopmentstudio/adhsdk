"use client";

// The authentication settings: OAuth providers, OAuth clients (entry points) and the global
// sign-in method switches. Every call here is an admin route, so each one goes to its legacy
// route in the tracked admin document (`/api/oauth/...`, `/api/auth/methods...`), typed by
// `AdminSuccessBody` / `AdminRequestBody` over that document.
//
// The legacy routes speak camelCase and answer bare arrays; the types this module exports are
// the snake_case shapes the panes have always read. Each exported type is derived from the admin
// document through `Snakeify`, so a backend change to a route still fails this file's tsc, and
// each call converts at the boundary: request bodies with `camelKeys`, responses with
// `snakeKeys`.

import { useQuery, useMutation, useQueryClient } from "@tanstack/react-query";
import { ADMIN_CONSOLE_CLIENT_SLUG } from "./client-slug";
import { authedJson, authedRequest } from "./http";
import type { AdminRequestBody, AdminSuccessBody } from "./types";

// ── The two sides of Authentication ──────────────────────────────────────

/** Which half of the authentication settings a pane holds: `console` is the admin console's own
 *  entry point and the sign-in methods enabled for it (Admin Configuration); `hub` is every other
 *  entry point and the identity providers (Hub Configuration). */
export type AuthSide = "console" | "hub";

// The console's own client slug has its one home in ./client-slug, a module that imports nothing
// and is published as this package's `./client-slug` subpath, so a caller that needs only the
// slug takes nothing else with it. adh-admin's ./topics entry does not re-export it. It is
// re-exported here for this module's readers.
export { ADMIN_CONSOLE_CLIENT_SLUG };

// ── camelCase ⇄ snake_case at the boundary ───────────────────────────────

/** `idTokenJwksUrl` → `id_token_jwks_url`. */
type CamelToSnake<S extends string> = S extends `${infer C}${infer Rest}`
  ? `${C extends Lowercase<C> ? C : `_${Lowercase<C>}`}${CamelToSnake<Rest>}`
  : S;

/** `id_token_jwks_url` → `idTokenJwksUrl`. */
type SnakeToCamel<S extends string> = S extends `${infer Head}_${infer Rest}`
  ? `${Head}${Capitalize<SnakeToCamel<Rest>>}`
  : S;

/** Every object key, at every depth, in snake_case (optional and nullable fields kept). */
type Snakeify<T> = T extends readonly (infer U)[]
  ? Snakeify<U>[]
  : T extends object
    ? { [K in keyof T as K extends string ? CamelToSnake<K> : K]: Snakeify<T[K]> }
    : T;

/** Every object key, at every depth, in camelCase (optional and nullable fields kept). */
type Camelize<T> = T extends readonly (infer U)[]
  ? Camelize<U>[]
  : T extends object
    ? { [K in keyof T as K extends string ? SnakeToCamel<K> : K]: Camelize<T[K]> }
    : T;

function isPlainObject(value: unknown): value is Record<string, unknown> {
  return typeof value === "object" && value !== null && !Array.isArray(value);
}

/** A legacy (camelCase) response, with every key at every depth in snake_case. Keys only:
 *  string values such as `oauth2_code` are left alone. */
export function snakeKeys<T>(value: T): Snakeify<T> {
  if (Array.isArray(value)) return value.map((v) => snakeKeys(v)) as Snakeify<T>;
  if (!isPlainObject(value)) return value as Snakeify<T>;
  return Object.fromEntries(
    Object.entries(value).map(([k, v]) => [
      k.replace(/[A-Z]/g, (c) => `_${c.toLowerCase()}`),
      snakeKeys(v),
    ]),
  ) as Snakeify<T>;
}

/** A snake_case input, with every key at every depth in camelCase for a legacy request body. A
 *  key already in camelCase passes through unchanged. */
function camelKeys<T>(value: T): Camelize<T> {
  if (Array.isArray(value)) return value.map((v) => camelKeys(v)) as Camelize<T>;
  if (!isPlainObject(value)) return value as Camelize<T>;
  return Object.fromEntries(
    Object.entries(value).map(([k, v]) => [
      k.replace(/_([a-z0-9])/g, (_, c: string) => c.toUpperCase()),
      camelKeys(v),
    ]),
  ) as Camelize<T>;
}

// ── Providers ────────────────────────────────────────────────────────────

// Responses (the serializers in the backend's oauth/repo.ts) and the create/update request
// bodies (the zod schemas in oauthAdmin.ts), all from the admin document, so a backend change to
// either side fails this file's tsc instead of at runtime.
export type OAuthProvider = Snakeify<AdminSuccessBody<"/oauth/providers", "get">[number]>;
// The legacy route answers `{ templates: { [slug]: template } }`; the slugs are data, not field
// names, so only each template is converted.
export type ProviderTemplate = Snakeify<
  AdminSuccessBody<"/oauth/provider-templates", "get">["templates"][string]
>;
export type CreateProviderInput = Snakeify<AdminRequestBody<"/oauth/providers", "post">>;
export type UpdateProviderInput = Snakeify<AdminRequestBody<"/oauth/providers/{slug}", "patch">>;

export function useProviderTemplates() {
  return useQuery({
    queryKey: ["admin", "oauth", "provider-templates"],
    queryFn: async (): Promise<{ templates: Record<string, ProviderTemplate> }> => {
      const { templates } = await authedJson<
        AdminSuccessBody<"/oauth/provider-templates", "get">
      >("/api/oauth/provider-templates");
      return {
        templates: Object.fromEntries(
          Object.entries(templates).map(([slug, template]) => [slug, snakeKeys(template)]),
        ),
      };
    },
  });
}

// The legacy list takes no paging parameters and answers every provider as a bare array.
export function useProviders() {
  return useQuery({
    queryKey: ["admin", "oauth", "providers"],
    queryFn: async (): Promise<OAuthProvider[]> =>
      snakeKeys(
        await authedJson<AdminSuccessBody<"/oauth/providers", "get">>("/api/oauth/providers"),
      ),
  });
}

export function useProvider(slug: string) {
  return useQuery({
    queryKey: ["admin", "oauth", "providers", slug],
    queryFn: async (): Promise<OAuthProvider> =>
      snakeKeys(
        await authedJson<AdminSuccessBody<"/oauth/providers/{slug}", "get">>(
          `/api/oauth/providers/${slug}`,
        ),
      ),
    enabled: !!slug,
  });
}

export function useCreateProvider() {
  const qc = useQueryClient();
  return useMutation({
    mutationFn: async (input: CreateProviderInput): Promise<OAuthProvider> => {
      const body: AdminRequestBody<"/oauth/providers", "post"> = camelKeys(input);
      return snakeKeys(
        await authedJson<AdminSuccessBody<"/oauth/providers", "post", 201>>(
          "/api/oauth/providers",
          { method: "POST", body: JSON.stringify(body) },
        ),
      );
    },
    onSuccess: () =>
      qc.invalidateQueries({ queryKey: ["admin", "oauth", "providers"] }),
  });
}

export function useUpdateProvider() {
  const qc = useQueryClient();
  return useMutation({
    mutationFn: async ({
      slug,
      ...input
    }: UpdateProviderInput & { slug: string }): Promise<OAuthProvider> => {
      const body: AdminRequestBody<"/oauth/providers/{slug}", "patch"> = camelKeys(input);
      return snakeKeys(
        await authedJson<AdminSuccessBody<"/oauth/providers/{slug}", "patch">>(
          `/api/oauth/providers/${slug}`,
          { method: "PATCH", body: JSON.stringify(body) },
        ),
      );
    },
    onSuccess: () =>
      qc.invalidateQueries({ queryKey: ["admin", "oauth", "providers"] }),
  });
}

export function useDeleteProvider() {
  const qc = useQueryClient();
  return useMutation({
    mutationFn: (slug: string) =>
      authedRequest(`/api/oauth/providers/${slug}`, { method: "DELETE" }),
    onSuccess: () =>
      qc.invalidateQueries({ queryKey: ["admin", "oauth", "providers"] }),
  });
}

// ── Clients ──────────────────────────────────────────────────────────────

// Responses and requests from the admin document; the request types force the field names.
export type OAuthClient = Snakeify<AdminSuccessBody<"/oauth/clients", "get">[number]>;
export type ClientShowResponse = Snakeify<AdminSuccessBody<"/oauth/clients/{slug}", "get">>;
export type ClientLinkedProvider = ClientShowResponse["providers"][number];
export type CreateClientInput = Snakeify<AdminRequestBody<"/oauth/clients", "post">>;
export type CreateClientResponse = Snakeify<AdminSuccessBody<"/oauth/clients", "post", 201>>;
export type UpdateClientInput = Partial<
  Snakeify<AdminRequestBody<"/oauth/clients/{slug}", "patch">>
>;

export interface LinkProviderInput {
  clientIdOverride?: string;
  clientSecretOverride?: string;
}

export type LinkProviderResponse = Snakeify<
  AdminSuccessBody<"/oauth/clients/{slug}/providers/{providerSlug}", "put">
>;
export type RotateAppTokenResponse = Snakeify<
  AdminSuccessBody<"/oauth/clients/{slug}/rotate-token", "post">
>;

/** One client with the providers linked to it, by its slug. */
export async function getClient(slug: string): Promise<ClientShowResponse> {
  return snakeKeys(
    await authedJson<AdminSuccessBody<"/oauth/clients/{slug}", "get">>(
      `/api/oauth/clients/${slug}`,
    ),
  );
}

// The legacy list takes no paging parameters and answers every client as a bare array.
export function useClients() {
  return useQuery({
    queryKey: ["admin", "oauth", "clients"],
    queryFn: async (): Promise<OAuthClient[]> =>
      snakeKeys(
        await authedJson<AdminSuccessBody<"/oauth/clients", "get">>("/api/oauth/clients"),
      ),
  });
}

export function useClient(slug: string) {
  return useQuery({
    queryKey: ["admin", "oauth", "clients", slug],
    queryFn: () => getClient(slug),
    enabled: !!slug,
  });
}

export function useCreateClient() {
  const qc = useQueryClient();
  return useMutation({
    mutationFn: async (input: CreateClientInput): Promise<CreateClientResponse> => {
      const body: AdminRequestBody<"/oauth/clients", "post"> = camelKeys(input);
      return snakeKeys(
        await authedJson<AdminSuccessBody<"/oauth/clients", "post", 201>>(
          "/api/oauth/clients",
          { method: "POST", body: JSON.stringify(body) },
        ),
      );
    },
    onSuccess: () =>
      qc.invalidateQueries({ queryKey: ["admin", "oauth", "clients"] }),
  });
}

export function useUpdateClient() {
  const qc = useQueryClient();
  return useMutation({
    mutationFn: async ({
      slug,
      ...input
    }: UpdateClientInput & { slug: string }): Promise<OAuthClient> => {
      // A partial update: the pane sends only the fields that changed.
      const body: Partial<AdminRequestBody<"/oauth/clients/{slug}", "patch">> =
        camelKeys(input);
      return snakeKeys(
        await authedJson<AdminSuccessBody<"/oauth/clients/{slug}", "patch">>(
          `/api/oauth/clients/${slug}`,
          { method: "PATCH", body: JSON.stringify(body) },
        ),
      );
    },
    onSuccess: () =>
      qc.invalidateQueries({ queryKey: ["admin", "oauth", "clients"] }),
  });
}

export function useDeleteClient() {
  const qc = useQueryClient();
  return useMutation({
    mutationFn: (slug: string) =>
      authedRequest(`/api/oauth/clients/${slug}`, { method: "DELETE" }),
    onSuccess: () =>
      qc.invalidateQueries({ queryKey: ["admin", "oauth", "clients"] }),
  });
}

export function useLinkProvider() {
  const qc = useQueryClient();
  return useMutation({
    mutationFn: async ({
      clientSlug,
      providerSlug,
      ...input
    }: LinkProviderInput & {
      clientSlug: string;
      providerSlug: string;
    }): Promise<LinkProviderResponse> => {
      const body: AdminRequestBody<"/oauth/clients/{slug}/providers/{providerSlug}", "put"> = {
        clientIdOverride: input.clientIdOverride,
        clientSecretOverride: input.clientSecretOverride,
      };
      return snakeKeys(
        await authedJson<
          AdminSuccessBody<"/oauth/clients/{slug}/providers/{providerSlug}", "put">
        >(`/api/oauth/clients/${clientSlug}/providers/${providerSlug}`, {
          method: "PUT",
          body: JSON.stringify(body),
        }),
      );
    },
    onSuccess: (_, vars) =>
      qc.invalidateQueries({
        queryKey: ["admin", "oauth", "clients", vars.clientSlug],
      }),
  });
}

export function useUnlinkProvider() {
  const qc = useQueryClient();
  return useMutation({
    mutationFn: ({
      clientSlug,
      providerSlug,
    }: {
      clientSlug: string;
      providerSlug: string;
    }) =>
      authedRequest(`/api/oauth/clients/${clientSlug}/providers/${providerSlug}`, {
        method: "DELETE",
      }),
    onSuccess: (_, vars) =>
      qc.invalidateQueries({
        queryKey: ["admin", "oauth", "clients", vars.clientSlug],
      }),
  });
}

export function useRotateClientToken() {
  const qc = useQueryClient();
  return useMutation({
    mutationFn: async (slug: string): Promise<RotateAppTokenResponse> =>
      snakeKeys(
        await authedJson<AdminSuccessBody<"/oauth/clients/{slug}/rotate-token", "post">>(
          `/api/oauth/clients/${slug}/rotate-token`,
          { method: "POST" },
        ),
      ),
    onSuccess: () =>
      qc.invalidateQueries({ queryKey: ["admin", "oauth", "clients"] }),
  });
}

// ── Auth Methods ─────────────────────────────────────────────────────────

// A row of GET /auth/methods ({ method, enabled }); its fields need no conversion.
export type AuthMethod = AdminSuccessBody<"/auth/methods", "get">[number];

// The legacy list takes no paging parameters and answers every method as a bare array.
export function useAuthMethods() {
  return useQuery({
    queryKey: ["admin", "auth-methods"],
    queryFn: () => authedJson<AdminSuccessBody<"/auth/methods", "get">>("/api/auth/methods"),
  });
}

export function useUpdateAuthMethod() {
  const qc = useQueryClient();
  return useMutation({
    mutationFn: ({ method, enabled }: AuthMethod) => {
      const body: AdminRequestBody<"/auth/methods/{method}", "patch"> = { enabled };
      return authedJson<AdminSuccessBody<"/auth/methods/{method}", "patch">>(
        `/api/auth/methods/${method}`,
        { method: "PATCH", body: JSON.stringify(body) },
      );
    },
    onSuccess: () =>
      qc.invalidateQueries({ queryKey: ["admin", "auth-methods"] }),
  });
}
