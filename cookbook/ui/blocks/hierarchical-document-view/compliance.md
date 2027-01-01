
| Check | Status | Category |
|---|---|---|
| if-frontmatter-complete ([adc.guideline.cookbook.authoring.ingredient-formatting](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/2c5ee8e0-9da5-4b44-9f87-51962abe76ab)) | passed | Artifact Formatting |
| should-follow-wai-aria-authoring-practices ([adc.guideline.implementing.accessibility.accessibility](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/3d970d6a-2d71-48f3-9f84-69c1d823d6e8)) | passed | Accessibility |
| must-fully-support-screen-readers ([adc.guideline.implementing.accessibility.accessibility](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/3d970d6a-2d71-48f3-9f84-69c1d823d6e8)) | partial | Accessibility |
| must-support-keyboard-and-switch-control ([adc.guideline.implementing.accessibility.accessibility](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/3d970d6a-2d71-48f3-9f84-69c1d823d6e8)) | partial | Accessibility |
| must-meet-wcag-aa-contrast ([adc.guideline.implementing.accessibility.accessibility](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/3d970d6a-2d71-48f3-9f84-69c1d823d6e8)) | partial | Accessibility |
| should-validate-sanitize-escape-in-order ([adc.guideline.implementing.security.input-validation](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/4ca8a3d5-cdcc-4f74-a2ec-3a198608b419)) | partial | Security |
| should-separate-ui-logic-and-data ([adc.principle.separation-of-concerns](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/1357be12-5a58-4143-a570-849c114770c5)) | passed | Best Practices |
| must-unit-test-business-logic ([adc.guideline.implementing.testing.testing](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/42220186-4305-45cd-8e7d-a8d1172b6fbd)) | passed | Best Practices |

Statuses rest on `hierarchical-document-view.tsx` and the components it composes:
frontmatter carries every required field; the breadcrumb `nav`, `dl` metadata,
real anchors in the outline, `type="button"` collapse controls, and the single
non-duplicated landmark ground `should-follow-wai-aria-authoring-practices` as passed; `aria-expanded` /
`aria-controls` on the view-source and collapse controls, `aria-hidden` on the
chevron and scrim, the IDREF that only exists while its referent does, and the
drawer's removal from the DOM when closed ground `must-fully-support-screen-readers` as
partial; native buttons, links and anchors throughout ground `must-support-keyboard-and-switch-control`
as partial — both stop short of passed because the web drawer has no rule for
moving focus into it, trapping focus, or closing on Escape (the host's trigger owns
Escape), although the SwiftUI, Compose and UIKit notes expect focus to move into
the modal; the flat `--color-*` token family grounds `must-meet-wcag-aa-contrast` as
partial, since the source cannot show computed contrast values; the view-source
panel renders raw text while `DocArticle`'s HTML path is documented as
trusted-input only rather than type-enforced, grounding `should-validate-sanitize-escape-in-order` as
partial; and the single recursive tree component, the injected `LinkComponent`
(no `next/link` coupling), and the one collapse state hoisted above both the
drawer and the column ground `should-separate-ui-logic-and-data` as passed; and
`hierarchicalDocumentView.test.tsx`'s direct exercise of both
`HierarchicalDocumentView` and `DocPage` — slot order, the nav/rail's unwrapped
sticky column, class merging, prop forwarding, and their nesting together —
grounds `must-unit-test-business-logic` as passed.

