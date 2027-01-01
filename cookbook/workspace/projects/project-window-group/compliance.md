
| Check | Status | Category |
|-------|--------|----------|
| should-separate-ui-logic-and-data ([adc.principle.separation-of-concerns](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/1357be12-5a58-4143-a570-849c114770c5)) | passed | best-practices |
| must-unit-test-business-logic ([adc.guideline.implementing.testing.testing](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/42220186-4305-45cd-8e7d-a8d1172b6fbd)) | failed | best-practices |
| must-detect-corrupt-data ([adc.guideline.implementing.security.input-validation](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/4ca8a3d5-cdcc-4f74-a2ec-3a198608b419)) | partial | reliability |
| must-make-user-facing-strings-localizable ([adc.guideline.implementing.internationalization.localization](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/57cbdb9d-4cf7-4a39-bdd8-99d28be983ca)) | failed | internationalization |

The group holds list, selection and panel state and leaves windows, shelf
drawing and persistence to other types, so it meets should-separate-ui-logic-and-data. A
search of the package's tests finds none that construct `ProjectWindowGroup`
or `ProjectShelfPanel`, so unit-test coverage fails and the vectors above are
unasserted. The list, selection and persisted state can disagree because
the group itself does not check that the selected id is in the list (the
requirement `selection-not-validated`); the window manager repairs a persisted
selection on restore, so data integrity is partial. The tooltip titles and
placeholders are English literals, so must-make-user-facing-strings-localizable fails.

