
| Check | Status | Category |
|-------|--------|----------|
| should-separate-ui-logic-and-data ([adc.principle.separation-of-concerns](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/1357be12-5a58-4143-a570-849c114770c5)) | partial | Best Practices |
| must-unit-test-business-logic ([adc.guideline.implementing.testing.testing](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/42220186-4305-45cd-8e7d-a8d1172b6fbd)) | passed | Best Practices |
| should-return-typed-errors ([adc.principle.fail-fast](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/425271ea-92b6-4df6-9a83-94795f1be377)) | passed | Best Practices |
| should-retry-transient-failures ([adc.guideline.implementing.networking.retry-and-resilience](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/cef41f52-bfc6-4ff0-bb67-eb52521c7391)) | passed | Reliability |
| must-restore-state-after-interruption ([adc.guideline.implementing.ui.state-design](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/0935bc69-88a9-483e-a3c9-38447d880f45)) | passed | Reliability |
| must-not-block-main-thread ([adc.guideline.implementing.concurrency.concurrency](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/6302654b-8200-4e03-862d-4734d4960d19)) | passed | Performance |
| must-make-user-facing-strings-localizable ([adc.guideline.implementing.internationalization.localization](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/57cbdb9d-4cf7-4a39-bdd8-99d28be983ca)) | failed | Internationalization |

Notes: should-separate-ui-logic-and-data is partial because eight of the nine given
sources (`HTDVController`, `HTDVModel`, `HTDVCellContent`, `HTDVLayoutEngine`,
`FormSpec`, `FormValue`, `FormState`, `FormValidator`) import only
`Foundation` and hold no view-framework dependency beyond the opaque
`PlatformViewController` type, but the ninth, `MarkdownEditing.swift`,
bundles the `MarkdownEditing` protocol together with a concrete
AppKit/UIKit default implementation in the same file - see Design
Decisions. must-unit-test-business-logic passes because every one of the nine sources
has a corresponding test file with meaningful assertions:
`HTDVControllerTests.swift` (29 tests, including stale-result protection),
`HTDVLayoutEngineTests.swift`, `HTDVModelTests.swift`, `FormStateTests.swift`,
`FormValidatorTests.swift`, and `PlainTextMarkdownEditingTests.swift`.
should-return-typed-errors passes because every `throws` boundary in these
sources is caught and turned into explicit, observable state -
`HTDVController.fail(...)` sets `error`, `FormState.save()` sets
`saveError` - with the one narrower exception noted under Edge Cases'
**create-action-error-path**, where the action's own signature is
non-throwing rather than an error being caught and dropped.
should-retry-transient-failures passes because `retry()` re-issues exactly the operation
that failed and `FormState.revert()`/a subsequent `save()` let a failed
save be corrected and retried. must-restore-state-after-interruption passes because `reload`
reconciles a level whose selected item disappeared or whose parent stopped
being a `.level`, truncating rather than leaving stale, inconsistent state
in place. must-not-block-main-thread passes because `HTDVController` and
`FormState` are `@MainActor`-confined but their `dataSource`/action calls
are `await`ed, which suspends rather than blocks the main actor while a
data source or save action does its work. must-make-user-facing-strings-localizable fails
because every user-facing string these sources produce - `FormValidator`'s
messages, `HTDVLevel.emptyMessage`'s default, `FormDeleteAction`'s
documented confirmation fallback - is a hardcoded English literal with no
localization key, per Localization above.

