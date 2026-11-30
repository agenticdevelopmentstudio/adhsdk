
| Check | Status | Category |
|-------|--------|----------|
| [adc.check.best-practices.separation-of-concerns](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/5ff14706-ab76-5c69-8a69-109919512b76) | passed | Best Practices |
| [adc.check.best-practices.unit-test-coverage](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/8c0c971b-350f-55ee-90ef-78b3863de437) | partial | Best Practices |
| [adc.check.best-practices.explicit-error-handling](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/0813f93d-65e6-5559-8d81-422b37af430a) | partial | Best Practices |
| [adc.check.internationalization.no-hardcoded-strings](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/c8f9f270-e8cb-57b9-a48f-296d6f260b3a) | failed | Internationalization |

Notes: separation-of-concerns passes because the component only translates between two chat contracts; it performs no I/O, owns no transcript, and leaves rendering to the chat view and reduction to the view model. unit-test-coverage is partial because `ChatSessionBackendTests` covers accumulation, echo resolution, transcript replay, tool phases, turn and session failure, queueing and draining, a `.ready` folded before the sent turn starts, subscription before `init` returns, interrupt and the failure of the sends it drops, a failed turn marking the in-flight send, clear, close, the widget refusal and the typing no-op, but not the empty-draft finish, the dropped attachments, the `connecting` and `closed` states, or repeated tool names (vectors 014 and 015 are derived from the source, not from a test). explicit-error-handling is partial because failures reach the caller through `messageFailed`, `transportError` and `UnsupportedOperation`, yet dropped attachments and always-successful tool completions give no signal. no-hardcoded-strings fails because the `UnsupportedOperation.widgets` description and the `interruptedReason` failure text are English literals with no localization lookup.

