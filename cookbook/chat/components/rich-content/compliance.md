
| Check | Status | Category |
|-------|--------|----------|
| should-validate-sanitize-escape-in-order ([adc.guideline.implementing.security.input-validation](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/4ca8a3d5-cdcc-4f74-a2ec-3a198608b419)) | partial | Security |
| must-fully-support-screen-readers ([adc.guideline.implementing.accessibility.accessibility](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/3d970d6a-2d71-48f3-9f84-69c1d823d6e8)) | passed | Accessibility |
| must-support-keyboard-and-switch-control ([adc.guideline.implementing.accessibility.accessibility](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/3d970d6a-2d71-48f3-9f84-69c1d823d6e8)) | passed | Accessibility |
| should-follow-wai-aria-authoring-practices ([adc.guideline.implementing.accessibility.accessibility](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/3d970d6a-2d71-48f3-9f84-69c1d823d6e8)) | passed | Accessibility |
| must-disclose-third-party-sharing ([adc.guideline.implementing.security.privacy](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/29057cf0-a38b-4c35-8b8b-52e12bf54784)) | partial | Privacy & Data |
| should-separate-ui-logic-and-data ([adc.principle.separation-of-concerns](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/1357be12-5a58-4143-a570-849c114770c5)) | passed | Best Practices |
| must-unit-test-business-logic ([adc.guideline.implementing.testing.testing](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/42220186-4305-45cd-8e7d-a8d1172b6fbd)) | passed | Best Practices |

Security is partial because the allowlist governs only the written scheme: relative hrefs and malformed-but-parseable strings such as `ht!tp://invalid` pass through (see the Edge Cases and the last Design Decision). The Accessibility statuses rest on the native `<a>`/`<img>` elements shown in `RichContent.tsx`, which need no extra ARIA or keyboard wiring. The Privacy & Data status is partial because loading an image from an arbitrary `src` is standard, undisclosed browser behavior the component does not gate (see **Image-fetch exposure** under Privacy). The security-critical `safeHref()` scheme allowlist is a standalone, independently testable function rather than logic tangled into the JSX (should-separate-ui-logic-and-data passed); `RichContent.test.tsx` directly exercises both the image-gating behavior and the `safeHref` protocol allowlist, including the `javascript:` rejection (must-unit-test-business-logic passed); it covers vectors rich-content-002, 004, 010, 011 and 012.

