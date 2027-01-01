
| Version | Date | Author | Summary |
|---------|------|--------|---------|
| 2.7.2 | 2027-01-01 | Mike Fullerton | Compliance cites guideline rules in place of the retired compliance checks |
| 2.7.1 | 2026-12-06 | Mike Fullerton | The invitations client is in @adh-sdk/adh-admin-api (src/invitations.ts), no longer adh-admin's api folder |
| 2.7.0 | 2026-12-03 | Mike Fullerton | The workspace-default query's result carries the last read's error and a re-read action (workspace-default-hook-refetch), the Try again behind a failed resolution. Vectors ecosystems-079 and -080. |
| 2.6.0 | 2026-12-03 | Mike Fullerton | The workspace-default and feature hooks take the consumer accessor's client, the render's client during a server render; vector 078. |
| 2.5.0 | 2026-12-03 | Mike Fullerton | Export the cache key builders the workspace bootstrap seeds (features-query-keys-exported, workspace-default-hook-key-builder, hub-ecosystem-key-builder) and the catalog/provisioned wire rows; a provisioned row's provisioned_by may be absent on the wire; vectors ecosystems-076, -077 |
| 2.4.0 | 2026-12-02 | Mike Fullerton | feature-row-label: a feature's own row (the first standing on it alone) keeps the catalog label; later rows keep their names (ecosystems-075 now uses a differing catalog label) |
| 2.3.0 | 2026-12-02 | Mike Fullerton | Hub-data ecosystems offer the Manage features button; no list row has a sublabel; a personal ecosystem reads by its individual owner's name; vector ecosystems-074 updated |
| 2.2.0 | 2026-12-01 | Mike Fullerton | Add ecosystem-display-name and organization-row-in-its-workspace: inside its organization, the organization's hub-data ecosystem reads by the organization's name, with its stored name as sublabel and an accent icon; vector ecosystems-074 |
| 2.1.0 | 2026-11-22 | Mike Fullerton | Add the web feature-requirement rules, feature manager, hub-data ecosystem resolution, dependents-first removal with the typed feature-required refusal, availability, catalog dependency fields and paging; drop the Reference Implementations section |
| 2.0.0 | 2026-11-15 | Mike Fullerton | Auth settings carry the login allow-list by email (loginAllowedEmails, login_allowed_emails); privacy and compliance treat the emails as contact details |
| 1.3.0 | 2026-10-04 | Mike Fullerton | Resolve open-question markers against the code; restate unimplemented behavior as current behavior with pending Decisions. |
| 1.2.0 | 2026-09-27 | Mike Fullerton | Platform-neutral description; platform specifics in Platform Notes; moved to adh/hub/ecosystems/. |
| 1.1.1 | 2026-09-25 | Mike Fullerton | Moved into the library cookbook; added Reference Implementations. |
| 1.1.0 | 2026-09-24 | Claude | Add the web feature picker data (`ecosystem-features.ts`): catalog with "Coming soon" entries, provisioned list, batch add, 404-tolerant remove, all-settled apply; correct `ecosystemIdForSlug`'s null-result fallback and the cache-settings note. |
| 1.0.0 | 2026-09-24 | Mike Fullerton | Initial recipe: Apple `EcosystemsModule`/topics/data source/models and the web `ecosystemsApi`/`identifiersApi`/`useWorkspaceDefaultEcosystemId`/Invitations-hooks contract. |
