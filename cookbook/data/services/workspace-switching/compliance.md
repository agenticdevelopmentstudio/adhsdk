
| Check | Status | Category |
|-------|--------|----------|
| should-separate-ui-logic-and-data ([adc.principle.separation-of-concerns](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/1357be12-5a58-4143-a570-849c114770c5)) | passed | Best Practices |
| must-unit-test-business-logic ([adc.guideline.implementing.testing.testing](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/42220186-4305-45cd-8e7d-a8d1172b6fbd)) | passed | Best Practices |
| should-return-typed-errors ([adc.principle.fail-fast](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/425271ea-92b6-4df6-9a83-94795f1be377)) | passed | Best Practices |
| must-degrade-gracefully ([adc.guideline.implementing.networking.offline-and-connectivity](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/67c59594-a5dc-46f2-aa61-3436921294c7)) | passed | Reliability |
| should-make-operations-safe-to-repeat ([adc.principle.idempotency](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/39c2d053-006f-42c9-9db4-d991c1688024)) | passed | Reliability |
| must-use-platform-secure-storage ([adc.guideline.implementing.security.secure-storage](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/926dff1a-dc12-46a4-b8c1-bdedbc142afd)) | partial | Security |
| should-collect-only-what-is-needed ([adc.guideline.implementing.security.privacy](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/29057cf0-a38b-4c35-8b8b-52e12bf54784)) | passed | Privacy and Data |
| must-make-user-facing-strings-localizable ([adc.guideline.implementing.internationalization.localization](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/57cbdb9d-4cf7-4a39-bdd8-99d28be983ca)) | failed | Internationalization |

`should-separate-ui-logic-and-data` passes: `workspace-rows.ts` holds only pure row
helpers, `use-workspaces.ts` only the every-row read state and its
subscription, and `use-workspace-preference.ts` only the preference read
state; the client, keys, storage and endpoints stay in Resource Data.
`must-unit-test-business-logic` passes: `use-workspaces.test.tsx`,
`workspace-rows.test.ts` and `use-workspace-preference.test.tsx` hold a test
for every vector above. `should-return-typed-errors` passes: a failed every-row
read reaches the caller on the query result, a failed preference read
settles the state, and the one swallowed failure (the preference write) is a
documented decision. `must-degrade-gracefully` passes: the preference shows the
browser-cache seed before and without the server row, and the label helper
never yields an empty name. `should-make-operations-safe-to-repeat` passes: recording the
same slug twice leaves the same caches and server row, and one announcement
is one invalidation per client however many readers are mounted.
`must-use-platform-secure-storage` is partial: the preferred slug sits in plaintext browser
storage; it is not a credential. `should-collect-only-what-is-needed` passes: only slug,
name and type are read. `must-make-user-facing-strings-localizable` fails: the two label
fallbacks are English literals with no catalog (see Localization).

