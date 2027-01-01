
| Version | Date | Author | Summary |
|---------|------|--------|---------|
| 1.5.2 | 2027-01-01 | Mike Fullerton | Compliance cites guideline rules in place of the retired compliance checks |
| 1.5.1 | 2026-12-04 | Mike Fullerton | Feature flag keys renamed to <general>-<specific> (backend migration 0346) |
| 1.5.0 | 2026-12-03 | Mike Fullerton | Idle warmer: JobsPane's reads become one exported query definition each, and warmJobsFor(owner) warms them. |
| 1.4.2 | 2026-11-26 | Mike Fullerton | jobsProductAdminTopics hrefs under the console's /admin: /admin/jobs, /admin/jobs/templates |
| 1.4.1 | 2026-11-23 | Mike Fullerton | Accessibility: the notify boxes, the Offered-by boxes and the once-shown secret's confirm carry names that say what they do. |
| 1.4.0 | 2026-11-23 | Mike Fullerton | A template job's inputs and defaults come from its pinned-version read and are editable against that version; a step run shows the name its run froze, else Step N. |
| 1.3.0 | 2026-11-23 | Mike Fullerton | Review fixes: a template job's inputs and defaults come from the catalog only at its pinned version (job-inputs-pinned-version); notify shows the resolved value and saves only when changed; the job's runs and the status table hold every page in one query, and a failed Load more keeps the rows; a step run with no known name reads Step N with its id; defaults problems on publish are listed (vectors jobs-014 to jobs-018) |
| 1.2.0 | 2026-11-23 | Mike Fullerton | Package written: seven panes and the two topic sets; topics module is jobs-topics.ts; panes hand navigation to the host through callbacks (host-navigation replaces rail-host-dual-mode); compliance read against the code |
| 1.1.0 | 2026-11-23 | Mike Fullerton | Data client written: unversioned /api/jobs wire restated by hand (call C18), run stream reconnect and stop, mappers fill nullable bags |
| 1.0.0 | 2026-11-23 | Mike Fullerton | Initial creation: the Jobs package and its data client for phase 9, written before the code |
