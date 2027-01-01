
| Check | Status | Category |
|-------|--------|----------|
| should-separate-ui-logic-and-data ([adc.principle.separation-of-concerns](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/1357be12-5a58-4143-a570-849c114770c5)) | partial | Best Practices |
| must-unit-test-business-logic ([adc.guideline.implementing.testing.testing](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/42220186-4305-45cd-8e7d-a8d1172b6fbd)) | partial | Best Practices |
| must-support-keyboard-and-switch-control ([adc.guideline.implementing.accessibility.accessibility](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/3d970d6a-2d71-48f3-9f84-69c1d823d6e8)) | passed | Accessibility |
| must-fully-support-screen-readers ([adc.guideline.implementing.accessibility.accessibility](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/3d970d6a-2d71-48f3-9f84-69c1d823d6e8)) | partial | Accessibility |
| must-meet-wcag-aa-contrast ([adc.guideline.implementing.accessibility.accessibility](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/3d970d6a-2d71-48f3-9f84-69c1d823d6e8)) | partial | Accessibility |
| must-make-user-facing-strings-localizable ([adc.guideline.implementing.internationalization.localization](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/57cbdb9d-4cf7-4a39-bdd8-99d28be983ca)) | failed | Internationalization |
| should-store-in-platform-resource-files ([adc.guideline.implementing.internationalization.localization](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/57cbdb9d-4cf7-4a39-bdd8-99d28be983ca)) | failed | Internationalization |

`must-support-keyboard-and-switch-control` passes because the source overrides none of
`NSOutlineView`'s default keyboard/type-ahead handling
(`keyboard-and-typeahead-inherited`). `must-fully-support-screen-readers` is partial: row
icons and the unsaved-changes marker carry explicit accessibility
descriptions, but the git-status badge does not (see Accessibility above).
`must-meet-wcag-aa-contrast` is partial: non-git colors resolve through
semantic theme roles whose actual contrast this file cannot show, and the
fixed git-status colors are not verified against theme backgrounds here.
`must-make-user-facing-strings-localizable` and `should-store-in-platform-resource-files` fail because all ten
user-visible strings are `String` literals with no localization key (see
Localization above).

`should-separate-ui-logic-and-data` is partial: tree state (`FileTreeNode`, `FileTreeManager`) lives in the model layer, but `FileTreeOutlineViewController` itself holds the outline data source and delegate, the context menu (`NSMenuDelegate`), per-directory child watching (`ChildWatcher`), the open-request handling (`OpenRequest`) and its row views in one large file. `must-unit-test-business-logic` is partial: `FileTreeContextMenuTests.swift`, `FileTreeOpenOnSelectionTests.swift`, `SelectionSyncTests.swift` and `FileTreeNodeTests.swift` construct the real controller and cover the menu, open-on-selection, selection sync and node behavior, but no test covers the row views, keyboard handling or child watching.

