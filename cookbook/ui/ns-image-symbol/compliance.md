
| Check | Status | Category |
|-------|--------|----------|
| should-separate-ui-logic-and-data ([adc.principle.separation-of-concerns](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/1357be12-5a58-4143-a570-849c114770c5)) | passed | Best Practices |
| must-unit-test-business-logic ([adc.guideline.implementing.testing.testing](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/42220186-4305-45cd-8e7d-a8d1172b6fbd)) | passed | Best Practices |
| should-return-typed-errors ([adc.principle.fail-fast](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/425271ea-92b6-4df6-9a83-94795f1be377)) | partial | Best Practices |
| should-fail-gracefully-in-production-loudly-in-debug ([adc.principle.fail-fast](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/425271ea-92b6-4df6-9a83-94795f1be377)) | passed | Reliability |

should-separate-ui-logic-and-data is passed: the extension has one job, converting a name to an image that always exists, and holds no state or view code. must-unit-test-business-logic is passed: `NSImageSymbolTests.swift` in `AgenticDeveloperHubSDKCoreUITests` has two tests, one for a known symbol keeping its description and one for an unknown symbol yielding a 16 by 16 template image that keeps its description. should-return-typed-errors is partial because the one failure path is handled deliberately but silently, with no diagnostic (see Design Decisions). should-fail-gracefully-in-production-loudly-in-debug is passed because no input name, including an empty or misspelled one, can crash the lookup.

