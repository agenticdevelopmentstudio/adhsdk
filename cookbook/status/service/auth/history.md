
| Version | Date | Author | Summary |
|---------|------|--------|---------|
| 1.2.3 | 2027-01-01 | Mike Fullerton | Compliance cites guideline rules in place of the retired compliance checks |
| 1.2.2 | 2026-12-27 | Mike Fullerton | A renewal's cookie Max-Age is exactly 2592000, carried by the session use's renewed flag (resetSessionCookie), never recomputed from the whole-second stored expiry; the cookie matches the server session to within a second; a renewal lost to a concurrent request reports the stored expiry the winner wrote (renewSession reads it back), so both cookies are within a second of 2592000 (vector auth-050) |
| 1.2.1 | 2026-12-27 | Mike Fullerton | The gate's text names what it calls since the sliding session: session-role-gate and session-token-opaque go through resolveUserSession (resolveLiveSession, renewSession) and the resolution carries session; the Error states name resolveLiveSession and add a rejected renewSession, which rejects the request as a rejected resolveLiveSession does |
| 1.2.0 | 2026-12-27 | Mike Fullerton | Every signed-in session use re-sets the status_auth cookie with Max-Age equal to the session's remaining server lifetime (2592000 right after a renewal); the table write stays throttled to under 15 days left |
| 1.1.0 | 2026-12-27 | Mike Fullerton | Sliding session: a signed-in use with under 15 days left renews expires_at to 30 days and re-sets the status_auth cookie through setSessionCookie, token unchanged |
| 1.0.3 | 2026-10-04 | Mike Fullerton | Inverted prohibitions (none/neither/no X MUST) restated as MUST NOT. |
| 1.0.2 | 2026-09-27 | Mike Fullerton | Moved into the concept grouping. |
| 1.0.1 | 2026-09-25 | Mike Fullerton | Moved into the library cookbook; added Reference Implementations. |
| 1.0.0 | 2026-09-24 | Mike Fullerton | Initial creation |
