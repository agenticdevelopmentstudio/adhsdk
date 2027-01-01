
| Check | Status | Category |
|-------|--------|----------|
| must-unit-test-business-logic ([adc.guideline.implementing.testing.testing](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/42220186-4305-45cd-8e7d-a8d1172b6fbd)) | passed | best-practices |
| should-separate-ui-logic-and-data ([adc.principle.separation-of-concerns](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/1357be12-5a58-4143-a570-849c114770c5)) | passed | best-practices |

**Unit Test Coverage**: `use-activity-history.dom.test.tsx` beside the hook covers disabled fetching, paging from the live tail's oldest row, the `before`/`beforeId` cursor pair, de-duplication, the MAX_AUTOPAGE_FETCHES budget, discarding history on disable, dropping a page that lands after a discard, error reporting without exhaustion, clearing the error on the next attempt, keeping the cursor after a failure, the shed-absorption guards (paged-only, OLD-end only, never `progress`, empty window as outage), and incoming-copy-wins replacement. The tests isolate the network by stubbing the global `fetch` that the default `useStatusApi()` client calls.

**Separation of Concerns**: The hook separates state management (useState for render-driven fields, useRef for stable-identity closures), side effects (shed absorption useEffect, cleanup on unmount), networking (fetch, timeout, abort), and data transformation (merge, sort). Each concern is addressable independently; a port can replace the networking layer without touching state logic.

