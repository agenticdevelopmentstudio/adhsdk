
| Check | Status | Category |
|---|---|---|
| should-search-sdk-before-custom-control ([adc.principle.native-controls](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/dec7cf4a-449b-47fa-9d6e-f7e9376383a7)) | passed | Platform Compliance |
| must-fully-support-screen-readers ([adc.guideline.implementing.accessibility.accessibility](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/3d970d6a-2d71-48f3-9f84-69c1d823d6e8)) | passed | Accessibility |
| should-make-operations-safe-to-repeat ([adc.principle.idempotency](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/39c2d053-006f-42c9-9db4-d991c1688024)) | passed | Reliability |
| should-separate-ui-logic-and-data ([adc.principle.separation-of-concerns](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/1357be12-5a58-4143-a570-849c114770c5)) | partial | Best Practices |
| must-unit-test-business-logic ([adc.guideline.implementing.testing.testing](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/42220186-4305-45cd-8e7d-a8d1172b6fbd)) | partial | Best Practices |

Statuses rest on direct inspection of `SingleWindowController.swift`: native
`NSWindow`/`NSPanel` construction with no custom-drawn chrome
(should-search-sdk-before-custom-control), an explicit accessibility identifier derived
from `windowID` (must-fully-support-screen-readers), and no-op repeats of
`fitWindow`/`showWindow`/`ensureCurrent` when nothing has changed
(should-make-operations-safe-to-repeat).

`should-separate-ui-logic-and-data` is partial: frame persistence math lives in `WindowFrameManager`, lookup in `WindowRegistry` and window placement values in `WindowSpec`, but `SingleWindowController` itself still bundles window construction, restore and delegate wiring, content refit after a move, the HUD configuration and the singleton convenience in one class. `must-unit-test-business-logic` is partial: `SingleWindowControllerTests.swift`, `SingleWindowControllerMoveRefitTests.swift`, `SingletonWindowControllerTests.swift` and `PerIDWindowControllerTests.swift` cover subclass configuration, lifecycle, centering, delegate timing, move refit and the singleton convenience, but nothing exercises the `HUDConfiguration` path (`configureAsHUD`).

