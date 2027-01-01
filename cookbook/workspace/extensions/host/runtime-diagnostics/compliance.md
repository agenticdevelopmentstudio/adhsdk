
| Check | Status | Category |
|-------|--------|----------|
| should-separate-ui-logic-and-data ([adc.principle.separation-of-concerns](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/1357be12-5a58-4143-a570-849c114770c5)) | passed | Best Practices |
| must-unit-test-business-logic ([adc.guideline.implementing.testing.testing](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/42220186-4305-45cd-8e7d-a8d1172b6fbd)) | passed | Best Practices |
| must-not-log-pii ([adc.guideline.implementing.security.sensitive-data](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/22f1ca04-2d1d-4faf-8bf0-c6abcd60802c)) | passed | Security |
| should-emit-health-metrics ([adc.guideline.implementing.observability.logging](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/0f0c1da3-1c53-417b-890d-0259d7513c65)) | partial | Reliability |
| must-stay-quiet-when-idle ([adc.guideline.implementing.concurrency.concurrency](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/6302654b-8200-4e03-862d-4734d4960d19)) | partial | Performance |

Notes: should-separate-ui-logic-and-data passes because `JITAvailability` and
`UpstreamDivergence` are self-contained value types with no dependency on
any UI or infrastructure layer, and `UpstreamDivergenceLedger` exposes only
`hits`, `hits(for:)`, and `hitsPublisher` as its seam — a consumer such as
the Language Servers settings panel never touches its `NSLock` or
dictionary directly, and every recorder depends on the concrete
`UpstreamDivergenceLedger` type through constructor injection defaulting to
`.shared`, never a bare global function. must-unit-test-business-logic passes because
`JITAvailabilityTests.swift` exercises every `isHardenedRuntime`/`hasJITEntitlement`
combination and the memoization/stability of `current`/`probe()`, and
`UpstreamDivergenceLedgerTests.swift` plus `UpstreamDivergenceCatalogueTests`
exercise accumulation, row keying, sorting, filtering, publishing, clearing,
non-positive counts, 200-way concurrent recording, and every catalogue
invariant. must-not-log-pii passes because the only strings either type
logs are the fixed `diagnosis` prose and, in the ledger, the divergence's
`id` and its fixed `ourBehaviour` catalogue text, plus a caller-supplied
`detail` that the source's own doc comment restricts to a document URI or
server name — never a credential, token, or document's contents.
should-emit-health-metrics is partial because both types log only on a state
transition — `JITAvailability` at most once per process, the ledger only on
a key's first-ever hit — with nothing emitted on any periodic cadence, so a
monitoring system reading logs alone cannot distinguish "still healthy" from
"never checked since the last transition." must-stay-quiet-when-idle is partial
because, while both types are cheap at idle, `UpstreamDivergenceLedger` has
no eviction policy or row cap (see the "Unbounded ledger growth" edge case
and its Design Decisions entry), so a long session touching many distinct
documents grows `rows` without bound until an explicit `clear()`.

