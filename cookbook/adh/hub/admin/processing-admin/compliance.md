
| Check | Status | Category |
|-------|--------|----------|
| should-separate-ui-logic-and-data ([adc.principle.separation-of-concerns](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/1357be12-5a58-4143-a570-849c114770c5)) | passed | Best Practices |
| must-unit-test-business-logic ([adc.guideline.implementing.testing.testing](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/42220186-4305-45cd-8e7d-a8d1172b6fbd)) | partial | Best Practices |
| must-handle-documented-error-codes ([adc.guideline.implementing.networking.error-responses](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/631b7b61-985a-4f5d-9c44-2cfbfdb9091b)) | passed | Access Patterns |
| must-use-platform-secure-storage ([adc.guideline.implementing.security.secure-storage](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/926dff1a-dc12-46a4-b8c1-bdedbc142afd)) | passed | Security |
| should-follow-wai-aria-authoring-practices ([adc.guideline.implementing.accessibility.accessibility](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/3d970d6a-2d71-48f3-9f84-69c1d823d6e8)) | passed | Accessibility |

Each check was read against the phase 9 code:
- `should-separate-ui-logic-and-data`: the calls and their query hooks sit in `processing.ts` of `@adh-sdk/adh-admin-api`; `WorkerTokens.tsx`
  and `DeadJobs.tsx` only render.
- `must-unit-test-business-logic`: `partial`. `processingAdmin.test.tsx` carries vectors 001 to 008, written in
  phase 9 without being run, so they are not yet known to pass.
- `must-handle-documented-error-codes`: a failed dead-jobs read and a failed retry are both shown, and the row stays.
- `must-use-platform-secure-storage`: a minted token is shown once in the reveal and never written to storage.
- `should-follow-wai-aria-authoring-practices`: the Pool checkbox has the accessible name "Pool" and a described-by description.
