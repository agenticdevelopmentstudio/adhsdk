
| Check | Status | Category |
|-------|--------|----------|
| should-separate-ui-logic-and-data ([adc.principle.separation-of-concerns](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/1357be12-5a58-4143-a570-849c114770c5)) | passed | Best Practices |
| must-unit-test-business-logic ([adc.guideline.implementing.testing.testing](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/42220186-4305-45cd-8e7d-a8d1172b6fbd)) | partial | Best Practices |
| should-return-typed-errors ([adc.principle.fail-fast](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/425271ea-92b6-4df6-9a83-94795f1be377)) | passed | Best Practices |
| must-stay-quiet-when-idle ([adc.guideline.implementing.concurrency.concurrency](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/6302654b-8200-4e03-862d-4734d4960d19)) | partial | Performance |
| must-reconnect-with-backoff ([adc.guideline.implementing.networking.real-time-communication](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/2e317c68-384d-46b8-b3b3-0bcc6602e545)) | passed | Access Patterns |
| must-define-offline-behavior ([adc.guideline.implementing.networking.offline-and-connectivity](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/67c59594-a5dc-46f2-aa61-3436921294c7)) | passed | Access Patterns |

Each source does one job behind the one-member `SyncTriggerSource` protocol, and the engine depends only on that protocol. `TriggerSourceTests` covers periodic ticking, periodic stop and deinit teardown, manual firing, and connectivity stop, but not the connectivity transition logic, which needs an injectable path monitor to test; coverage is therefore partial. The only error any source can meet is sleep cancellation, which the periodic loop discards and then acts on through its cancellation check. Resource efficiency is partial because a zero or negative periodic interval spins a tight loop into an unbounded buffer, and a connectivity source released without `stop()` gets no explicit monitor cancellation. The connectivity source is the engine's reconnection signal, and while offline the sources simply stop producing reconnection kicks rather than failing.

