
| Check | Status | Category |
|-------|--------|----------|
| must-support-keyboard-and-switch-control ([adc.guideline.implementing.accessibility.accessibility](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/3d970d6a-2d71-48f3-9f84-69c1d823d6e8)) | failed | Accessibility |
| must-fully-support-screen-readers ([adc.guideline.implementing.accessibility.accessibility](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/3d970d6a-2d71-48f3-9f84-69c1d823d6e8)) | failed | Accessibility |
| should-separate-ui-logic-and-data ([adc.principle.separation-of-concerns](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/1357be12-5a58-4143-a570-849c114770c5)) | passed | Best Practices |
| must-unit-test-business-logic ([adc.guideline.implementing.testing.testing](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/42220186-4305-45cd-8e7d-a8d1172b6fbd)) | partial | Best Practices |

must-support-keyboard-and-switch-control is failed because no keyboard path exists in
source for resizing a divider (see the non-pointer-resize
requirement and its pending decision) — arrow-key pane *movement* is a real
feature, but it is dispatched from elsewhere (out of this source) into
`move(_:_:)`, not implemented here. must-fully-support-screen-readers is failed because
no accessibility role, label, or announcement is set anywhere in this source;
the divider, split view, and zoom/minimize transitions rely entirely on
AppKit's unmodified defaults — a zoom, minimize, split, remove, or move
changes what's on screen with no accessibility notification posted (see
**Announce state changes** in Accessibility). No other
category's checks apply: this is a pointer/keyboard-driven macOS desktop
control, not a touch surface, drawing no user-facing text and performing no
networking, telemetry, or logging of its own.

`should-separate-ui-logic-and-data` passes because `ComposableTabsViewController` owns only the split tree and its divider, zoom, minimize, split, remove and move mechanics; pane content comes from the view registry, each pane is a separately hosted child component, and persistence and window chrome belong to other components. `must-unit-test-business-logic` is `partial`: `ComposableTabsViewControllerTests.swift`, `ComposableTabsArrangementTests.swift`, `ComposableTabsMoveTests.swift`, `ComposableTabsPaneChromeTests.swift`, `ComposableTabsClosePersistTests.swift` and `ComposableTabsPaneHostTests.swift` and `ComposableTabsConformanceTests.swift` (one test per vector id) exercise the controller, and `ComposableTabs/LayoutNodeThicknessTests.swift` and `PaneContainerClampTests.swift` pin how stored thickness fractions survive moves and reconciliation and how a clamped split sizes its container, but vectors `composable-tabs-001` (construction trap), `006` (spy split view and shared spacing settings), `015` (divider hit-test widening), `035`, `046` (needs a key window), `052`, `057` (unreachable, the root walk always answers), `061`, `062`, `068`, `086`, `089`, `091` (a project always carries a layout), `098` (negative requirement) and `099` (build-time main-actor confinement) are skipped with a reason.

