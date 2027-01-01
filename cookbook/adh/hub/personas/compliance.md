
| Check | Status | Category |
|-------|--------|----------|
| should-separate-ui-logic-and-data ([adc.principle.separation-of-concerns](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/1357be12-5a58-4143-a570-849c114770c5)) | passed | Best Practices |
| must-unit-test-business-logic ([adc.guideline.implementing.testing.testing](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/42220186-4305-45cd-8e7d-a8d1172b6fbd)) | partial | Best Practices |
| should-enforce-all-access-control-server-side ([adc.guideline.implementing.security.authorization](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/2609037a-fb89-4b49-88b0-7e4295e5d6f6)) | passed | Security |
| must-handle-documented-error-codes ([adc.guideline.implementing.networking.error-responses](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/631b7b61-985a-4f5d-9c44-2cfbfdb9091b)) | partial | Access Patterns |
| must-degrade-gracefully ([adc.guideline.implementing.networking.offline-and-connectivity](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/67c59594-a5dc-46f2-aa61-3436921294c7)) | passed | Reliability |
| must-paginate-collection-endpoints ([adc.guideline.implementing.networking.pagination](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/49acdf9f-e4cb-4492-a620-809438eefb37)) | partial | Access Patterns |

`should-separate-ui-logic-and-data` passes: `PersonasDataSource`/`PersonasModels` hold no UI code and
`PersonasModule` holds no transport code (it depends on the injected data source); the web's
`wire.ts`/`fields.ts`/`chat-status.ts`/`canned.ts` are pure data/logic modules with, per their own
top comments, zero React or network code. `must-unit-test-business-logic` is `partial`: `PersonasModule` is
thoroughly covered by `PersonasModuleTests.swift`, and `canned.ts`/`chat-status.ts`/
`demo-preview.ts`/`fields.ts`/`personas.ts`/`special-interests.ts` each have a matching
`__tests__/*.test.ts` file — but `persona-abilities.ts`, `persona-user-tools.ts`, and `wire.ts`
have no dedicated test file in this checkout. `__tests__/conformance-vectors.test.ts` has one
test for each of fourteen of the table's twenty-four conformance vectors: the four web-side
vectors (demo eligibility and chat-status parsing and resolution) pass, and the ten
Swift-only vectors (`testRootLevelListsPersonas` through `testPersonaDecodesFromWebJSON`) are
skipped there because the web package has no facet-navigation module or Codable decode, and are
covered by `PersonasModuleTests.swift`. Of the ten phase 8 vectors, four are covered by tests in the web
personas feature package: the re-export identity and key value (`reexports.test.ts`) and the
editor's availability filter, switched-off current model and save-keeps-model (`PersonaEditor.test.tsx`,
describe "PersonaEditor model availability"). Six have no test yet, so this surface is
untested: `services.setModelAvailability` (request, returned service, and failure status), the
`ModelInfo` `available`/`offered` defaults, including the bare-string read, whose nearest existing
test asserts neither flag, and the editor's disabled model select. `should-enforce-all-access-control-server-side` passes: every grant
surface (`personaMayActApi`, `personaToolsApi`, `personaUserToolsApi`, `personaApprovalsApi`)
defers the actual authorization decision to the server and the client contains no local
permission check; `interestDocumentsApi`'s act-as-persona header is likewise checked by the
server's bucket ACL, not the client. `must-handle-documented-error-codes` is `partial`: `PersonasModule`
documents and tests one specific case (`HubError.notFound` on `child(for:)` becomes `.empty`),
but every other failure — on both platforms — propagates as a generic wrapped/thrown error with
no further per-status-code handling in these sources. `must-degrade-gracefully` passes: unsupported
facets render a documented, tested notice (`FormDetails.unavailableMessage`) rather than a broken
form or a crash, and `canDemoChat`/`parseChatStatus`/`resolveChatStatus` are all documented as
never throwing on malformed input, degrading to `false`/empty/default instead. `must-paginate-collection-endpoints`
is `partial`: `interestDocumentsApi.list` reads every page of the /v1 list, and `api.templates` fetches
one explicit, documented max-size page (`pageSize=100`).

