
| Check | Status | Category |
|-------|--------|----------|
| should-separate-ui-logic-and-data ([adc.principle.separation-of-concerns](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/1357be12-5a58-4143-a570-849c114770c5)) | passed | best-practices |
| must-unit-test-business-logic ([adc.guideline.implementing.testing.testing](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/42220186-4305-45cd-8e7d-a8d1172b6fbd)) | failed | best-practices |
| must-not-block-main-thread ([adc.guideline.implementing.concurrency.concurrency](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/6302654b-8200-4e03-862d-4734d4960d19)) | passed | performance |

The type does one thing, holds a boolean and reports its changes, and leaves
persistence to the owner and display to the file browser view, so it meets
should-separate-ui-logic-and-data. A search of the package's tests finds no test that
constructs it, so must-unit-test-business-logic fails; the conformance vectors above are
derived from the source and no test asserts them yet. The object does no
blocking work (a property assignment and one closure call), which meets
must-not-block-main-thread.

