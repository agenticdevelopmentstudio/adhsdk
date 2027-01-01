
| Version | Date | Author | Summary |
|---------|------|--------|---------|
| 2.1.0 | 2026-12-31 | Mike Fullerton | ClaudeCredentialDTO carries expiresAt, the expiry of a login relayed without its refresh token; probeOnly keeps it |
| 2.0.1 | 2027-01-01 | Mike Fullerton | Compliance cites guideline rules in place of the retired compliance checks |
| 2.0.0 | 2026-12-30 | Mike Fullerton | Account quota readings carry each window's burn rate, from the shared function; probing has two callers, the daemon and claude-accounts, over one shared request |
| 1.0.2 | 2026-12-07 | Mike Fullerton | AccountQuotaReadingDTO is declared in the foundation framework; Sessions aliases it |
| 1.0.1 | 2026-11-21 | Mike Fullerton | Resolved reading-pct-non-finite: a NaN, infinite or overflowing utilization is nil and no reading, and the memberwise init drops non-finite percentages; input-sanitization passes; added vectors 029 to 032. |
