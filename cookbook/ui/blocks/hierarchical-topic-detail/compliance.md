
| Check | Status | Category |
|---|---|---|
| must-include-required-frontmatter-fields ([adc.guideline.cookbook.recipe-quality.template-conformance](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/e48a04d7-c479-427d-9d8e-fe9e9b990c77)) | passed | artifact-formatting |
| must-contain-template-sections-in-order ([adc.guideline.cookbook.recipe-quality.template-conformance](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/e48a04d7-c479-427d-9d8e-fe9e9b990c77)) | passed | artifact-formatting |
| must-support-keyboard-and-switch-control ([adc.guideline.implementing.accessibility.accessibility](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/3d970d6a-2d71-48f3-9f84-69c1d823d6e8)) | passed | accessibility |
| must-fully-support-screen-readers ([adc.guideline.implementing.accessibility.accessibility](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/3d970d6a-2d71-48f3-9f84-69c1d823d6e8)) | passed | accessibility |
| should-follow-wai-aria-authoring-practices ([adc.guideline.implementing.accessibility.accessibility](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/3d970d6a-2d71-48f3-9f84-69c1d823d6e8)) | passed | accessibility |
| must-respect-reduced-motion ([adc.guideline.implementing.ui.animation-motion](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/9f13dbec-cecb-482b-824b-f7d3e341878a)) | partial | accessibility |
| must-deep-link-significant-views ([adc.guideline.implementing.platform-integration.deep-linking](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/d27c35ab-84f6-4f40-8c29-91630fdc90e7)) | passed | platform-compliance |
| should-search-sdk-before-custom-control ([adc.principle.native-controls](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/dec7cf4a-449b-47fa-9d6e-f7e9376383a7)) | passed | platform-compliance |
| must-support-rtl-languages ([adc.guideline.implementing.internationalization.rtl-support](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/4cb7c242-3ade-4d59-9c74-67c1d5f9c107)) | failed | internationalization |
| should-separate-ui-logic-and-data ([adc.principle.separation-of-concerns](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/1357be12-5a58-4143-a570-849c114770c5)) | partial | Best Practices |
| must-unit-test-business-logic ([adc.guideline.implementing.testing.testing](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/42220186-4305-45cd-8e7d-a8d1172b6fbd)) | partial | Best Practices |

Keyboard/AT coverage rests on the source's `aria-current`, `aria-hidden`, `inert`, `aria-label` and live-region
(`role="status"`) usage throughout the rail, connector and narrow-pane code; must-respect-reduced-motion is `partial`
because **respect-reduced-motion** is currently suspended by a standing product decision rather than
removed from the contract (see Design Decisions); deep-linking and should-search-sdk-before-custom-control (the narrow
mode's platform-native navigation-controller equivalent) are both MUST requirements the source implements end
to end; and RTL fails because the layout is computed entirely in literal left/right terms (the covered peek's
leading/left cover control, the narrow slide's right-edge push/pop, `translateX` percentages) with no logical
start/end substitution anywhere in the source. `should-separate-ui-logic-and-data` is partial because, although selection
and layout logic is broken out into dedicated hooks and pure functions (`railOnSelect`, `structureSignature`,
`useRailFit`, `useSelectionConnectors`), the cover/pressure calculations that decide which lists are disclosed
(`CoveredStack`, `MinimizedStack`, `NarrowStack`) are computed inline in those components' render bodies rather
than extracted alongside the rest of the logic; `must-unit-test-business-logic` is partial: the nine dedicated test files
(`hierarchicalTopicDetail`, `cascadeRules`, `cascadeInteraction`, `railAutoFit`, `detailSwapContainment`,
`htdvExitGuard`, `breadcrumbLeadingSeparator`, `detailPaneMarker`, `topicDetailCheckable`), which render the real
`HierarchicalTopicDetail` and assert its cascade, exit-guard, rail-fit, and breadcrumb behaviors directly, but jsdom has no layout engine, so the cascade's measured geometry (rect unions, connector paths, ground) is checked only by hand on the ui-showcase at 375 / 768 / 1440 (see Platform Notes), not by an automated test.

