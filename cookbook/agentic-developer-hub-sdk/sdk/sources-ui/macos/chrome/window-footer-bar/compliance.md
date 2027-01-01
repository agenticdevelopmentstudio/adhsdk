
| Check | Status | Category |
|-------|--------|----------|
| should-use-dynamic-type-throughout ([adc.guideline.implementing.accessibility.dynamic-type](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/9dae85c5-85ff-4dd1-9bc4-5e923452dba8)) | failed | Accessibility |
| must-meet-wcag-aa-contrast ([adc.guideline.implementing.accessibility.accessibility](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/3d970d6a-2d71-48f3-9f84-69c1d823d6e8)) | partial | Accessibility |
| should-separate-ui-logic-and-data ([adc.principle.separation-of-concerns](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/1357be12-5a58-4143-a570-849c114770c5)) | passed | Best Practices |
| must-unit-test-business-logic ([adc.guideline.implementing.testing.testing](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/42220186-4305-45cd-8e7d-a8d1172b6fbd)) | passed | Best Practices |

Statuses rest on the source: `should-use-dynamic-type-throughout` fails because `WindowFooterBar.height` is a hardcoded 22pt constant with no logic that grows the bar or the label for larger text (see the **Large system text size** edge case); `must-meet-wcag-aa-contrast` is partial because the source applies theme-role colors (elevated surface, border, secondary text) but the actual color values behind those roles are defined outside this file, so the resulting contrast cannot be confirmed here. `should-separate-ui-logic-and-data` passes because the bar takes only a status string and knows nothing of what a pane or a path is — the window formats that and hands over the result; `must-unit-test-business-logic` passes on `WindowFooterBarTests.swift`'s exercise of the status round-trip, its tooltip, its identifier, and the trailing accessory slot.

