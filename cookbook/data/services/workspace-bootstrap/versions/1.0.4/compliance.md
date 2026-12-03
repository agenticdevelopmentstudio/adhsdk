
| Check | Status | Category |
|-------|--------|----------|
| [adc.check.best-practices.separation-of-concerns](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/5ff14706-ab76-5c69-8a69-109919512b76) | passed | Best Practices |
| [adc.check.best-practices.unit-test-coverage](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/8c0c971b-350f-55ee-90ef-78b3863de437) | partial | Best Practices |
| [adc.check.best-practices.explicit-error-handling](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/0813f93d-65e6-5559-8d81-422b37af430a) | partial | Best Practices |
| [adc.check.access-patterns.timeout-configuration](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/dc15eb62-a72c-5b09-b9e7-c1bed983f499) | failed | Access Patterns |
| [adc.check.access-patterns.retry-with-backoff](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/bcb17bfe-d2d6-53f3-b2af-06b7eea3da61) | failed | Access Patterns |
| [adc.check.security.secure-transport](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/0a75f61f-9508-506e-b92e-0f5b29a91c95) | partial | Security |
| [adc.check.privacy-and-data.data-minimization](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/991d2adb-3f9a-524d-8218-529592614159) | passed | Privacy and Data |

`separation-of-concerns` passes: the module holds only the wire types, the pure mapping and the one fetch; transport, case mapping and the feature and catalog row mappers come from `http`, `v1-case` and `ecosystems/ecosystem-features`, and the cache keys it must agree with are built in the hook modules. `unit-test-coverage` is partial: `workspace-bootstrap.test.ts` covers the request path, the full mapping, the null cases and the key builders, but no test asserts the `canManage` default, an empty array versus `null`, omitted ecosystem ids, or an error status. `explicit-error-handling` is partial: failures reach the caller through the rejected promise, but a malformed body surfaces as a bare `TypeError` rather than a described error. `timeout-configuration` and `retry-with-backoff` fail: the component sets neither, and the request layer it calls is not part of this component's sources. `secure-transport` is partial: the component sends an authenticated GET on a relative `/api` path and leaves scheme and certificate handling to the shared request layer. `data-minimization` passes: the component reads one route and keeps nothing.

