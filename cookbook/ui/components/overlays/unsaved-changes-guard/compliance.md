
| Check | Status | Category |
|-------|--------|----------|
| must-default-to-the-safest-option ([adc.principle.explicit-over-implicit](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/e114c41c-d203-454c-bc7c-cc128f6ebadd)) | passed | User Safety |
| should-separate-ui-logic-and-data ([adc.principle.separation-of-concerns](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/1357be12-5a58-4143-a570-849c114770c5)) | partial | Best Practices |
| must-unit-test-business-logic ([adc.guideline.implementing.testing.testing](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/42220186-4305-45cd-8e7d-a8d1172b6fbd)) | passed | Best Practices |

Keyboard navigation and focus trapping belong to `UnsavedChangesAlert`, so they are not rated here. `must-default-to-the-safest-option` passes because every guarded exit in this source — `beforeunload`, anchor clicks, popstate — blocks by default and only proceeds after an explicit user confirmation or an explicit `approveNavigation()` call. `should-separate-ui-logic-and-data` is partial because the registry itself lives apart in `lib/navigation-guard.ts`, but the click-interception, popstate, and sentinel state-machine logic sits inline in `UnsavedChangesGuard` rather than in an extracted hook; `must-unit-test-business-logic` passes on `unsavedChangesGuard.test.tsx`'s exhaustive exercise of link interception, the registry, history/unload, sentinel tracking, and multi-guard arbitration.

