
| Check | Status | Category |
|-------|--------|----------|
| should-separate-ui-logic-and-data ([adc.principle.separation-of-concerns](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/1357be12-5a58-4143-a570-849c114770c5)) | passed | Best Practices |
| must-unit-test-business-logic ([adc.guideline.implementing.testing.testing](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/42220186-4305-45cd-8e7d-a8d1172b6fbd)) | passed | Best Practices |
| should-validate-sanitize-escape-in-order ([adc.guideline.implementing.security.input-validation](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/4ca8a3d5-cdcc-4f74-a2ec-3a198608b419)) | passed | Security |
| should-return-typed-errors ([adc.principle.fail-fast](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/425271ea-92b6-4df6-9a83-94795f1be377)) | partial | Best Practices |

`should-separate-ui-logic-and-data` passes because rendering (`JsonLd`), graph assembly (`withWebSite`) and normalizing (`graphOf`, private) are three small functions with no I/O. `must-unit-test-business-logic` passes: `json-ld.test.tsx` has one test for each of vectors 001 to 013, and `agent.test.tsx` also covers the added WebSite, the kept WebSite and the `<` escape. `should-validate-sanitize-escape-in-order` passes because the one input that can end the element, `<`, is escaped and tested. `should-return-typed-errors` is partial because serialization failures surface as an uncaught exception at render time with no handling.

