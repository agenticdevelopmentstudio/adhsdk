
`ADHSyncAPI` is the authenticated wire client for the Agentic Developer Hub
backend's offline-sync endpoints, `GET /sync/pull`, `POST /sync/push` and the `GET /sync/stream` wake-up stream. It
deliberately owns exactly three things — the request
URLs, attaching the caller's bearer credential, and mapping HTTP status codes
to a typed `Failure` — and decodes nothing: the wire shapes belong to the
backend and to the native sync core, so this package needs no sync-core
dependency. A host adapts `ADHSyncAPI` to the `SyncTransport` protocol the
sync engine ([adhsdk.ingredient.data.sync.offline-sync-client](cookbook:d3a0b65f-92c0-43c1-b04c-77638eb72044)) calls through, in about 20 lines. The stream endpoint is Server-Sent Events: `stream(deviceId:)` returns an `AsyncThrowingStream<SyncStreamSignal, Error>` that yields a signal per `stale` or `ready` event, parsed line by line by `SyncStreamReader`, a small value type in the same package. `SyncStreamSignal` and `SyncStreamReader` are public so a host can map the signals onto the sync engine's trigger source ([adhsdk.ingredient.data.sync.sync-triggers](cookbook:82d3214f-620d-4fab-b817-f194d93ac296)).

