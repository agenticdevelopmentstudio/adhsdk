
| Check | Status | Category |
|-------|--------|----------|
| should-separate-ui-logic-and-data ([adc.principle.separation-of-concerns](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/1357be12-5a58-4143-a570-849c114770c5)) | passed | best-practices |
| must-unit-test-business-logic ([adc.guideline.implementing.testing.testing](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/42220186-4305-45cd-8e7d-a8d1172b6fbd)) | passed | best-practices |
| should-validate-sanitize-escape-in-order ([adc.guideline.implementing.security.input-validation](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/4ca8a3d5-cdcc-4f74-a2ec-3a198608b419)) | partial | security |

The component keeps one concern: it decides whether the script element exists and leaves the script's content, the appearance logic and the client-side follow-up to its callers and to `AppearanceScope`, so separation of concerns passes. `DocumentLoadScript.test.tsx` covers the server markup, the client mount with no React error, and hydration without a mismatch, which are the component's three paths, so those are covered. Vectors 004 to 009 are covered in the same file, so unit-test coverage passes. The `code` prop is inserted unescaped and the source documents this as a trusted-callers-only contract rather than checking it, so input sanitization is partial.

