
- **Data collected**: None. The feature collects no telemetry.
- **Storage**: Not applicable. It stores nothing; reads are held in the toolkit's react-query cache by `@adh-sdk/data/adh-sites`, keyed by tenant.
- **Transmission**: The feature itself makes no request; every read and write is a call of `@adh-sdk/data/adh-sites` against the backend's Sites routes. The Access setting decides who may open a site: ecosystem members, anyone signed in, or anyone.
- **Retention**: Not applicable. Deleting a site removes its page, data, logs and files at the backend; archived sites are deleted after the ecosystem's configured days.

