
| Check | Status | Category |
|-------|--------|----------|
| should-follow-wai-aria-authoring-practices ([adc.guideline.implementing.accessibility.accessibility](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/3d970d6a-2d71-48f3-9f84-69c1d823d6e8)) | passed | Accessibility |
| must-fully-support-screen-readers ([adc.guideline.implementing.accessibility.accessibility](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/3d970d6a-2d71-48f3-9f84-69c1d823d6e8)) | passed | Accessibility |
| must-support-keyboard-and-switch-control ([adc.guideline.implementing.accessibility.accessibility](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/3d970d6a-2d71-48f3-9f84-69c1d823d6e8)) | passed | Accessibility |
| should-separate-ui-logic-and-data ([adc.principle.separation-of-concerns](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/1357be12-5a58-4143-a570-849c114770c5)) | passed | Best Practices |
| must-unit-test-business-logic ([adc.guideline.implementing.testing.testing](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/42220186-4305-45cd-8e7d-a8d1172b6fbd)) | passed | Best Practices |

Statuses rest on `SiteHeader.tsx` rendering a semantic `<header>` element, a `<nav>` element with an `aria-label` (defaulting to `'Site'`), and real `<a>` anchors for every navigation link — native landmarks and native anchors are screen-reader-discoverable and keyboard-focusable without additional ARIA. `should-separate-ui-logic-and-data` passes because `SiteHeader` composes the existing `NavChrome` for the drawer/burger behavior and only adds its own bar/wordmark/action layout, rather than reimplementing navigation chrome. `must-unit-test-business-logic` passes because `site-header.test.tsx` imports `SiteHeader` directly and asserts on brand/nav/action rendering, the `bar='nav'`/`'drawer'` variants (including that no inline link row renders under `bar="drawer"`), and on the text of the `flow.css` rules that centre the wordmark and hide the action below the breakpoint and keep the bar from being fixed. It does not evaluate media queries in a browser, so the breakpoint behavior itself is covered by the real-browser vectors only.

