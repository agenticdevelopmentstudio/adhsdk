
| Check | Status | Category |
|-------|--------|----------|
| should-separate-ui-logic-and-data ([adc.principle.separation-of-concerns](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/1357be12-5a58-4143-a570-849c114770c5)) | passed | best-practices |
| must-unit-test-business-logic ([adc.guideline.implementing.testing.testing](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/42220186-4305-45cd-8e7d-a8d1172b6fbd)) | passed | best-practices |
| should-return-typed-errors ([adc.principle.fail-fast](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/425271ea-92b6-4df6-9a83-94795f1be377)) | partial | best-practices |
| must-degrade-gracefully ([adc.guideline.implementing.networking.offline-and-connectivity](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/67c59594-a5dc-46f2-aa61-3436921294c7)) | passed | reliability |
| must-define-retention-period ([adc.guideline.implementing.data.data-retention-and-deletion](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/6d8ae093-8610-468b-932a-be2fb19eb260)) | passed | privacy-and-data |

`should-separate-ui-logic-and-data` passes: the store holds state, scopes and notification, while defaults, normalisation, storage access and DOM mapping sit in `appearance.ts` and the pre-paint module, shared with the pre-paint script. `must-unit-test-business-logic` is `passed`: every vector (AS-001 to AS-020) has a passing test across the scope tests, `AppearanceScope.test.tsx`, `clearAppearance.test.ts`, `appearanceStore.test.ts` and `appearanceStoreHook.test.tsx`. `should-return-typed-errors` is `partial`: storage failures are swallowed deliberately and with a comment, and neither the store nor the helpers signal them, though the in-memory state stays correct. `must-degrade-gracefully` passes: a missing `matchMedia`, a missing `addEventListener` and an unavailable `localStorage` all fall back to the OS-light or in-memory behavior without throwing. `must-define-retention-period` passes: the cache is removed on sign-out by design and its lifetime is stated.

