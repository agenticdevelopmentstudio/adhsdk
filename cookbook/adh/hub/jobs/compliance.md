
| Check | Status | Category |
|-------|--------|----------|
| should-separate-ui-logic-and-data ([adc.principle.separation-of-concerns](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/1357be12-5a58-4143-a570-849c114770c5)) | passed | Best Practices |
| must-unit-test-business-logic ([adc.guideline.implementing.testing.testing](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/42220186-4305-45cd-8e7d-a8d1172b6fbd)) | partial | Best Practices |
| must-handle-documented-error-codes ([adc.guideline.implementing.networking.error-responses](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/631b7b61-985a-4f5d-9c44-2cfbfdb9091b)) | passed | Access Patterns |
| must-use-platform-secure-storage ([adc.guideline.implementing.security.secure-storage](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/926dff1a-dc12-46a4-b8c1-bdedbc142afd)) | passed | Security |
| should-follow-wai-aria-authoring-practices ([adc.guideline.implementing.accessibility.accessibility](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/3d970d6a-2d71-48f3-9f84-69c1d823d6e8)) | passed | Accessibility |
| [adc.guideline.implementing.networking.caching](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/3416a359-e01c-40b2-8876-4a8634d4395e) | passed | Performance |

Each check was read against the package and the data client:
- `should-separate-ui-logic-and-data`: transport in the data client, mapping in `mappers.ts`, topics in their own
  plain-data module (`jobs-topics.ts`), and the shared pane pieces in `job-ui.tsx`.
- `must-unit-test-business-logic`: `partial`. The package's `__tests__/` carry the pane vectors, but they were
  written in phase 9 without being run, so they are not yet known to pass.
- `must-handle-documented-error-codes`: `JobsReadError` shows and reports a failed read, `refusalText` and
  `describeStepProblem` show the refusal messages, and `isJobsOff` reads the switch-off 404.
- `must-use-platform-secure-storage`: an inbound secret and an environment token reach the page only through
  `OnceShownSecretDialog`, held in component state and dropped when it closes.
- `should-follow-wai-aria-authoring-practices`: the status pane is a native `<table>`, and every status badge shows its status as text.
- `caching`: one query key per list from `jobsKeys`, invalidated after each write.
