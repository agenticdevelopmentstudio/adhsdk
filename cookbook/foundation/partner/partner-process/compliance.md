
| Check | Status | Category |
|-------|--------|----------|
| should-separate-ui-logic-and-data ([adc.principle.separation-of-concerns](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/1357be12-5a58-4143-a570-849c114770c5)) | passed | Best Practices |
| must-unit-test-business-logic ([adc.guideline.implementing.testing.testing](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/42220186-4305-45cd-8e7d-a8d1172b6fbd)) | passed | Best Practices |
| should-retry-transient-failures ([adc.guideline.implementing.networking.retry-and-resilience](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/cef41f52-bfc6-4ff0-bb67-eb52521c7391)) | partial | Reliability |

`should-separate-ui-logic-and-data` passes because spawning, framing and pipes are the `SubprocessChannel`'s, line decoding is `ClaudeStreamMessage`'s and launch arguments are `PartnerProcessConfiguration`'s; this type only joins them. `must-unit-test-business-logic` passes: `PartnerProcessConformanceTests` runs real processes (`/bin/cat`, `/bin/echo`, `/bin/sh`) and covers all 12 vectors, including send-before-start, start-once, launch failure, terminate-unstarted, the stderr text, ordering, environment replacement and buffering. `should-retry-transient-failures` is partial: a read error ends the stream with a debug log only, and nothing restarts the process.

