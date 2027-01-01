
**Decision**: Hide the banner from assistive technology via `aria-hidden="true"`, treating the development-preview message as a decorative, visual-only notice rather than information all users must receive.
**Rationale**: The container also sets `pointer-events: none` and is styled as a rotated ribbon/badge — evidence it is meant as passive visual chrome, not an interactive or critical alert. If the development status is later judged semantically important to all users, `aria-hidden` should be removed and an appropriate role (e.g. `role="status"`) added instead.
**Approved**: pending

**Overflow of long text**

**Decision**: The banner does not wrap or truncate long text; the message stays on one line and overflows the container.
**Rationale**: The source sets `white-space: nowrap` with no maximum width or ellipsis, and no source comment says whether overflow is intended, so this records the current behavior until it is approved (it is why `text-expansion-tolerance` is failed in Compliance).
**Approved**: pending## Compliance

| Check | Status | Category |
|-------|--------|----------|
| should-use-dynamic-type-throughout ([adc.guideline.implementing.accessibility.dynamic-type](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/9dae85c5-85ff-4dd1-9bc4-5e923452dba8)) | passed | Accessibility |
| must-meet-wcag-aa-contrast ([adc.guideline.implementing.accessibility.accessibility](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/3d970d6a-2d71-48f3-9f84-69c1d823d6e8)) | partial | Accessibility |
| should-follow-wai-aria-authoring-practices ([adc.guideline.implementing.accessibility.accessibility](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/3d970d6a-2d71-48f3-9f84-69c1d823d6e8)) | passed | Accessibility |
| must-make-user-facing-strings-localizable ([adc.guideline.implementing.internationalization.localization](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/57cbdb9d-4cf7-4a39-bdd8-99d28be983ca)) | failed | Internationalization |
| should-store-in-platform-resource-files ([adc.guideline.implementing.internationalization.localization](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/57cbdb9d-4cf7-4a39-bdd8-99d28be983ca)) | partial | Internationalization |
| must-support-full-unicode ([adc.guideline.implementing.internationalization.localization](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/57cbdb9d-4cf7-4a39-bdd8-99d28be983ca)) | passed | Internationalization |
| must-tolerate-text-expansion ([adc.guideline.implementing.internationalization.localization](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/57cbdb9d-4cf7-4a39-bdd8-99d28be983ca)) | failed | Internationalization |
| should-separate-ui-logic-and-data ([adc.principle.separation-of-concerns](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/1357be12-5a58-4143-a570-849c114770c5)) | passed | Best Practices |
| must-unit-test-business-logic ([adc.guideline.implementing.testing.testing](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/42220186-4305-45cd-8e7d-a8d1172b6fbd)) | failed | Best Practices |

Statuses rest on `DevBanner.tsx` and `dev-banner.css`: font-size is set in `rem` (scales with root size), the default message is a hardcoded string literal with no key/resource lookup, the container renders arbitrary text as a plain JSX text node, and `white-space: nowrap` with no truncation means longer or translated text can overflow rather than wrap; the background is semi-transparent (`rgba(12, 12, 15, 0.4)`), so contrast against arbitrary underlying page content cannot be guaranteed, and `aria-hidden` is applied to a `pointer-events: none` decorative element. `separation-of-concerns` passes because `DevBanner.tsx` only joins classes and renders a static message with no business logic; `unit-test-coverage` fails because no test file exercises `DevBanner`.

