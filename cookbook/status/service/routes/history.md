
| Version | Date | Author | Summary |
|---|---|---|---|
| 1.4.2 | 2027-01-01 | Mike Fullerton | Compliance cites guideline rules in place of the retired compliance checks |
| 1.4.1 | 2026-12-27 | Mike Fullerton | badge-caching and telemetry-db-backed-endpoints name the value requireAuth now leaves on a response that re-sets the cookie: max-age=..., private |
| 1.4.0 | 2026-12-27 | Mike Fullerton | GET /auth/me's response that re-sets the status_auth cookie carries Cache-Control private (privateCacheControl), never shared-cacheable; badge-caching and telemetry-db-backed-endpoints name the public Cache-Control the routes declare, which requireAuth turns private on a response that re-sets the cookie |
| 1.3.1 | 2026-12-27 | Mike Fullerton | A renewal's cookie Max-Age is exactly 2592000, carried by the session use's renewed flag (resetSessionCookie), never recomputed from the whole-second stored expiry; the cookie matches the server session to within a second |
| 1.3.0 | 2026-12-27 | Mike Fullerton | Every route behind requireAuth, the SSE stream and /mcp included, carries the status_auth cookie requireAuth re-sets on every signed-in session use, renewed or not |
| 1.2.0 | 2026-12-27 | Mike Fullerton | Every signed-in session use re-sets the status_auth cookie with Max-Age equal to the session's remaining server lifetime (2592000 right after a renewal); the table write stays throttled to under 15 days left |
| 1.1.0 | 2026-12-27 | Mike Fullerton | Sliding session: a signed-in use with under 15 days left renews expires_at to 30 days and re-sets the status_auth cookie through setSessionCookie, token unchanged |
| 1.0.3 | 2026-10-04 | Mike Fullerton | Inverted prohibitions (none/neither/no X MUST) restated as MUST NOT. |
| 1.0.2 | 2026-09-27 | Mike Fullerton | Moved into the concept grouping. |
| 1.0.1 | 2026-09-25 | Mike Fullerton | Moved into the library cookbook; added Reference Implementations. |
| 1.0.0 | 2026-09-24 | Mike Fullerton | Initial creation |
