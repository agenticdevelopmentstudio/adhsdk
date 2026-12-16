
| ID | Requirements | Input | Expected |
|----|-------------|-------|----------|
| hl-001 | helper-url | host `/A/Host.app`, helper `Tool` | `/A/Host.app/Contents/Helpers/Tool.app` |
| hl-002 | installed-helpers | definition [A, B], bundle holds B only | [B] |
| hl-003 | launch-by-url | launch A | `openApplication(at: <host>/Contents/Helpers/A.app)` |
| hl-004 | launch-missing-fails | launch B, bundle lacks it | error naming `<host>/Contents/Helpers/B.app`, nothing opened |
| hl-005 | launch-no-second-copy | A already runs from its URL | no open; the running pid |
| hl-006 | launch-coalesce | two launches of A before the first finishes | one open |
| hl-007 | quit-one | A and B running; quit A | A ends, B and host run |
| hl-008 | quit-not-running | quit A, not running | nothing ended, no error |
| hl-009 | quit-all | A and B running | both end, host runs |
| hl-010 | quit-refused-reported | A ignores terminate | reported still running |
| hl-011 | quit-all-asks-first | A and B running; quit all | both asked to terminate before the wait; both end |
