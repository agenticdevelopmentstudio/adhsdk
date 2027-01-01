
| Check | Status | Category |
|-------|--------|----------|
| must-trap-focus-in-modals ([adc.guideline.implementing.accessibility.accessibility](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/3d970d6a-2d71-48f3-9f84-69c1d823d6e8)) | passed | accessibility |
| must-meet-wcag-aa-contrast ([adc.guideline.implementing.accessibility.accessibility](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/3d970d6a-2d71-48f3-9f84-69c1d823d6e8)) | partial | accessibility |
| should-separate-ui-logic-and-data ([adc.principle.separation-of-concerns](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/1357be12-5a58-4143-a570-849c114770c5)) | passed | best-practices |
| must-unit-test-business-logic ([adc.guideline.implementing.testing.testing](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/42220186-4305-45cd-8e7d-a8d1172b6fbd)) | partial | best-practices |

`must-trap-focus-in-modals` passes because every pointer-driven activation is
paired with a standard `NSResponder` focus change, with no private
accessibility-bypassing mechanism. `must-meet-wcag-aa-contrast` is `partial` because
the actual color values behind `projectPaneBackdrop`, `projectPaneOutline`,
and `projectActivePaneOutline` are chosen per theme, outside this file, per
the contrast requirement and its pending decision.

`should-separate-ui-logic-and-data` passes because `ComposableTabsActivePane` only tracks which pane is active and draws the pane backdrop and outline from theme roles; what a pane contains and what activation means to the content belong to the panes and the controller. `must-unit-test-business-logic` is `partial`: `ComposableTabs/ComposableTabsActivePaneConformanceTests.swift` covers 51 of the 54 vectors, driving the tracker and the pane backdrop through real windows and pointer events sent with `NSApp.sendEvent`. Skipped: CTA-39 (the highlight override lives on the active theme, which a test cannot swap per pane), CTA-50 (a window belonging to another application cannot be created from inside the test process) and CTA-54 (main-actor isolation, enforced at build time). Tests that need a key window, a window held apart from the key one, or a sheet that takes key skip themselves where the environment cannot provide one. CTA-52 is checked in a closed window, the one place a window can have panes and no active id, so it shows the unclaimed outline colour without a focused window. `ComposableTabs/ComposableTabsPaneChromeTests.swift` also pins the backdrop colour, the 2-point fill inset and the fill being the first subview.

