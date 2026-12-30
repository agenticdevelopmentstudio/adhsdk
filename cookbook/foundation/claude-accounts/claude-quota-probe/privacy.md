
- **Data collected**: per credential, the account name, its kind, quota percentages, reset times and statuses.
- **Storage**: a refreshed login's new pair, which the engine writes to that account's saved keychain record. The daemon caches its readings in memory; the standalone tool prints them and exits.
- **Transmission**: one request per credential to `api.anthropic.com`, carrying that credential's token in `Authorization` and nothing else about the account. The probe spends a very small amount of the account's quota. An expired saved login's refresh token goes to the token endpoint through the engine.
- **Secrets**: an access token is held only for the request it signs. It reaches no reading, error text or log line (`secret-error-text`, `secret-header-dropped`, `secret-log`). The live login's refresh token is never used.
- **Retention**: none beyond the saved record.

