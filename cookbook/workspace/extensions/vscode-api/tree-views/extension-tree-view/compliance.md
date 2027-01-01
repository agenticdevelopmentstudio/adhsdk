
| Check | Status | Category |
|-------|--------|----------|
| should-separate-ui-logic-and-data ([adc.principle.separation-of-concerns](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/1357be12-5a58-4143-a570-849c114770c5)) | passed | Best Practices |
| must-unit-test-business-logic ([adc.guideline.implementing.testing.testing](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/42220186-4305-45cd-8e7d-a8d1172b6fbd)) | partial | Best Practices |
| must-support-keyboard-and-switch-control ([adc.guideline.implementing.accessibility.accessibility](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/3d970d6a-2d71-48f3-9f84-69c1d823d6e8)) | passed | Accessibility |
| should-search-sdk-before-custom-control ([adc.principle.native-controls](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/dec7cf4a-449b-47fa-9d6e-f7e9376383a7)) | passed | Platform Compliance |
| must-not-log-pii ([adc.guideline.implementing.security.privacy](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/29057cf0-a38b-4c35-8b8b-52e12bf54784)) | passed | Privacy and Data |

`outline-allows-empty-selection`/`return-key-activates-selection`/`alternate-return-path-activates-selection`, this file's exclusive use of `ThemedOutlineView`/`NSOutlineView`/`ThemedLabel`/`NSTableRowView`, and the absence of any logged `ContributedTreeItem` field or user string in `timeout-logged`'s one log line ground the `passed` rows. The missing state-change announcements described under **Announce state changes** have no dedicated check in the catalog.

`should-separate-ui-logic-and-data` passes because `ExtensionTreeViewController.swift` splits the work across distinct types: the `ExtensionTreeViewController` wrapper only resolves the provider and swaps placeholder for outline, `ExtensionTreeOutlineViewController` owns the outline and its data-source/delegate callbacks, `ExtensionTreeRow` is the identity-stable row model, and all data and activation come from the `ExtensionTreeDataSource` protocol rather than from the extension host directly. `must-unit-test-business-logic` is partial: `ExtensionTreePaneLoadingTests.swift` (budgeted and cached child asks, a branch claimed by a second parent, a superseded pane's teardown), `ExtensionTreeRowTableTests.swift` (row identity, orphan holding and pruning, one-shot auto-expansion) and `ViewsContributionPointTests.swift` (the placeholder-then-resolved wrapper) exercise the loading and row-table logic, but no test drives the outline's keyboard activation (`insertNewline`/`keyDown`), chrome updates, visibility reporting, or selection restoration.

