
| Check | Status | Category |
|-------|--------|----------|
| should-separate-ui-logic-and-data ([adc.principle.separation-of-concerns](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/1357be12-5a58-4143-a570-849c114770c5)) | passed | Best Practices |
| must-unit-test-business-logic ([adc.guideline.implementing.testing.testing](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/42220186-4305-45cd-8e7d-a8d1172b6fbd)) | failed | Best Practices |
| should-search-sdk-before-custom-control ([adc.principle.native-controls](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/dec7cf4a-449b-47fa-9d6e-f7e9376383a7)) | passed | Platform Compliance |
| [adc.guideline.implementing.ui.platform-design-languages](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/3741ed5e-0b67-48f2-b227-36ae152c0f4b) | passed | Platform Compliance |
| should-fail-gracefully-in-production-loudly-in-debug ([adc.principle.fail-fast](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/425271ea-92b6-4df6-9a83-94795f1be377)) | passed | Reliability |
| must-not-block-main-thread ([adc.guideline.implementing.concurrency.concurrency](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/6302654b-8200-4e03-862d-4734d4960d19)) | passed | Performance |

Notes: should-separate-ui-logic-and-data passes because `ProjectChooserWindow` and its
content view controller own only the modal session, the button pair, and
the choose/cancel wiring between them — the project list itself, its
filtering, and its selection model belong entirely to
`ProjectBrowserViewController`, and the registry data belongs to
`ProjectsCoordinator`; neither is duplicated here. must-unit-test-business-logic fails
because no test file exercises `ProjectChooserWindow` or
`ProjectChooserContentViewController` at all — `packages/apple/AgenticDeveloperHubSDK/Tests`
has no `ProjectChooserWindowTests.swift` or equivalent, so none of this
recipe's requirements (the onFinish wiring, the modal-identity guard on
close, the button enablement synchronization) has automated coverage.
should-search-sdk-before-custom-control passes for the reason the source's own doc
comment gives: Cancel and Open are stock `NSButton`s, deliberately, rather
than a hand-drawn pair. platform-design-languages passes because the window
uses a standard titled/closable/resizable `NSWindow`, a centered starting
position, and the Return-as-default-button / Escape-as-Cancel convention
every AppKit dialog follows. should-fail-gracefully-in-production-loudly-in-debug passes because every guard in
this file (`runModal()`'s `guard let window`, `windowWillClose(_:)`'s
`guard NSApp.modalWindow === window`, the disabled-until-selected Open
button) fails safe — into a no-op or a `nil` result — rather than crashing
or corrupting `chosen`. must-not-block-main-thread passes because this file
performs no computation, file I/O, or network call of its own alongside
its UI work; the only blocking call it makes, `NSApp.runModal(for:)`, is the
platform's own intentional modal wait, not work this file could move off
the main thread.

