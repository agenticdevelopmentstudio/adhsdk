
| Check | Status | Category |
|-------|--------|----------|
| must-fully-support-screen-readers ([adc.guideline.implementing.accessibility.accessibility](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/3d970d6a-2d71-48f3-9f84-69c1d823d6e8)) | passed | Accessibility |
| must-support-keyboard-and-switch-control ([adc.guideline.implementing.accessibility.accessibility](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/3d970d6a-2d71-48f3-9f84-69c1d823d6e8)) | passed | Accessibility |
| should-separate-ui-logic-and-data ([adc.principle.separation-of-concerns](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/1357be12-5a58-4143-a570-849c114770c5)) | passed | Best Practices |
| must-unit-test-business-logic ([adc.guideline.implementing.testing.testing](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/42220186-4305-45cd-8e7d-a8d1172b6fbd)) | partial | Best Practices |
| must-use-platform-secure-storage ([adc.guideline.implementing.security.secure-storage](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/926dff1a-dc12-46a4-b8c1-bdedbc142afd)) | passed | Security |
| must-make-user-facing-strings-localizable ([adc.guideline.implementing.internationalization.localization](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/57cbdb9d-4cf7-4a39-bdd8-99d28be983ca)) | failed | Internationalization |

must-fully-support-screen-readers passes because the panel's icon-only controls carry
labels: the secure text row's copy button reads "Copy" and its eye button
"Show" or "Hide", the model picker's caret is described as "Choose a model",
and its name button takes the row's label as its title element.
must-support-keyboard-and-switch-control passes because every control in the editor and the Test
Chat is a standard field or button, the secure text row chains its field to
the copy and eye buttons in the key-view loop, and the popover model chooser
is driven from its filter field by up, down, Return and Escape.
should-separate-ui-logic-and-data passes because the panel reaches configuration
storage only through the plugin runtime's configuration store and the
provider-configurations setting. must-unit-test-business-logic is partial: vectors
001–005 and 007–009 trace to `ProviderEditorTests`,
`LLMProvidersListViewModelTests` and `PluginLoadFailuresPanelTests`, while
the Test Chat (006), the delete confirmation and rename have no tests.
must-use-platform-secure-storage passes because secret fields are written through the
configuration store's secure settings and cleared on delete.
must-make-user-facing-strings-localizable fails because the strings under Localization are
English literals.
