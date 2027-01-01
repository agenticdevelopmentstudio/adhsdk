
| Check | Status | Category |
|-------|--------|----------|
| should-separate-ui-logic-and-data ([adc.principle.separation-of-concerns](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/1357be12-5a58-4143-a570-849c114770c5)) | passed | Best Practices |
| must-unit-test-business-logic ([adc.guideline.implementing.testing.testing](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/42220186-4305-45cd-8e7d-a8d1172b6fbd)) | partial | Best Practices |
| must-degrade-gracefully ([adc.guideline.implementing.networking.offline-and-connectivity](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/67c59594-a5dc-46f2-aa61-3436921294c7)) | passed | Reliability |
| must-support-platform-theming ([adc.guideline.implementing.ui.theming](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/5cc9773e-78de-493e-891c-2a819baf9b60)) | passed | Platform Compliance |
| must-fully-support-screen-readers ([adc.guideline.implementing.accessibility.accessibility](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/3d970d6a-2d71-48f3-9f84-69c1d823d6e8)) | partial | Accessibility |

`must-degrade-gracefully` and `must-support-platform-theming` are `passed` on the strength of two source-satisfied MUSTs — `remains-on-placeholder-when-unresolved`/`panel-removal-reverts-to-placeholder` for the former, `background-tracks-theme-surface` for the latter; `must-fully-support-screen-readers` is `partial` because `show(_:)` swaps the entire visible content with no accompanying `NSAccessibility` notification (see **Accessibility**'s Announce state changes).

`should-separate-ui-logic-and-data` passes because `ExtensionWebviewViewController.swift` only hosts a contributed webview view: it asks its resolver for a panel, shows the placeholder or the adopted `WebviewPanelViewController` as a child, and leaves rendering, message traffic and script policy to the panel it adopts. `must-unit-test-business-logic` is partial: `ViewsContributionPointTests.swift` exercises the wrapper through the registry (the resolver being asked with the right view, and the placeholder fallback when no resolver is wired), but its resolver always answers `nil` there, so adopting a real panel and reverting to the placeholder (`adoptPanelIfResolved`, `revertToPlaceholder`) and title forwarding have no test of their own.

