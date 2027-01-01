
| Check | Status | Category |
|-------|--------|----------|
| should-return-typed-errors ([adc.principle.fail-fast](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/425271ea-92b6-4df6-9a83-94795f1be377)) | passed | Best Practices |
| should-separate-ui-logic-and-data ([adc.principle.separation-of-concerns](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/1357be12-5a58-4143-a570-849c114770c5)) | passed | Best Practices |
| must-unit-test-business-logic ([adc.guideline.implementing.testing.testing](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/42220186-4305-45cd-8e7d-a8d1172b6fbd)) | passed | Best Practices |
| must-degrade-gracefully ([adc.guideline.implementing.networking.offline-and-connectivity](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/67c59594-a5dc-46f2-aa61-3436921294c7)) | passed | Reliability |
| should-fail-gracefully-in-production-loudly-in-debug ([adc.principle.fail-fast](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/425271ea-92b6-4df6-9a83-94795f1be377)) | passed | Reliability |
| should-collect-only-what-is-needed ([adc.guideline.implementing.security.privacy](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/29057cf0-a38b-4c35-8b8b-52e12bf54784)) | passed | Privacy and Data |
| must-define-retention-period ([adc.guideline.implementing.data.data-retention-and-deletion](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/6d8ae093-8610-468b-932a-be2fb19eb260)) | passed | Privacy and Data |
| should-store-in-platform-resource-files ([adc.guideline.implementing.internationalization.localization](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/57cbdb9d-4cf7-4a39-bdd8-99d28be983ca)) | failed | Internationalization |

`should-return-typed-errors` passes: every asynchronous write the container
performs itself — `onSave`, the repair write, and the repair pass's own
"still invalid after repair" case — is caught and surfaced, either as a
rendered `role="alert"` message or as a logged-and-shown repair failure;
nothing given in the sources swallows an error silently. `separation-of-
concerns` passes: the container owns draft state, validation, layout
coverage and the repair decision, but delegates persistence to the caller's
`onSave`/`onRepair`, control rendering to `@adh-sdk/ui`, and
the navigation guard/alert chrome to an injected `EditingHost`.
`must-unit-test-business-logic` passes: every conformance vector is asserted, and the package's own test files exercise
validation, sections, the repair plan, the container's save/cancel/re-
seeding/layout-fault paths, nesting/rollup, every control kind, the guard
integration and the full repair UX flow in detail, plus a dedicated
compile-time suite for the generic contract, which `type-enforcement.test.ts` now runs
through the real TypeScript compiler so vitest asserts it too. `useDirtyDraft`'s own
equality semantics are tested in the `ui` package rather than duplicated
here. `must-degrade-gracefully` passes: a layout
fault renders as a visible alert and the pane continues rendering rather
than throwing; an unlisted `select` value is shown rather than crashing or
silently substituting the first option. `should-fail-gracefully-in-production-loudly-in-debug` passes: a
`repair()` that produces another invalid value is caught before any write
is attempted, and a rejected repair write leaves the pane in a working,
retryable state rather than a stuck one. `should-collect-only-what-is-needed` and
`must-define-retention-period` pass: the container adds no storage or retention of
its own beyond the mounted component's lifetime, as detailed under Privacy
above. `should-store-in-platform-resource-files` fails: every user-facing string this
package produces — `"Required."`, the unlisted-choice and layout-fault
messages, the three repair-flow alert titles and their description — is a
hardcoded English literal with no localization key or i18n library
involved, as detailed under Localization above; the accepted exception is recorded under Design Decisions.

