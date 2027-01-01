
| Check | Status | Category |
|-------|--------|----------|
| should-separate-ui-logic-and-data ([adc.principle.separation-of-concerns](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/1357be12-5a58-4143-a570-849c114770c5)) | passed | Best Practices |
| must-unit-test-business-logic ([adc.guideline.implementing.testing.testing](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/42220186-4305-45cd-8e7d-a8d1172b6fbd)) | passed | Best Practices |
| must-stay-quiet-when-idle ([adc.guideline.implementing.concurrency.concurrency](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/6302654b-8200-4e03-862d-4734d4960d19)) | partial | Performance |
| should-emit-health-metrics ([adc.guideline.implementing.observability.logging](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/0f0c1da3-1c53-417b-890d-0259d7513c65)) | failed | Reliability |

Notes: should-separate-ui-logic-and-data passes because the `SystemMemoryMonitoring` protocol is the injectable seam consumers such as `LocalInferenceGuard` depend on, keeping the concrete `DispatchSourceMemoryPressure`/`NSLock` plumbing behind that protocol so a test or alternate host can substitute a fixed value. must-unit-test-business-logic passes because `SystemMemoryMonitorTests.swift` exercises `level(for:)`'s precedence rules directly and constructs a live monitor to check `physicalRAM`. must-stay-quiet-when-idle is partial because the shared `.shared` singleton itself is cheap at idle, but `init()` remains public and unconstrained with no `deinit` or `source.cancel()`, so each additional ad hoc instance accumulates its own `DispatchQueue` and `DispatchSourceMemoryPressure` for as long as it is retained, per the "Repeated construction" edge case. should-emit-health-metrics fails because `SystemMemoryMonitor.shared` is a process-lifetime component that contains no `Logger`, `print`, or other logging call of its own — its pressure state is only ever exposed passively to a caller that reads `pressureLevel`.

