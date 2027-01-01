
| Version | Date | Author | Summary |
|---------|------|--------|---------|
| 1.3.0 | 2026-12-31 | Mike Fullerton | A credential relayed without its login reports the expiry it was pushed with; its state stays unknown, so it is never refreshed |
| 1.2.1 | 2027-01-01 | Mike Fullerton | Compliance cites guideline rules in place of the retired compliance checks |
| 1.2.0 | 2026-12-07 | Mike Fullerton | ClaudeTokenRefresher and AccountFingerprints move to the foundation framework; defaultPath stays in Core |
| 1.1.2 | 2026-11-22 | Mike Fullerton | rotate-every-copy: a copy of a refreshed login judged usable by its own margin also gets the rotation |
| 1.1.1 | 2026-11-21 | Mike Fullerton | Resolved duplicate-login-in-one-round (new refresh-once-per-token: one refresh per distinct refresh token per round, shared by every copy) and publish-permissions-failure (0600 is set on a temporary file before it replaces the old one, and a failure throws and publishes nothing); added vectors 057 to 062. |
| 1.1.0 | 2026-11-21 | Mike Fullerton | Covers ClaudeTokenRefresher and AccountFingerprints alongside the evaluator; drops the authored Reference Implementations section |
| 1.0.0 | 2026-11-21 | Mike Fullerton | Initial creation |
