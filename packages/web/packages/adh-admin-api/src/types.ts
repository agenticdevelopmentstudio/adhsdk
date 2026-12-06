/**
 * Body and parameter types for the admin API, keyed by legacy path + method, over the
 * `paths` generated from this package's tracked `openapi.admin.json`.
 *
 * They are built as adh-api-types' `SuccessBody` and `RequestBody` are, but over the admin
 * document, which describes the legacy admin routes (camelCase fields, no `/v1` prefix,
 * often a bare array where `/v1` had a list envelope). Naming a path or method the admin
 * document does not hold is a type error, so a backend change to an admin route stops the
 * client from type-checking once the tracked copy is refreshed.
 *
 *   AdminSuccessBody<'/auth/capabilities', 'get'>           // the 200 body
 *   AdminSuccessBody<'/oauth/clients', 'post', 201>         // a 201 create body
 *   AdminRequestBody<'/auth/methods/{method}', 'patch'>     // an update payload
 *   AdminPathParams<'/oauth/clients/{slug}', 'get'>         // { slug: string }
 */
import type { paths } from './schema'

/** Unwrap the `application/json` body out of an OpenAPI response or request object. */
type JsonBody<T> = T extends { content: { 'application/json': infer B } } ? B : never

/** The JSON body of a successful response for an admin operation (status defaults to 200). */
export type AdminSuccessBody<
  P extends keyof paths,
  M extends keyof paths[P],
  Status extends number = 200,
> = paths[P][M] extends { responses: Record<Status, infer R> } ? JsonBody<R> : never

/** The JSON request body for an admin operation. */
export type AdminRequestBody<P extends keyof paths, M extends keyof paths[P]> =
  paths[P][M] extends { requestBody?: infer R } ? JsonBody<NonNullable<R>> : never

/** The path parameters of an admin operation, by the names the legacy route gives them. */
export type AdminPathParams<P extends keyof paths, M extends keyof paths[P]> =
  paths[P][M] extends { parameters: { path: infer A } } ? A : never
