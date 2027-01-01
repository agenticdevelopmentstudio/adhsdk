
| Check | Status | Category |
|-------|--------|----------|
| should-separate-ui-logic-and-data ([adc.principle.separation-of-concerns](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/1357be12-5a58-4143-a570-849c114770c5)) | passed | Best Practices |
| must-unit-test-business-logic ([adc.guideline.implementing.testing.testing](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/42220186-4305-45cd-8e7d-a8d1172b6fbd)) | partial | Best Practices |
| should-return-typed-errors ([adc.principle.fail-fast](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/425271ea-92b6-4df6-9a83-94795f1be377)) | partial | Best Practices |
| should-validate-sanitize-escape-in-order ([adc.guideline.implementing.security.input-validation](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/4ca8a3d5-cdcc-4f74-a2ec-3a198608b419)) | passed | Security |

`should-separate-ui-logic-and-data` passes because command construction and config inspection live in one small stateless type that leaves the token, the endpoint and the UI to other types. `must-unit-test-business-logic` is partial: `MCPRegistrationTests` covers both channels, the command text, path quoting and four `isRegistered` cases, but no test covers an entry with no `url`. `should-return-typed-errors` is partial because `isRegistered` collapses every failure into false with no signal, a deliberate lossy projection recorded under Design Decisions. `should-validate-sanitize-escape-in-order` passes: the only free input, the adhd path, is shell-quoted inside the helper, and the entry is shell-quoted again in the command, and no token is interpolated at all.
