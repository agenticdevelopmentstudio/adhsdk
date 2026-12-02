
| Check | Status | Category |
|-------|--------|----------|
| [adc.check.best-practices.separation-of-concerns](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/5ff14706-ab76-5c69-8a69-109919512b76) | passed | best-practices |
| [adc.check.best-practices.unit-test-coverage](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/8c0c971b-350f-55ee-90ef-78b3863de437) | partial | best-practices |
| [adc.check.best-practices.explicit-error-handling](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/0813f93d-65e6-5559-8d81-422b37af430a) | passed | best-practices |
| [adc.check.security.input-sanitization](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/d7d737e1-b124-5f9a-b1c2-0ca1b96eeb8a) | passed | security |
| [adc.check.security.secure-transport](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/0a75f61f-9508-506e-b92e-0f5b29a91c95) | passed | security |
| [adc.check.performance.pagination-support](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/e29ce31a-67cb-5690-b2ca-b1065ccdaf1a) | passed | performance |
| [adc.check.performance.caching-strategy](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/3b773606-ab90-5e7d-8e96-093777dcf070) | passed | performance |

The plain calls are separate from the react-query hooks, and neither renders anything. Vitest covers every call's method, path, body and pagination, the feature-guard test, the upload's order and clean-up, the refusal code, and `putPresigned`'s headers, progress, failures and abort. A hook suite covers the reads' polling and focus re-reads and the writes' invalidation and old-slug drop, but the keys, the enabling, the no-ecosystem refusal, the files read and the `create`, `uploadFile` and `deleteFile` mutations have no test of their own, so unit-test coverage is partial. Errors are never swallowed but for the upload's clean-up delete, whose failure gives way to the PUT's error: every refusal rejects with the status-carrying error `authedJson` or `authedRequest` throws, and `isSitesFeatureOff` and `siteRefusalCode` read it by status and code. Every argument placed in a path is encoded. Requests go through the authenticated client to the backend over the hub's rewrite with `cache: "no-store"`; the upload's PUT carries no credentials to the storage origin. The lists follow the backend's cursor at its maximum page size, and the cache is keyed by tenant, polled for the lists and the open site, and invalidated as a whole on every write.

