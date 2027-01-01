
| Check | Status | Category |
|-------|--------|----------|
| should-enforce-all-access-control-server-side ([adc.guideline.implementing.security.authorization](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/2609037a-fb89-4b49-88b0-7e4295e5d6f6)) | passed | Security |
| should-validate-sanitize-escape-in-order ([adc.guideline.implementing.security.input-validation](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/4ca8a3d5-cdcc-4f74-a2ec-3a198608b419)) | passed | Security |
| must-not-log-pii ([adc.guideline.implementing.security.sensitive-data](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/22f1ca04-2d1d-4faf-8bf0-c6abcd60802c)) | passed | Security |
| should-separate-ui-logic-and-data ([adc.principle.separation-of-concerns](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/1357be12-5a58-4143-a570-849c114770c5)) | passed | Best Practices |
| must-unit-test-business-logic ([adc.guideline.implementing.testing.testing](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/42220186-4305-45cd-8e7d-a8d1172b6fbd)) | passed | Best Practices |
| should-return-typed-errors ([adc.principle.fail-fast](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/425271ea-92b6-4df6-9a83-94795f1be377)) | partial | Best Practices |

`should-enforce-all-access-control-server-side` passes: both fail-closed layers
(`mcp-registers-tier-set-only`, `mcp-handler-recheck`) resolve tier
entirely server-side from `c.get('tier')`, upstream of these three files;
no tool trusts a client-supplied role or tier value. `should-validate-sanitize-escape-in-order`
passes: every write tool's argument is parsed through its zod schema
before reaching a store call, and no tool interpolates a string argument
into a query, shell command, or rendered markup — arguments flow only into
typed store-function parameters. `must-not-log-pii` passes trivially — per
Logging, there is no log output in these three files to leak anything
into. `should-separate-ui-logic-and-data` passes: `route.ts` owns transport mounting
and the DNS-rebinding/host-allowlist concern, `server.ts` owns server
construction and the fail-closed authorization gate, and `tools.ts` owns
the tool catalog and its REST-parity delegation, with every actual
store/service operation living in files outside this recipe entirely.
`must-unit-test-business-logic` passes: `mcp.int.test.ts` exercises the transport's
auth boundary, tier-based tool visibility, the success/failure envelope,
and both fail-closed refusal shapes; `mcp-deploy-tools.int.test.ts` covers
the deploy-project re-verification fix; `board-route.test.ts`'s MCP
`describe` block covers `get_problems`/`get_issue` parity with `GET /board`,
including the Task-14 stale-ledger regression. `should-return-typed-errors` is
`partial`: every thrown `execute()` error is caught and converted to a
typed `execution_error` envelope, never silently swallowed — but a
malformed JSON `POST` body is caught and discarded
(`.catch(() => undefined)`) with no signal distinguishing it from a
bodyless `GET`/`DELETE` request, so that one specific failure mode
produces no error of its own at this layer (see Edge Cases).

