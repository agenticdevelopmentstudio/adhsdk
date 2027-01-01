
| Check | Status | Category |
|---|---|---|
| must-fully-support-screen-readers ([adc.guideline.implementing.accessibility.accessibility](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/3d970d6a-2d71-48f3-9f84-69c1d823d6e8)) | passed | Accessibility |
| must-support-keyboard-and-switch-control ([adc.guideline.implementing.accessibility.accessibility](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/3d970d6a-2d71-48f3-9f84-69c1d823d6e8)) | passed | Accessibility |
| must-trap-focus-in-modals ([adc.guideline.implementing.accessibility.accessibility](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/3d970d6a-2d71-48f3-9f84-69c1d823d6e8)) | passed | Accessibility |
| should-follow-wai-aria-authoring-practices ([adc.guideline.implementing.accessibility.accessibility](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/3d970d6a-2d71-48f3-9f84-69c1d823d6e8)) | passed | Accessibility |
| must-make-user-facing-strings-localizable ([adc.guideline.implementing.internationalization.localization](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/57cbdb9d-4cf7-4a39-bdd8-99d28be983ca)) | failed | Internationalization |
| should-separate-ui-logic-and-data ([adc.principle.separation-of-concerns](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/1357be12-5a58-4143-a570-849c114770c5)) | passed | Best Practices |
| must-unit-test-business-logic ([adc.guideline.implementing.testing.testing](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/42220186-4305-45cd-8e7d-a8d1172b6fbd)) | passed | Best Practices |

The trigger's `aria-label="Markdown quick reference"` and the semantic `<dl>`
come from `SyntaxQuickReference`; the shared `Popover` primitive supplies the
`aria-expanded`/`aria-controls` wiring and the Escape and outside-click
dismissal — the source shows nothing that would make any of these `partial` or
`failed`. `must-make-user-facing-strings-localizable` is `failed` because the title, aria-label,
default trigger text, and all nine row labels are fixed English strings with
no override or localization path from this component. `should-separate-ui-logic-and-data`
passes because `MarkdownQuickReference` only supplies the markdown-specific
`MARKDOWN_SYNTAX` entries and props to the shared `SyntaxQuickReference` shell,
with no popover, dismissal, or rendering logic of its own. `must-unit-test-business-logic`
is `passed` because `markdownQuickReference.test.tsx` has a passing test for each of T1 to T7: the collapsed default, the open list, Escape and outside-click dismissal with focus restore, the custom trigger label, keyboard activation and `side`/`align` forwarding.
