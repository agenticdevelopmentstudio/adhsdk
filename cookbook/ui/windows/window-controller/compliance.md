
| Check | Status | Category |
|-------|--------|----------|
| should-search-sdk-before-custom-control ([adc.principle.native-controls](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/dec7cf4a-449b-47fa-9d6e-f7e9376383a7)) | passed | Platform Compliance |
| must-fully-support-screen-readers ([adc.guideline.implementing.accessibility.accessibility](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/3d970d6a-2d71-48f3-9f84-69c1d823d6e8)) | passed | Accessibility |
| should-separate-ui-logic-and-data ([adc.principle.separation-of-concerns](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/1357be12-5a58-4143-a570-849c114770c5)) | passed | Best Practices |
| must-unit-test-business-logic ([adc.guideline.implementing.testing.testing](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/42220186-4305-45cd-8e7d-a8d1172b6fbd)) | failed | Best Practices |

Statuses rest on both types being built entirely from stock
`NSWindowController`/`NSViewController` plumbing with no custom-drawn chrome;
and on the file adding no accessibility identifier or label of its own while
not obstructing whatever the caller-supplied `ViewControllerType`/`ViewType`
provides.

`should-separate-ui-logic-and-data` passes because `WindowController` adds only a typed `viewController` accessor over `SingleWindowController`, and `WindowContentViewController` only hosts a caller-supplied content view as its root view. `must-unit-test-business-logic` is failed because no test file targets either type: `WindowContentViewController` is not referenced by any test, and the typed accessor is only reached indirectly through subclasses such as `RecordDetailWindowController` in `RecordDetailWindowControllerTests.swift`.

