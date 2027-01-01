
| Check | Status | Category |
|-------|--------|----------|
| should-separate-ui-logic-and-data ([adc.principle.separation-of-concerns](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/1357be12-5a58-4143-a570-849c114770c5)) | passed | Best Practices |
| must-unit-test-business-logic ([adc.guideline.implementing.testing.testing](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/42220186-4305-45cd-8e7d-a8d1172b6fbd)) | passed | Best Practices |
| should-return-typed-errors ([adc.principle.fail-fast](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/425271ea-92b6-4df6-9a83-94795f1be377)) | passed | Best Practices |

Notes: should-separate-ui-logic-and-data passes because `ProjectCheckout.swift` defines
only an identity/value type and a pure projection function — it has no
dependency on any UI framework, view controller, or presentation code, and
the project controller's tab-grouping policy that consumes it lives entirely
in other files. must-unit-test-business-logic passes because
`ProjectCheckoutTests.swift` exercises the bare-entry filter and order
preservation, detached-checkout naming, identifier stability and path
derivation (including `..` normalization), and symlink-to-target identity
across both `directory` equality and `Set` membership. should-return-typed-errors
passes because `ProjectCheckout.swift` contains no throwing call and no
forced unwrap to mishandle — `displayName`'s only optional handling is a
plain `??` nil-coalescing expression, and `resolvingSymlinksInPath()` is a
non-throwing API, so there is no error path capable of being silently
swallowed.

