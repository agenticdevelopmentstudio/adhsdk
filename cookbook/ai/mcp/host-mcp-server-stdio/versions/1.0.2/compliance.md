
| Check | Status | Category |
|-------|--------|----------|
| should-separate-ui-logic-and-data ([adc.principle.separation-of-concerns](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/1357be12-5a58-4143-a570-849c114770c5)) | passed | best-practices |
| must-unit-test-business-logic ([adc.guideline.implementing.testing.testing](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/42220186-4305-45cd-8e7d-a8d1172b6fbd)) | partial | best-practices |
| must-leave-consistent-state-on-timeout ([adc.guideline.implementing.networking.timeouts](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/c3883e6e-3bce-4bb9-a3be-61509a139288)) | passed | reliability |
| must-degrade-gracefully ([adc.guideline.implementing.networking.offline-and-connectivity](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/67c59594-a5dc-46f2-aa61-3436921294c7)) | partial | reliability |

The drain logic sits in an extension and a transport wrapper, apart from routing in `HostMCPServer`. `HostMCPServerDrainTests` and `HostMCPServerStdioConformanceTests` cover every vector except host-mcp-server-stdio-015 (the drain warning line, skipped because the `Logger` cannot be captured in a unit test) and host-mcp-server-stdio-016 (`serveStdio()`, skipped because it reads the real process stdin and writes the real stdout). Coverage is therefore partial. The deadline bounds the wait and a missed reply is logged, so timeout handling passes. On a timeout the late replies are dropped with a warning, a degraded but surfaced result, so graceful degradation is partial.

