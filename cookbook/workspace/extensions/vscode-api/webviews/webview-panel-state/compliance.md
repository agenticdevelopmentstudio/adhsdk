
| Check | Status | Category |
|-------|--------|----------|
| should-separate-ui-logic-and-data ([adc.principle.separation-of-concerns](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/1357be12-5a58-4143-a570-849c114770c5)) | passed | Best Practices |
| should-return-typed-errors ([adc.principle.fail-fast](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/425271ea-92b6-4df6-9a83-94795f1be377)) | passed | Best Practices |
| must-unit-test-business-logic ([adc.guideline.implementing.testing.testing](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/42220186-4305-45cd-8e7d-a8d1172b6fbd)) | passed | Best Practices |
| must-restore-state-after-interruption ([adc.guideline.implementing.ui.state-design](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/0935bc69-88a9-483e-a3c9-38447d880f45)) | passed | Reliability |
| must-detect-corrupt-data ([adc.guideline.implementing.security.input-validation](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/4ca8a3d5-cdcc-4f74-a2ec-3a198608b419)) | passed | Reliability |

`should-separate-ui-logic-and-data` passes because this file only encodes and decodes
one value's four fields; it does not resolve resource roots (that is
`WebviewPanelOptions`), build a `WKWebViewConfiguration`, or write to the
pane-state store (both `WebviewPanelViewController`'s and
`WebviewPanelSerializer`'s concerns) (`stored-shape`,
`memberwise-construction`). `should-return-typed-errors` passes because both
failure paths this file defines — `encoded()`'s UTF-8 guard and
`init(json:)`'s decode — throw rather than swallow, and neither is caught
inside this file (`utf8-encode-guarantee`, `decode-entry-point`).
`must-unit-test-business-logic` passes: `WebviewPanelStateTests.swift` exercises the
round trip, the state-carried-verbatim guarantee over seven distinct
strings, unknown-field tolerance, the missing-view-type refusal, five
distinct malformed-text inputs, and every options-defaulting path
(`round-trip-fidelity`, `state-carried-verbatim`,
`missing-options-default-safe`). `must-restore-state-after-interruption` passes because a value of
this type is exactly what lets `WebviewPanelSerializer` rebuild a panel
after the app quits and relaunches, and the source's own tests confirm the
restored value matches what was stored, including through two schema-drift
directions (`round-trip-fidelity`, `unknown-fields-ignored`,
`missing-options-default-safe`). `must-detect-corrupt-data` passes because
`init(json:)` refuses to produce a value from JSON it cannot make sense of —
an empty string, non-JSON text, truncated JSON, a JSON array, a bare string
literal, or JSON missing the one field with no safe default — rather than
returning a partially-populated or best-guess value (`malformed-text-refused`,
`missing-view-type-refused`).

