
| Check | Status | Category |
|-------|--------|----------|
| [adc.guideline.implementing.ui.platform-design-languages](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/3741ed5e-0b67-48f2-b227-36ae152c0f4b) | passed | Platform Compliance |
| must-support-platform-theming ([adc.guideline.implementing.ui.theming](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/5cc9773e-78de-493e-891c-2a819baf9b60)) | passed | Platform Compliance |
| should-fail-gracefully-in-production-loudly-in-debug ([adc.principle.fail-fast](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/425271ea-92b6-4df6-9a83-94795f1be377)) | partial | Reliability |
| should-separate-ui-logic-and-data ([adc.principle.separation-of-concerns](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/1357be12-5a58-4143-a570-849c114770c5)) | passed | Best Practices |
| must-unit-test-business-logic ([adc.guideline.implementing.testing.testing](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/42220186-4305-45cd-8e7d-a8d1172b6fbd)) | passed | Best Practices |

`platform-design-languages` and `must-support-platform-theming` rest on the source drawing with the system accent color and mirroring macOS's own key/inactive window semantics via `NSWindow.didBecomeKeyNotification` / `didResignKeyNotification` and `ThemePaletteObserver`. `should-fail-gracefully-in-production-loudly-in-debug` is partial because out-of-range `cornerRadius` and alpha inputs (see Edge Cases) do not crash the view, but the source also does not validate or normalize them to a defined result. `should-separate-ui-logic-and-data` passes because the `strokeColor` derivation is named apart from `draw(_:)` precisely so it can be asked about without rasterizing; `must-unit-test-business-logic` passes on `KeyWindowBorderViewTests.swift`'s direct exercise of the accent color, the key/inactive alpha swap, the repaint-on-notification path, and click-through.

