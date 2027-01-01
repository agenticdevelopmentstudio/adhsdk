
| Check | Status | Category |
|-------|--------|----------|
| should-collect-only-what-is-needed ([adc.guideline.implementing.security.privacy](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/29057cf0-a38b-4c35-8b8b-52e12bf54784)) | passed | Privacy and Data |
| must-fully-support-screen-readers ([adc.guideline.implementing.accessibility.accessibility](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/3d970d6a-2d71-48f3-9f84-69c1d823d6e8)) | partial | Accessibility |
| must-support-keyboard-and-switch-control ([adc.guideline.implementing.accessibility.accessibility](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/3d970d6a-2d71-48f3-9f84-69c1d823d6e8)) | partial | Accessibility |
| must-meet-wcag-aa-contrast ([adc.guideline.implementing.accessibility.accessibility](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/3d970d6a-2d71-48f3-9f84-69c1d823d6e8)) | partial | Accessibility |
| should-separate-ui-logic-and-data ([adc.principle.separation-of-concerns](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/1357be12-5a58-4143-a570-849c114770c5)) | passed | Best Practices |
| must-unit-test-business-logic ([adc.guideline.implementing.testing.testing](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/42220186-4305-45cd-8e7d-a8d1172b6fbd)) | partial | Best Practices |

should-collect-only-what-is-needed passes because the six `pane_spacing_*` settings are window-chrome layout integers only — not personal or sensitive data, and nothing beyond what the layout needs is collected. must-fully-support-screen-readers and must-support-keyboard-and-switch-control are partial because `PaneSplitView` overrides no accessibility or key-handling API for its divider and inherits whatever `NSSplitView` provides by default; the source cannot say whether that inherited behavior meets either check. must-meet-wcag-aa-contrast is partial for the same reason: the divider fill always resolves through `currentPalette.projectPaneBackdrop`, a theme token, but the token's actual rendered color — and so its contrast against neighboring panes — is decided by `SemanticPalette`, outside this file. Touch-target-size and string-externalization are not listed: dragging a divider is mouse-driven on macOS, which has no touch-target concept, and this file defines no user-facing string for string-externalization to check.

`should-separate-ui-logic-and-data` passes because `PaneSpacing` only reads and writes the app-wide spacing settings and `PaneSplitView` only applies them; per-pane overrides live in a separate model. `must-unit-test-business-logic` is `partial`: `Panes/PaneSpacingOverrideTests.swift` pins the override model that resolves against the global spacing, but no test file targets `PaneSpacing` or `PaneSplitView` directly.

