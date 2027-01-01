
| Version | Date | Author | Summary |
|---------|------|--------|---------|
| 1.4.3 | 2027-01-01 | Mike Fullerton | Compliance cites guideline rules in place of the retired compliance checks |
| 1.4.2 | 2026-12-27 | Mike Fullerton | Only an unqualified private (or no-store) counts as already private: a field-qualified private="..." keeps just the listed fields out of a shared cache (RFC 9111 §5.2.2.7), so it stays and an unqualified private is appended |
| 1.4.1 | 2026-12-27 | Mike Fullerton | privateCacheControl makes every value private unless it already holds the private or no-store directive (matched on the directive name, case-insensitively): public is removed and private appended, other directives kept (max-age=60 becomes max-age=60, private; no-cache, no-transform becomes no-cache, no-transform, private); a value without public, such as max-age or s-maxage, was still shared-cacheable |
| 1.4.0 | 2026-12-27 | Mike Fullerton | A response carrying the status_auth cookie requireAuth re-set is never shared-cacheable: after next(), a Cache-Control holding public has public replaced by private (other directives kept), none becomes private, any other value stands; privateCacheControl (auth/cookie.ts) holds the rule |
| 1.3.2 | 2026-12-27 | Mike Fullerton | requireAuth's cookie config is optional, defaulting to { cookieSecure: true }, so a one-argument requireAuth(gate) type-checks and re-sets a session's cookie with Secure; the sliding-session vectors take IDs 024-027, no longer reusing 010-013 |
| 1.3.1 | 2026-12-27 | Mike Fullerton | A renewal's cookie Max-Age is exactly 2592000, carried by the session use's renewed flag (resetSessionCookie), never recomputed from the whole-second stored expiry; the cookie matches the server session to within a second |
| 1.3.0 | 2026-12-27 | Mike Fullerton | Every route behind requireAuth, the SSE stream and /mcp included, carries the status_auth cookie requireAuth re-sets on every signed-in session use, renewed or not; requireAuth's cookie config is a required parameter, checked by the type checker, not at run time |
| 1.2.0 | 2026-12-27 | Mike Fullerton | Every signed-in session use re-sets the status_auth cookie with Max-Age equal to the session's remaining server lifetime (2592000 right after a renewal); the table write stays throttled to under 15 days left |
| 1.1.0 | 2026-12-27 | Mike Fullerton | Sliding session: a signed-in use with under 15 days left renews expires_at to 30 days and re-sets the status_auth cookie through setSessionCookie, token unchanged |
| 1.0.3 | 2026-10-04 | Mike Fullerton | Restored inverted prohibitions: a 'Neither … MUST' rule now reads 'MUST NOT'. |
| 1.0.2 | 2026-09-27 | Mike Fullerton | Moved into the concept grouping. |
| 1.0.1 | 2026-09-25 | Mike Fullerton | Moved into the library cookbook; added Reference Implementations. |
| 1.0.0 | 2026-09-24 | Mike Fullerton | Initial creation |
