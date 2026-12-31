
- **Data handled**: saved account names (emails), credential kinds and expiry times in tables; a saved account's bearer token, which `use`, `token` and a launch fetch; a setup token read by `save`; the machine-wide login's email.
- **Storage**: none by the command; a read token is held in memory only, and `readSecret` zeroes its buffer after use. Saved credentials live in the keychain behind the engine.
- **Transmission**: the command sends the request DTOs to its transport. In process, `usage` sends one probe per saved credential to the Anthropic API with that credential's token, and no output, error text or log holds a token. The token printed by `use` and `token` goes only to stdout, and only after a controlling terminal is confirmed (and, for `token`, after a typed `y`), because any process running as the user could otherwise collect every saved account's token. The machine-wide login's token is never handed out in-process.
- **Retention**: none beyond the process's lifetime; a launch replaces the process.

