
| Check | Status | Category |
|-------|--------|----------|
| should-follow-wai-aria-authoring-practices ([adc.guideline.implementing.accessibility.accessibility](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/3d970d6a-2d71-48f3-9f84-69c1d823d6e8)) | passed | Accessibility |
| should-separate-ui-logic-and-data ([adc.principle.separation-of-concerns](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/1357be12-5a58-4143-a570-849c114770c5)) | passed | Best Practices |
| must-unit-test-business-logic ([adc.guideline.implementing.testing.testing](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/42220186-4305-45cd-8e7d-a8d1172b6fbd)) | passed | Best Practices |

The `passed` status of should-follow-wai-aria-authoring-practices rests on the component's fragment-based render (`<>{when ? children : fallback}</>`), which adds no wrapper node and therefore preserves whatever ARIA roles and semantic structure the rendered branch already has. should-separate-ui-logic-and-data passes because `Conditional.tsx` renders via a single ternary inside a fragment with no state or business logic of its own, and must-unit-test-business-logic is `passed` because `Conditional.test.tsx` holds one passing test for each of conformance-test-vectors conditional-001 through conditional-009.

