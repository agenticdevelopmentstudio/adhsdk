
| Version | Date | Author | Summary |
|---------|------|--------|---------|
| 1.2.2 | 2027-01-01 | Mike Fullerton | Compliance cites guideline rules in place of the retired compliance checks |
| 1.2.1 | 2026-12-27 | Mike Fullerton | A Cache-Control the transport writes itself in writeHead goes through privateCacheControl too: the event stream's no-cache, no-transform is sent as no-cache, no-transform, private |
| 1.2.0 | 2026-12-27 | Mike Fullerton | /mcp, when it forwards the prepared Set-Cookie, also sets the raw response's Cache-Control through privateCacheControl, so a response carrying the session cookie is never shared-cacheable |
| 1.1.0 | 2026-12-27 | Mike Fullerton | /mcp forwards the Set-Cookie headers the Hono context prepared (the status_auth cookie re-set on every signed-in session use) onto the raw Node response |
| 1.0.2 | 2026-09-27 | Mike Fullerton | Moved into the concept grouping. |
| 1.0.1 | 2026-09-25 | Mike Fullerton | Moved into the library cookbook; added Reference Implementations. |
| 1.0.0 | 2026-09-24 | Mike Fullerton | Initial creation |
