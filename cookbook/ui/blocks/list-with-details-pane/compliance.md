
| Check | Status | Category |
|---|---|---|
| must-fully-support-screen-readers ([adc.guideline.implementing.accessibility.accessibility](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/3d970d6a-2d71-48f3-9f84-69c1d823d6e8)) | passed | Accessibility |
| must-support-keyboard-and-switch-control ([adc.guideline.implementing.accessibility.accessibility](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/3d970d6a-2d71-48f3-9f84-69c1d823d6e8)) | passed | Accessibility |
| should-follow-wai-aria-authoring-practices ([adc.guideline.implementing.accessibility.accessibility](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/3d970d6a-2d71-48f3-9f84-69c1d823d6e8)) | passed | Accessibility |
| must-trap-focus-in-modals ([adc.guideline.implementing.accessibility.accessibility](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/3d970d6a-2d71-48f3-9f84-69c1d823d6e8)) | passed | Accessibility |
| must-make-user-facing-strings-localizable ([adc.guideline.implementing.internationalization.localization](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/57cbdb9d-4cf7-4a39-bdd8-99d28be983ca)) | partial | Internationalization |
| should-store-in-platform-resource-files ([adc.guideline.implementing.internationalization.localization](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/57cbdb9d-4cf7-4a39-bdd8-99d28be983ca)) | partial | Internationalization |
| should-separate-ui-logic-and-data ([adc.principle.separation-of-concerns](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/1357be12-5a58-4143-a570-849c114770c5)) | partial | Best Practices |
| must-unit-test-business-logic ([adc.guideline.implementing.testing.testing](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/42220186-4305-45cd-8e7d-a8d1172b6fbd)) | passed | Best Practices |

The accessibility results below were reached by inspecting the source, not by a test that asserts them. `must-fully-support-screen-readers`, `must-support-keyboard-and-switch-control`, and `should-follow-wai-aria-authoring-practices` rest on
the source's `role="toolbar"` + `aria-label` toolbar and `DataTable`'s ↑/↓
keyboard navigation and `disabled` states; `must-trap-focus-in-modals` rests on
`AlertModal`'s own focus-trap contract, composed here for the delete confirm;
and the internationalization checks are `partial` because `emptyDetail`,
`filterPlaceholder`, and `detailsLabel` are prop-overridable while the
multi-select hint string is hard-coded with no override, and none of the four
go through a formal localization-key lookup in the source.
`should-separate-ui-logic-and-data` is partial: rendering is delegated to `DataTable`,
`ResizableSplit`, `ListHeader`, and `SelectionActions`, but
`list-with-details-pane.tsx` itself owns non-trivial business rules —
`writeParam`/`updateSelection`'s URL-param sync, the stale-id pruning
effects, and `defaultFilterRow`'s matching — inline in the block rather than
in an extracted hook. `must-unit-test-business-logic` is passed —
`listWithDetailsPane.test.tsx` has one test per vector T1 to T25, covering
filtering, selection, Delete gating and confirm/cancel, the detail states, the
URL sync (`paramKey`) and stale-link pruning, the controlled filter, column
widths, reordering, the header bar and keyboard selection.

