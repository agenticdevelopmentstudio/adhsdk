# @adh-sdk/adh-admin-api

The admin console's API client: every call `@adh-sdk/adh-admin`'s panes make, and
the types those calls return. It is private to this repo and to the sites that link
it by path.

- Admin calls go to the legacy admin routes that adhbackend's `openapi.admin.json`
  describes, as `/api/<legacy path>` (a site's `/api` rewrite forwards them to the
  admin host). They are typed with `AdminSuccessBody`, `AdminRequestBody` and
  `AdminPathParams` (`src/types.ts`), over the `paths` generated from that document.
- Public reads stay on `/api/v1/...`, typed by `@adh-sdk/adh-api-types`.
- Each module is its own subpath in `package.json`'s `exports` (`./admin`,
  `./auth-config`, and so on). `src/http.ts` re-exports what the modules use from
  `@adh-sdk/auth/client` and is internal: it is not exported.
- `./client-slug` imports nothing, so adh-admin's light `./topics` entry can
  re-export the console's OAuth client slug without pulling in the client.
- Every call writes its full `/api/...` path, with `${...}` only for a path
  parameter, never a prefix constant: the routes gate
  (`src/__tests__/admin-routes.test.ts`) reads each literal and checks it against the
  two tracked documents.

## Generated files

- `openapi.admin.json` is an **input** and is committed. It is a byte-for-byte copy
  of adhbackend's `src/adh/openapi.admin.json`. To refresh it, run
  `pnpm openapi:dump` in adhbackend, copy its `src/adh/openapi.admin.json` over this
  file, and commit the copy. Never edit it by hand. `src/__tests__/admin-spec.test.ts`
  compares it with the backend's when `ADH_OPENAPI_ADMIN_SPEC` names that file, and
  its operations with the backend's manifest when `ADH_ADMIN_MANIFEST` names
  `src/adh/src/admin/manifest.json`.
- `src/schema.ts` is **generated** and gitignored. `pnpm run generate` writes it
  from `openapi.admin.json` with adh-api-types' `tools/gen_schema.py --out`, and
  `build`, `dev`, `lint` and `test` run `generate` first.
