
| Version | Date | Author | Summary |
|---------|------|--------|---------|
| 1.3.0 | 2026-12-03 | Mike Fullerton | writeWorkspaceBootstrap (the seed without its session check, also filing the answer under its slug's bootstrap key); the server read fetchWorkspaceBootstrapWire on @adh-sdk/data/server (never throws, raw wire); WorkspaceServerSeed (server write into the render's client, same-subject HydrationBoundary in the browser, session hint, useServerSeedWorkspaces); vectors 027-039. Review fixes: the browser never keys by the session hint, and useServerSeedWorkspaces answers null once the stored subject is no longer the seed's (vector 040). |
| 1.2.0 | 2026-12-03 | Mike Fullerton | The ecosystem ids are expandable in the spec; the wire types say V1Id and the mapping reads them through v1Id |
| 1.1.0 | 2026-12-03 | Mike Fullerton | Seed and start: HOME_WORKSPACE (~home), seedWorkspaceBootstrap writes each field into the key its hook reads (fresher entries kept, nulls seed nothing), startWorkspaceBootstrap shares one request on the toolkit client, files a ~home answer under its resolved slug and never throws; an answer for a session that has since changed (tenant or token subject) seeds and caches nothing; vectors 016-026. |
| 1.0.4 | 2026-12-03 | Mike Fullerton | Vector workspace-bootstrap-001 also asserts request-no-extras: no query string and no body. |
| 1.0.3 | 2026-12-03 | Mike Fullerton | Vector workspace-bootstrap-015: a feature row with no provisioned_by maps to provisionedBy null, with its test. |
| 1.0.2 | 2026-12-03 | Mike Fullerton | Record the gateway object stamp workspace_bootstrap on the body, declared optional on the wire type and ignored by the mapping. |
| 1.0.1 | 2026-12-03 | Mike Fullerton | State that features and unavailableFeatures are the default ecosystem's and are seeded under ecosystemFeatureKeys.provisioned/availability(defaultEcosystem.id). |
| 1.0.0 |  |  | Initial recipe: the workspace bootstrap client, its wire and mapped types, and the pure mapping. |
