# Status server: the sliding session

Date: 2026-12-27 · Contract: `sign-in-sticks` · Derives from: `0f545e8a..72c1f292`,
`72c1f292..91016856c` and `91016856c..c6475021` (48 commits; recipe commits precede the code that
implements them). Changed code: `packages/web/packages/status-server/src/` (`auth/cookie.ts`,
`auth/session.ts`, `auth/port.ts`, `auth/default-adapter.ts`, `libsql/stores/auth-store.ts`,
`storage/ports.ts`, `middleware/auth.ts`, `routes/auth.ts`, `routes/stream.ts`, `mcp/route.ts`) and
its tests (`session-cookie`, `session-renewal-due`, `session-renewal.int`). Status-server went
0.1.0 to 0.1.3.

**The behaviour is specified in the cookbook, not here**: see
[`cookbook/status/service/auth.md`](../../cookbook/status/service/auth.md) (and its `auth/` directory,
including `behavioral-requirements.md`, `privacy.md`, `compliance.md` and the conformance vectors) and
the middleware, routes and mcp recipes. In short: a signed-in session with under 15 days left is
renewed; `status_auth` is re-set on every signed-in use with Max-Age equal to the remaining lifetime,
and exactly 2592000 after a renewal; concurrent renewals report the stored expiry; responses carrying
the re-set cookie are made `Cache-Control: private`; `requireAuth`'s cookie config is optional and
defaults to `cookieSecure: true`. This doc records only why the code is shaped as it is.

## Decisions

- **The renewal rule has one home**: `resolveUserSession` (`src/auth/session.ts`), called by both the
  default `AuthGate` and `GET /auth/me`. `/auth/me` renews only admin/viewer sessions, matching the
  gate; a pending user's session is returned but not renewed.
- **The store does the due check in SQL.** `renewSession` is one conditional `UPDATE` whose `WHERE`
  carries the due check, so concurrent requests renew once and a not-due session is never written. It
  returns `{ expiresAt, renewed } | null`, read back through `RETURNING` (the column keeps whole
  seconds): the stored expiry whoever wrote it, `renewed` true only for the writer. A session gone
  between resolve and renewal resolves to not signed in.
- **Cookie lifetime and server lifetime share one constant.** `SESSION_TTL_MS` and
  `SESSION_RENEW_BELOW_MS` live in `storage/ports.ts`; `cookie.ts` derives Max-Age from them. The one
  cookie writer is `setSessionCookie`, reached through `resetSessionCookie`, so attributes are written
  once.
- **Cookie on every signed-in use (the owner's Q1 amend).** `AuthResolution.session { token,
  expiresAt, renewed? }` is reported on every use instead of only on renewal, so an in-use session's
  cookie keeps matching the server expiry. `/live/stream` returns through `c.body` and `/mcp` copies
  Hono's prepared `Set-Cookie` onto its raw Node response, so the cookie reaches every route.
  `renewed` is optional and absent for a host's own `AuthGate`, so hosts are unaffected.
- **`requireAuth`'s config stays optional.** It was made required in review and reverted when the
  judge showed that broke `auth-gate.test.ts` (which must pass unchanged) and every host's one-argument
  `requireAuth(gate)`. The default is the safe `cookieSecure: true` (`createApp` always passes its
  config); nothing throws at runtime.
- **A response carrying the re-set cookie is never shared-cacheable.** The rule lives in
  `privateCacheControl` (`auth/cookie.ts`): `requireAuth` applies it after `next()` as the choke point,
  `GET /auth/me` answers private itself, and `/mcp` wraps `outgoing.writeHead` because the transport
  writes its own `Cache-Control` after `requireAuth`'s code has run. A `public` value becomes
  `private` (max-age kept), a response with none gets `private`, and a value already `private` or
  `no-store` is kept, and a field-qualified `private="x"` does not count as private. Chosen over
  editing each route so a CDN can never replay a session token and future routes are covered.

## Testing notes

- Unit suites test behaviour, never recipe prose or source text; the early recipe-prose and
  source-scan checks were deleted as acceptance checks that belong to the judge.
- `session-renewal.int.test.ts` was rewritten for the amended rule; `auth.int.test.ts` passes
  `testConfig()` to `requireAuth` as `createApp` does.
- `test/auth-gate.test.ts` is unchanged from `0f545e8a`.
- Integration tests that boot the worker load `dist/`, so `deploy-platform` and `status-server` must
  be built in a fresh worktree first.
- Final run: `pnpm run test` 100 files, 1701 passed, 1 skipped (pre-existing); `pnpm run test:int` 52
  files, 452 passed. `cookbook-project check` fails only on two stale compiled docs under
  `cookbook/workspace/browser`, untouched here and failing on main too.

## Consumers

Watchdog advanced its `external/adhsdk` pointer to `91016856c` for this; see its
`docs/designs/2026-12-27-sign-in-pages-never-remembered.md`.
