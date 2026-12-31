
- **Data collected**: Saved credentials: access and refresh tokens, setup tokens, the account email and uuid, and the account block from `~/.claude.json`.
- **Storage**: In the vault (the keychain), the unattended mark included, in the record it belongs to; the engine keeps nothing beyond a call.
- **Transmission**: A refresh sends the refresh token to the token endpoint through the refresher, over the foundation framework's `ClaudeTokenRefresher`; nothing else leaves the Mac.
- **Retention**: A record lives until `forget` deletes it. `ClaudeAccountRecord` carries only the revealable token's length, never the secret.

