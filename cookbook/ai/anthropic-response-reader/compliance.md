
| Check | Status | Category |
|-------|--------|----------|
| should-separate-ui-logic-and-data ([adc.principle.separation-of-concerns](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/1357be12-5a58-4143-a570-849c114770c5)) | passed | Best Practices |
| must-unit-test-business-logic ([adc.guideline.implementing.testing.testing](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/42220186-4305-45cd-8e7d-a8d1172b6fbd)) | partial | Best Practices |
| should-return-typed-errors ([adc.principle.fail-fast](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/425271ea-92b6-4df6-9a83-94795f1be377)) | partial | Best Practices |
| should-collect-only-what-is-needed ([adc.guideline.implementing.security.privacy](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/29057cf0-a38b-4c35-8b8b-52e12bf54784)) | passed | Privacy and Data |

`should-separate-ui-logic-and-data` passes because the reader only extracts fields; transport, relaying and recording live elsewhere. `must-unit-test-business-logic` is partial because `AnthropicResponseReaderTests` covers byte-wise streaming, CRLF, whole JSON, garbage in both modes and the JSON size limit, but not the final-line flush, the streaming line cap, the integer-only usage rule or error bodies. `should-return-typed-errors` is partial because the reader deliberately signals no failure at all: that is its documented contract ("never throws"), so a malformed body is indistinguishable from an absent field. `should-collect-only-what-is-needed` passes because only six fields are retained.

