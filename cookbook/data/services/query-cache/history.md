
| Version | Date | Author | Summary |
|---------|------|--------|---------|
| 1.7.1 | 2027-01-01 | Mike Fullerton | Compliance cites guideline rules in place of the retired compliance checks |
| 1.7.0 | 2026-12-03 | Mike Fullerton | persistence-save-on-watch: when persistence starts watching a subject's cache after its restore, it saves the entry once if the cache already holds a persistable query, so a query that settled during the restore is not left unsaved (vector 027) |
| 1.6.0 | 2026-12-03 | Mike Fullerton | One query client per server render: the provider pins one client for the render (an enclosing provider's, else a new one), the consumer accessor reads it on the server only, and every render-time bind goes through the consumer accessor; the browser is unchanged; vectors 049-054. |
| 1.5.0 | 2026-12-03 | Mike Fullerton | The default staleness window is exported; prefix pins merge rather than replace; the pushed-staleness pin for the workspace change stream |
| 1.4.0 | 2026-12-03 | Mike Fullerton | Host-facing react-query re-exports, and opt-in IndexedDB persistence of an allowlisted slice of the cache |
| 1.3.0 | 2026-11-13 | Mike Fullerton | useBatchRun moves to @adh-sdk/data/query, shared by the admin console and the hub |
| 1.2.1 | 2026-10-04 | Mike Fullerton | Hub framing removed: vector ids take this spec's own name, and the ADH host's default names move to Platform Notes as the web implementation's shipped values. |
| 1.2.0 | 2026-10-04 | Mike Fullerton | Make the long-retention cache-key prefixes configuration instead of hard-coded ADH keys; drop ADH-specific references. |
| 1.1.0 | 2026-09-27 | Mike Fullerton | Platform-neutral description; platform specifics in Platform Notes; moved to data/services/. |
| 1.0.1 | 2026-09-25 | Mike Fullerton | Moved into the library cookbook; added Reference Implementations. |
| 1.0.0 | 2026-09-24 | Mike Fullerton | Initial recipe. |
