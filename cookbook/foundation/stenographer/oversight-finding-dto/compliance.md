
| Check | Status | Category |
|-------|--------|----------|
| should-separate-ui-logic-and-data ([adc.principle.separation-of-concerns](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/1357be12-5a58-4143-a570-849c114770c5)) | passed | Best Practices |
| must-unit-test-business-logic ([adc.guideline.implementing.testing.testing](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/42220186-4305-45cd-8e7d-a8d1172b6fbd)) | passed | Best Practices |
| must-use-platform-secure-storage ([adc.guideline.implementing.security.secure-storage](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/926dff1a-dc12-46a4-b8c1-bdedbc142afd)) | passed | Privacy and Data |

should-separate-ui-logic-and-data passes: the file declares the value and nothing else; storage, the lifecycle writes, ordering and transport all live in the daemon database, its routes and the HTTP client. must-unit-test-business-logic passes: `OversightFindingDTOConformanceTests` has one test for each of vectors 001 to 012, including the direct encode and decode ones. must-use-platform-secure-storage passes because the type stores nothing and its transport is XPC or the loopback address.

