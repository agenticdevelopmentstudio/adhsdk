/**
 * `@adh-sdk/adh-admin-api`: the admin console's API client and its types.
 *
 * This entry holds the types generated from the tracked `openapi.admin.json` (see
 * AGENTS.md, "Generated files"); the client itself is published one subpath per module
 * (`./admin`, `./auth-config`, …), so each pane imports only the module it calls.
 */
export type { paths, components } from './schema'
export type { AdminPathParams, AdminRequestBody, AdminSuccessBody } from './types'
