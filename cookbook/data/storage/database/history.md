
| Version | Date | Author | Summary |
|---------|------|--------|---------|
| 1.11.0 | 2027-01-01 | Mike Fullerton | Opening a file that another connection has locked is tried again until the busy timeout has passed |
| 1.10.0 | 2026-12-31 | Mike Fullerton | A held login's expiry is the credential's own and is saved with it, so the router stops using an expired one relayed without its refresh token; whether a login was judged is read from its state, not from a missing expiry; a set that was not judged drops the earlier judgments |
| 1.9.1 | 2027-01-01 | Mike Fullerton | Compliance cites guideline rules in place of the retired compliance checks |
| 1.9.0 | 2026-12-30 | Mike Fullerton | The daemon's quota probe uses the shared probe request, reply reader and burn rate; its errors, network retry, user agent and last-good-reading rule are stated and stay its own |
| 1.8.0 | 2026-12-14 | Mike Fullerton | Application-suite phase 5: the Kitchen apps join the suite |
| 1.7.1 | 2026-12-09 | Mike Fullerton | AppStorageLocation.isTestHome tells the toolkit a copy runs under APP_TEST_HOME, so it writes none of the owner's defaults (Phase 10). |
| 1.7.0 | 2026-12-08 | Mike Fullerton | Notations store: one active per branch, archive, restore, delete archived only, changes |
| 1.6.0 | 2026-12-01 | Mike Fullerton | Read-only open: a `readOnly` flag opens every connection read-only, writes nothing at open, and both write operations raise the new read-only error; vectors sed-044 to sed-046 |
| 1.5.0 | 2026-11-24 | Mike Fullerton | Pipeline quarantine heal: the drainer requeues transient quarantine after a clean drain, at most once per 15 minutes |
| 1.4.0 | 2026-11-23 | Mike Fullerton | Project registry follower (keeps a local Projects.db in step with adhd's registry) moved in from the Kitchen. |
| 1.3.1 | 2026-11-23 | Mike Fullerton | billing-routes-since: GET /billing/entries reads a timestamp `since` as the earliest calendar day that instant falls on in any zone (UTC-12), not its text prefix, and its 400 names both accepted forms (review f8). |
| 1.3.0 | 2026-11-21 | Mike Fullerton | Account credential store, quota probe, account router and its routes (credential relay) moved into Database/Daemon. Billing routes (every stenographerd billing call) and activity routes with a work tracker's controls added for adhd. |
| 1.2.2 | 2026-11-19 | Mike Fullerton | Name the CLI sentinel without the host's name |
| 1.2.1 | 2026-11-18 | Mike Fullerton | Per-feature summary provider resolution (`summaryAIProviderSettings(for:)`). |
| 1.2.0 | 2026-10-04 | Mike Fullerton | Restate rollback-failure and cross-instance-reentrancy as current behavior with pending decisions. |
| 1.1.0 | 2026-09-27 | Mike Fullerton | Platform-neutral description; platform specifics in Platform Notes; moved to data/storage/. |
| 1.0.1 | 2026-09-25 | Mike Fullerton | Moved into the library cookbook; added Reference Implementations. |
| 1.0.0 | 2026-09-24 | Mike Fullerton | Initial creation from `BoundedDatabase.swift`, `AppStorageLocation.swift` and their tests |
