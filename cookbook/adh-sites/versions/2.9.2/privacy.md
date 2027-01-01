
- **Data collected**: None. The feature collects no telemetry.
- **Storage**: Not applicable. It stores nothing; reads are held in the toolkit's react-query cache by `@adh-sdk/data/adh-sites`, keyed by tenant.
- **Transmission**: The feature itself makes no request; every read and write is a call of `@adh-sdk/data/adh-sites` against the backend's Sites routes, and a file's bytes go from the browser through the hub's `/api` proxy to the backend, which stores them, in one authenticated PUT; they are read back by file id from the hub's content route. The Access setting decides who may open a site: ecosystem members, anyone signed in, or anyone. A file uploaded to a public site can be shown to anyone who opens it. The visitor view reads the owner list, the owner's public profile and the site's visitor routes as the visitor; signed out, they carry no credential, and it shows the same not-available state for a private, inactive or missing site, so it never says which.
- **Retention**: Not applicable. Deleting a site removes its page, data, logs and files at the backend, and deleting a file removes that file; archived sites are deleted after the ecosystem's configured days.

