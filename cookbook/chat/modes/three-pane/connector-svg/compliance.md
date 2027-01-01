
| Check | Status | Category |
|-------|--------|----------|
| should-follow-wai-aria-authoring-practices ([adc.guideline.implementing.accessibility.accessibility](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/3d970d6a-2d71-48f3-9f84-69c1d823d6e8)) | passed | Accessibility |
| should-separate-ui-logic-and-data ([adc.principle.separation-of-concerns](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/1357be12-5a58-4143-a570-849c114770c5)) | partial | Best Practices |
| must-unit-test-business-logic ([adc.guideline.implementing.testing.testing](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/42220186-4305-45cd-8e7d-a8d1172b6fbd)) | passed | Best Practices |

Evidence is in `packages/web/packages/chat/src/modes/three-pane/ConnectorSVG.tsx`. The source renders standard `<svg>`, `<line>`, `<circle>`, and `<g>` elements with `aria-hidden="true"` and no custom or invalid ARIA attributes, so its markup passes should-follow-wai-aria-authoring-practices. should-separate-ui-logic-and-data is partial because the geometry computation, `requestAnimationFrame` batching, and `ResizeObserver`/scroll tracking are all implemented inline inside `ConnectorSVG.tsx` (the `compute` and `schedule` functions and the single `useEffect` that wires them) rather than extracted into standalone functions or hooks, while must-unit-test-business-logic passes because `ConnectorSVG.test.tsx` covers all 18 conformance vectors.

