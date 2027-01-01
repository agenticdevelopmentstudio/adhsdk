
| Check | Status | Category |
|-------|--------|----------|
| should-separate-ui-logic-and-data ([adc.principle.separation-of-concerns](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/1357be12-5a58-4143-a570-849c114770c5)) | passed | best-practices |
| must-support-keyboard-and-switch-control ([adc.guideline.implementing.accessibility.accessibility](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/3d970d6a-2d71-48f3-9f84-69c1d823d6e8)) | partial | accessibility |
| must-fully-support-screen-readers ([adc.guideline.implementing.accessibility.accessibility](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/3d970d6a-2d71-48f3-9f84-69c1d823d6e8)) | partial | accessibility |
| should-search-sdk-before-custom-control ([adc.principle.native-controls](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/dec7cf4a-449b-47fa-9d6e-f7e9376383a7)) | passed | platform-compliance |
| must-unit-test-business-logic ([adc.guideline.implementing.testing.testing](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/42220186-4305-45cd-8e7d-a8d1172b6fbd)) | failed | best-practices |

Statuses rest on: this file overriding only the four properties that differ
from its base class and delegating every other behavior to
`SplitViewController` rather than reimplementing it
(should-separate-ui-logic-and-data); this file adding no keyboard handling of its own
that could remove a control from the tab order or block default activation,
while the actual keyboard path (search-field arrow keys, split-view tab
order) is inherited and evaluated by `SplitViewController`'s own recipe —
hence `partial` here rather than `passed` (must-support-keyboard-and-switch-control); this file
introducing no accessibility role, label, or announcement of its own to
regress, while the rendered role/label surface is likewise
`SplitViewController`'s and `PanelListViewController`'s to evaluate — hence
`partial` here as well (must-fully-support-screen-readers); and this file rendering no
custom-drawn chrome, composing only inherited AppKit split-view behavior
(should-search-sdk-before-custom-control).

`must-unit-test-business-logic` is failed because no test references `SettingsPanelSplitViewController`; the only split-view tests, `ThemedSplitViewOrientationTests.swift`, build its base class `SplitViewController` and assert nothing about the four properties this type overrides.

