
| Version | Date | Author | Summary |
|---------|------|--------|---------|
| 1.1.2 | 2027-01-01 | Mike Fullerton | Compliance cites guideline rules in place of the retired compliance checks |
| 1.1.1 | 2026-12-27 | Mike Fullerton | renewSession returns { expiresAt, renewed } for a live session: the stored expires_at after the call, whether this call or a concurrent one wrote it; null only for a gone or expired session |
| 1.1.0 | 2026-12-27 | Mike Fullerton | Sliding session: a signed-in use with under 15 days left renews expires_at to 30 days and re-sets the status_auth cookie through setSessionCookie, token unchanged |
| 1.0.2 | 2026-09-27 | Mike Fullerton | Moved into the concept grouping. |
| 1.0.1 | 2026-09-25 | Mike Fullerton | Moved into the library cookbook; added Reference Implementations. |
| 1.0.0 | 2026-09-24 | Claude Haiku 4.5 | Initial creation from ports.ts |
