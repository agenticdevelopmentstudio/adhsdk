
| Check | Status | Category |
|-------|--------|----------|
| should-separate-ui-logic-and-data ([adc.principle.separation-of-concerns](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/1357be12-5a58-4143-a570-849c114770c5)) | passed | Best Practices |
| should-return-typed-errors ([adc.principle.fail-fast](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/425271ea-92b6-4df6-9a83-94795f1be377)) | passed | Best Practices |
| must-unit-test-business-logic ([adc.guideline.implementing.testing.testing](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/42220186-4305-45cd-8e7d-a8d1172b6fbd)) | partial | Best Practices |
| must-handle-documented-error-codes ([adc.guideline.implementing.networking.error-responses](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/631b7b61-985a-4f5d-9c44-2cfbfdb9091b)) | passed | Access Patterns |
| should-back-off-with-full-jitter ([adc.guideline.implementing.networking.retry-and-resilience](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/cef41f52-bfc6-4ff0-bb67-eb52521c7391)) | failed | Access Patterns |
| must-define-offline-behavior ([adc.guideline.implementing.networking.offline-and-connectivity](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/67c59594-a5dc-46f2-aa61-3436921294c7)) | failed | Access Patterns |
| should-make-operations-safe-to-repeat ([adc.principle.idempotency](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/39c2d053-006f-42c9-9db4-d991c1688024)) | partial | Reliability |
| should-validate-sanitize-escape-in-order ([adc.guideline.implementing.security.input-validation](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/4ca8a3d5-cdcc-4f74-a2ec-3a198608b419)) | partial | Security |
| should-collect-only-what-is-needed ([adc.guideline.implementing.security.privacy](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/29057cf0-a38b-4c35-8b8b-52e12bf54784)) | passed | Privacy and Data |
| must-make-user-facing-strings-localizable ([adc.guideline.implementing.internationalization.localization](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/57cbdb9d-4cf7-4a39-bdd8-99d28be983ca)) | failed | Internationalization |
| should-fail-gracefully-in-production-loudly-in-debug ([adc.principle.fail-fast](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/425271ea-92b6-4df6-9a83-94795f1be377)) | partial | Reliability |

`should-separate-ui-logic-and-data` **passed**: `EcosystemsDataSource` is a pure I/O
boundary the module never bypasses; topics compose via the
`EcosystemTopicProvider` protocol rather than subclassing or reaching into
each other's state, and the web client keeps wire shapes (`wire.ts`)
separate from the UI-facing `Ecosystem` type. `should-return-typed-errors`
**passed**: every catch on both platforms either re-maps a specific error
(`HubError.notFound`→`.empty`, `HubError.conflict`→`.validation`,
`isNotFound`→`null`, a 409→`rethrowConflict`) or wraps/rethrows
unconditionally (`HubError.wrap`) - no path silently swallows a failure.
`must-unit-test-business-logic` **partial**: vectors `ecosystems-019` through `-066`
are covered by web tests in `ecosystems.test.ts`,
`ecosystem-features.test.tsx` and `use-workspace-default-ecosystem.test.tsx`
(vectors `-052` through `-066` name their tests; `-019` through `-051` are
one test per vector). Vectors `ecosystems-067` through `-073`, which cover the
feature requirement rules, the feature manager, the hub-data predicate and the
hub-data ecosystem hooks, are derived from source and have no test of their
own. Vector `ecosystems-076` is covered by the key-builder tests in
`__tests__/workspace-bootstrap.test.ts`, and `ecosystems-077` by that
file's test "maps a feature row with no provisioned_by to provisionedBy null, never undefined". Vectors
`ecosystems-001` through `-018` describe the Apple `EcosystemsModule` and
`Ecosystem` type, which the web client has no equivalent of; they are
exercised by `EcosystemsModuleTests.swift` (root listing, manageability gate,
topic dispatch, settings save/delete, child-ecosystem recursion, create-form
validation and prefix resolution) and are `it.skip` placeholders in the web
suite, so no web test counts them. `must-handle-documented-error-codes`
**passed**: `isNotFound`/`isConflict` and `HubError.notFound`/`.conflict`
consistently distinguish "missing" from "already exists" from every other
failure on both platforms, and `ecosystemIdForSlug` explicitly rethrows a
non-404 rather than treating it as license to fall back
(ecosystems-035). `should-back-off-with-full-jitter` **failed**: no file in
either implementation retries a failed ecosystems/identifiers request -
the underlying `authedJson`'s 401-refresh-and-retry-once is a different,
cross-cutting auth concern (see [adhsdk.ingredient.data.services.auth.auth-client](cookbook:3ea9329e-5acc-4c43-b5ce-bb8c50570104)), not a retry of this
domain's own operations. `must-define-offline-behavior` **failed**: neither
implementation defines an offline-cache-first read path or a
queued-write-when-offline behavior; every operation is a live round-trip
that fails outright when the network is unavailable.
`should-make-operations-safe-to-repeat` **partial**: the feature client is idempotent on
both mutating paths - `remove` treats an already-gone row (404) as success,
and `provision` of an already-active key is a backend no-op - and
`ecosystemsApi.update`'s write is
documented as idempotent by the backend's own locked-value diff (sending
an unchanged `slug` is a no-op, per the source's `addressPatchMoves`
comment), but `create` has no idempotency key on either platform - a
client-level retry of a create (were one ever added) could not safely be
distinguished from a genuine duplicate request without one.
`should-validate-sanitize-escape-in-order` **partial**: `Slug.pattern`/`FormValidator` (Apple)
validate the slug's character set client-side, and `addressLeaf` is a
pure slice with no validation of its own by design (see Edge Cases); the
server's unique-address constraint and `id`-vs-leaf assertion are the
real authority on both platforms, which this component deliberately
relies on rather than duplicating. `should-collect-only-what-is-needed` **passed**: every
field this component reads or writes is ecosystem/product metadata, apart from
the `loginAllowedEmails` email addresses, which are contact details the owner chose to
list and are needed to decide who may sign in, and the provisioner principal id, an
opaque id. `must-make-user-facing-strings-localizable` **failed**: every
user-facing string this ingredient documents (labels, warnings, validation
messages) is fixed English with no lookup table or locale parameter on
either platform (see Localization) - a plain, honestly-reported gap, not
a hidden one. `should-fail-gracefully-in-production-loudly-in-debug` **partial**: `useApplyFeatureChange`
keeps going past a failed removal and reports it by name rather than
aborting, and `FeatureSubscriptionTier` is an open string so an unknown
tier cannot break parsing; but the feature mutation hooks accept a
nullable `ecosystemId` and send it unguarded (a known gap) (see #requirements/features-mutation-null-id-unguarded).

