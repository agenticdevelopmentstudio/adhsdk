
| Check | Status | Category |
|-------|--------|----------|
| should-separate-ui-logic-and-data ([adc.principle.separation-of-concerns](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/1357be12-5a58-4143-a570-849c114770c5)) | passed | Best Practices |
| must-unit-test-business-logic ([adc.guideline.implementing.testing.testing](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/42220186-4305-45cd-8e7d-a8d1172b6fbd)) | passed | Best Practices |
| should-return-typed-errors ([adc.principle.fail-fast](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/425271ea-92b6-4df6-9a83-94795f1be377)) | partial | Best Practices |
| should-fail-gracefully-in-production-loudly-in-debug ([adc.principle.fail-fast](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/425271ea-92b6-4df6-9a83-94795f1be377)) | partial | Reliability |
| must-degrade-gracefully ([adc.guideline.implementing.networking.offline-and-connectivity](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/67c59594-a5dc-46f2-aa61-3436921294c7)) | passed | Reliability |

Each hook owns exactly one concern (transport, caret geometry, gaze, mood,
sizing, scroll, focus, phrase rotation, or image-load gating) in its own
file, and the only cross-hook composition (`useBlockCursor`/`useCaretGaze`
on `useCaretTracker`, `usePersonaGaze` on `useMouseGaze`+`useCaretGaze`) is
one-directional and narrow, so should-separate-ui-logic-and-data passes. Every one of the thirteen hooks has a dedicated test file exercising its documented
behavior in real depth (fake timers, jsdom rect stubs, Strict Mode
rendering), and all 73 conformance vectors are covered by passing tests, so must-unit-test-business-logic passes. Error handling is inconsistent rather than
absent: a legacy backend's rejection is caught and surfaced as a visible
apology message (**session-backend-error-apology**), but the same
`sendMessage`'s call into `orchestrator.submitMessage` swallows any
rejection with `.catch(() => {})` and no caller-visible signal at all — one
path handles the failure explicitly, the other silently discards it — so
should-return-typed-errors is partial. Every timer this source starts is paired
with a teardown (`useConnectRitual`'s step/beat timers, `usePersonaMood`'s
rotation/beat timers, `useTransientEcho`'s hold timer, `useCaretTracker`'s
rAF), every listener installed is removed, and in-flight `say`/`sayStream`
lines are landed rather than abandoned on unmount, but should-fail-gracefully-in-production-loudly-in-debug is
partial: a `sayStream` call stalled on a generator that never yields can
hang after unmount, and sends have no timeouts. Every DOM-touching hook that can't find its target (no selector
match, no anchor, no wrapper) quietly reports an inert state instead of
throwing, so a host that omits an optional ref or renders before the DOM is
ready still functions — must-degrade-gracefully passes. Accessibility,
security, networking, and persistence categories beyond what's covered
above are not listed here because these hooks render no visible surface of
their own (see Accessibility), make no network calls directly (transport is
delegated entirely to the caller-supplied backend/orchestrator), and
persist nothing (see Privacy).

