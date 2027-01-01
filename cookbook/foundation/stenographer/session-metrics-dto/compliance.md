
| Check | Status | Category |
|-------|--------|----------|
| should-separate-ui-logic-and-data ([adc.principle.separation-of-concerns](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/1357be12-5a58-4143-a570-849c114770c5)) | passed | Best Practices |
| must-unit-test-business-logic ([adc.guideline.implementing.testing.testing](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/42220186-4305-45cd-8e7d-a8d1172b6fbd)) | passed | Best Practices |
| must-detect-corrupt-data ([adc.guideline.implementing.security.input-validation](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/4ca8a3d5-cdcc-4f74-a2ec-3a198608b419)) | passed | Reliability |

should-separate-ui-logic-and-data passes: the file declares four shapes and one tolerant decoder; scanning, dedup, cursors and the chunked drain live in the daemon importer. must-unit-test-business-logic passes: `SessionMetricsDTOConformanceTests.swift` covers every vector, with 004 (an importer integration check) covered by the chunked-drain tests in `JSONLImporterTests`. must-detect-corrupt-data passes: `cutoffISO` survives a wire round trip (vector 005).

