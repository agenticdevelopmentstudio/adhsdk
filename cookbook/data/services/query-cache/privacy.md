
- **Data collected**: This component collects no new personal data. It
  reads the already-stored access token's subject claim, via reading the
  token's subject claim (documented by [adhsdk.ingredient.data.services.auth.auth-client](cookbook:3ea9329e-5acc-4c43-b5ce-bb8c50570104)),
  solely to compare it against the previously seen value; it never displays,
  re-derives, or persists that claim itself.
- **Storage**: The last-seen subject lives in an in-memory, module-scope
  variable — never written to a persistent or session-scoped client-side
  store, or a cookie, and gone the moment the page/module is reloaded. The
  cache entries under the long-retention key prefixes this client governs live
  only in the in-memory query cache.
- **Transmission**: This component makes no network call of its own.
- **Retention**: The last-seen subject persists only for the life of the
  browser tab holding the module; the entire query cache it guards is
  discarded outright the instant the signed-in principal changes — the
  mechanism that keeps a second principal on a shared machine from ever
  reading rows cached under the first.

- **Persistence (opt-in)**: when a host turns it on, an allowlisted slice of the
  cache is written to the device's IndexedDB, one entry per signed-in subject,
  for at most 24 hours. Secrets, tokens, credentials, operator and support
  data, the account's own security records, and other people's personal data
  (an ecosystem's customers, email lists, billing, registry submissions) are
  never written. A change of user deletes the previous user's entry; sign-out
  deletes every entry. That deletion is best-effort (a sign-out that leaves the
  page can abort it), so every configured load of the origin also sweeps the
  store, deleting every entry but the signed-in user's.
