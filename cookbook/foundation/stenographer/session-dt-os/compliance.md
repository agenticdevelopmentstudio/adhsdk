
| Check | Status | Category |
|-------|--------|----------|
| should-separate-ui-logic-and-data ([adc.principle.separation-of-concerns](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/1357be12-5a58-4143-a570-849c114770c5)) | passed | Best Practices |
| must-unit-test-business-logic ([adc.guideline.implementing.testing.testing](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/42220186-4305-45cd-8e7d-a8d1172b6fbd)) | passed | Best Practices |
| must-degrade-gracefully ([adc.guideline.implementing.networking.offline-and-connectivity](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/67c59594-a5dc-46f2-aa61-3436921294c7)) | passed | Reliability |

should-separate-ui-logic-and-data passes: the file declares four shapes and the tolerant decoder; enrichment, activity derivation, health measurement, routes and transport live in the daemon and the HTTP client. must-unit-test-business-logic passes: every vector has a test, in `SessionDTOsConformanceTests.swift` (decode defaults, required keys, `Mb` casing, strict event decode and the rest), beside the constructions in `DaemonSessionSummarizerTests` and `DaemonProviderPickerViewTests`. must-degrade-gracefully passes because the session decoder defaults the later-added keys instead of failing on an older daemon's payload.

