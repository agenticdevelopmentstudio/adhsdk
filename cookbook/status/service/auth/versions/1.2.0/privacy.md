
- **Data collected**: a GitHub profile's `id`, `email`, and display name
  (`name`/`login`) during OAuth login (`github.ts`); a plaintext password
  for the duration of one `hashPassword`/`verifyPassword` call
  (`password.ts`); an opaque session token and an opaque `sts_` API bearer
  token, read but never decoded (`cookie.ts`, `default-adapter.ts`).
- **Storage**: none of these five files writes to persistent storage
  directly — they call the `AuthStore`/`TokenStore` ports
  (`createUser`, `attachGithubId`, `createSession`, `validateApiToken`),
  whose implementation (hashing, table layout) is external and not
  specified here. `toAuthUser`, the port's own projection (external to
  these files), drops the password hash before a `UserRecord` is exposed as
  an `AuthUser`.
- **Transmission**: the session and OAuth-state cookies are `httpOnly`
  always, and carry `Secure` whenever `config.cookieSecure` is true; a host
  opts out only for local/e2e http, per `cookie.ts`'s documented
  `COOKIE_INSECURE` escape hatch (read by the external env adapter, not
  these files). GitHub API calls in `github.ts` are made to hardcoded
  `https://` origins.
- **Retention**: the session is a sliding 30-day session. The
  session cookie is set with a 30-day `maxAge` (2,592,000 seconds,
  `SESSION_TTL_MS` in seconds) at sign-in, and a signed-in session used
  with under 15 days left is renewed: its server-side `expires_at` moves
  to 30 days from that use, the token unchanged. Every signed-in use
  re-sets the cookie with `maxAge` equal to the session's remaining
  server lifetime (the full 30 days right after a renewal), so the
  browser's cookie tracks the server's expiry. A session unused for 30
  days expires.
  The OAuth-state cookie has a fixed 600-second `maxAge`. Neither
  lifetime has a configurable override. Server-side session/token expiry and revocation
  (`revokeSession`, `revokeApiToken`) are the `Storage` ports' job, called
  from outside these five files.

