
| Check | Status | Category |
|-------|--------|----------|
| [adc.check.best-practices.separation-of-concerns](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/5ff14706-ab76-5c69-8a69-109919512b76) | passed | Best Practices |
| [adc.check.best-practices.unit-test-coverage](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/8c0c971b-350f-55ee-90ef-78b3863de437) | partial | Best Practices |
| [adc.check.access-patterns.error-response-handling](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/064273f4-c09b-56ec-b1d2-a9ad1015b5ef) | passed | Access Patterns |
| [adc.check.security.secure-storage](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/bb5dfc9b-c5b0-54fa-882f-007ae7dad0e9) | passed | Security |
| [adc.check.accessibility.semantic-markup](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/1569c175-c689-55bc-a13e-a08bdb7e91c6) | passed | Accessibility |

Each check was read against the phase 9 code:
- `separation-of-concerns`: the calls and their query hooks sit in `processing.ts` of `@adh-sdk/adh-admin-api`; `WorkerTokens.tsx`
  and `DeadJobs.tsx` only render.
- `unit-test-coverage`: `partial`. `processingAdmin.test.tsx` carries vectors 001 to 008, written in
  phase 9 without being run, so they are not yet known to pass.
- `error-response-handling`: a failed dead-jobs read and a failed retry are both shown, and the row stays.
- `secure-storage`: a minted token is shown once in the reveal and never written to storage.
- `semantic-markup`: the Pool checkbox has the accessible name "Pool" and a described-by description.
