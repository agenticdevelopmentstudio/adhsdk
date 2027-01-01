
| Check | Status | Category |
|-------|--------|----------|
| should-separate-ui-logic-and-data ([adc.principle.separation-of-concerns](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/1357be12-5a58-4143-a570-849c114770c5)) | passed | Best Practices |
| must-unit-test-business-logic ([adc.guideline.implementing.testing.testing](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/42220186-4305-45cd-8e7d-a8d1172b6fbd)) | partial | Best Practices |
| must-set-connection-and-read-timeouts ([adc.guideline.implementing.networking.timeouts](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/c3883e6e-3bce-4bb9-a3be-61509a139288)) | passed | Access Patterns |
| must-degrade-gracefully ([adc.guideline.implementing.networking.offline-and-connectivity](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/67c59594-a5dc-46f2-aa61-3436921294c7)) | passed | Reliability |

`should-separate-ui-logic-and-data` passes because the file only models, decodes and fetches the health body; it holds no polling schedule, rendering or alerting, which belong to the menu bar app. `must-unit-test-business-logic` is partial: 25 of 27 vectors have a test. `DaemonHealthReportConformanceTests.swift` (Core tests) covers every vector except 001 and 002, which the `DaemonHealthReportTests` suite in `AgenticDeveloperHubSDKMenuBarTests/MenuSectionTests.swift` covers. It runs the probe against a loopback HTTP responder. Skipped: daemon-health-report-015 (the 2 second idle timeout needs a real wait) and daemon-health-report-021 (a body trickled for several real seconds). `must-set-connection-and-read-timeouts` passes because the probe takes a `timeout` parameter with a 2 second default and applies it to the request. `must-degrade-gracefully` passes because every probe failure and every decode mismatch returns `nil` rather than throwing, so a client keeps running when the daemon is down or answers in another shape.

