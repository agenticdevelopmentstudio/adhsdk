
- **Data collected**: None. The feature collects no telemetry.
- **Storage**: Not applicable. It stores nothing; reads are held in the toolkit's react-query cache by `@adh-sdk/data/adh-sites`, keyed by tenant.
- **Transmission**: The feature itself makes no request; every read and write is a call of `@adh-sdk/data/adh-sites` against the backend's Sites routes, and a file's bytes go through the hub: one PUT to the site's upload route, and reads from its content route by file id. No response carries a storage link. The Access setting decides who may open a site: ecosystem members, anyone signed in, or anyone. A file uploaded to a public site can be shown to anyone who opens it. The visitor view reads the owner list, the owner's public profile and the site's visitor routes as the visitor; signed out, they carry no credential, and it shows the same not-available state for a private, inactive or missing site, so it never says which.
- **Retention**: Not applicable. Deleting a site removes its page, data, logs and files at the backend, and deleting a file removes that file; archived sites are deleted after the ecosystem's configured days.

