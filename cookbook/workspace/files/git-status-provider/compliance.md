
| Check | Status | Category |
|-------|--------|----------|
| should-separate-ui-logic-and-data ([adc.principle.separation-of-concerns](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/1357be12-5a58-4143-a570-849c114770c5)) | passed | Best Practices |
| must-unit-test-business-logic ([adc.guideline.implementing.testing.testing](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/42220186-4305-45cd-8e7d-a8d1172b6fbd)) | partial | Best Practices |
| should-return-typed-errors ([adc.principle.fail-fast](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/425271ea-92b6-4df6-9a83-94795f1be377)) | passed | Best Practices |
| must-degrade-gracefully ([adc.guideline.implementing.networking.offline-and-connectivity](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/67c59594-a5dc-46f2-aa61-3436921294c7)) | passed | Reliability |
| should-retry-transient-failures ([adc.guideline.implementing.networking.retry-and-resilience](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/cef41f52-bfc6-4ff0-bb67-eb52521c7391)) | partial | Reliability |
| must-not-log-pii ([adc.guideline.implementing.security.sensitive-data](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/22f1ca04-2d1d-4faf-8bf0-c6abcd60802c)) | passed | Security |

Notes: should-separate-ui-logic-and-data passes because `GitStatusProvider` delegates
status computation entirely to `client.status(in:)`/`GitStatus.parse` and
delegates nothing about presentation to itself; the color mapping lives in
its own extension, independent of the broadcaster. must-unit-test-business-logic is
partial because `GitStatusProviderRefreshTests.swift` exercises the three
core delivery paths (main-thread broadcast, unavailable-on-failure,
drop-stops-delivery) but has no test for the coalescing/queued-refresh path
(`coalesced-overlap`, `bounded-burst-cost`) or for `GitFileStatus+Color`'s
mapping at all. should-return-typed-errors passes because every throw site in
`load` is caught and mapped onto `GitStatusRefreshResult.unavailable`, with
cancellation handled as its own branch rather than falling through the
generic catch. must-degrade-gracefully passes because a failed status check
reports `.unavailable` rather than crashing or substituting an empty status,
letting a consumer keep its last-good badges. should-retry-transient-failures is partial
because `GitStatusProvider` itself performs no retry or backoff after a
failure — recovery depends entirely on some caller invoking `refresh()`
again (an FSEvents burst, a menu command), not on anything this file does on
its own. must-not-log-pii passes because the failure branch is built from
`logDescription` (or the error's type name), explicitly never from
`error.localizedDescription` or `GitClientError.commandFailed`'s raw
`standardError` text.

