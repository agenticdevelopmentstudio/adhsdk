
| Check | Status | Category |
|-------|--------|----------|
| [adc.check.best-practices.separation-of-concerns](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/5ff14706-ab76-5c69-8a69-109919512b76) | passed | best-practices |
| [adc.check.best-practices.unit-test-coverage](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/8c0c971b-350f-55ee-90ef-78b3863de437) | failed | best-practices |
| [adc.check.accessibility.keyboard-navigable](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/56755f54-b31f-59aa-a77d-eeb0cd87731a) | passed | accessibility |
| [adc.check.accessibility.focus-management](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/eec52703-a32a-5dee-b763-59a3bac826ea) | passed | accessibility |
| [adc.check.accessibility.screen-reader-support](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/0720ed85-3747-546a-b2ed-6a909f44dd43) | partial | accessibility |
| [adc.check.accessibility.contrast-ratio](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/a344a531-d87a-5c07-9e1d-747f8105bafa) | partial | accessibility |
| [adc.check.accessibility.touch-target-size](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/5b4e41dc-8362-5dad-aa80-f1b5500ed1f2) | partial | accessibility |
| [adc.check.internationalization.no-hardcoded-strings](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/c8f9f270-e8cb-57b9-a48f-296d6f260b3a) | partial | internationalization |
| [adc.check.user-safety.safe-defaults](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/dd43bec7-e292-559a-81e3-c0cf59156abe) | passed | user-safety |

Statuses rest on `typed-confirm-dialog.tsx`. Separation-of-concerns is passed because the component owns only the typing, armed rule, busy lock and failure line, takes every string and the action from the caller, and composes the shared dialog, button, input, label and error components. Unit-test-coverage is failed because no test file sits beside the source or elsewhere in the UI package, so every vector above is derived from the code, not from an assertion. Keyboard-navigable and focus-management are passed because the controls are the shared native button and input, the input takes focus on open, and Escape and the × close the dialog through the shared dialog's keyboard handling. Screen-reader-support is partial because the input is labelled and the failure line has the alert role, but no live region announces the running state (the open question on `busy-announcement`). Contrast-ratio and touch-target-size are partial because the source relies on theme tokens and the small button size and cannot show their values (the open questions on `contrast` and `target-size`). No-hardcoded-strings is partial because every label is a prop except "Cancel" (the open question on `cancel-label`). Safe-defaults is passed because the button starts disabled, an empty `confirmValue` never arms it, and the show-label option defaults to off without affecting the match.

