
### Storage Location

- **fallback-token**: The fallback token MUST be the string `"AgenticDeveloperHubSDK"`.
- **token-filter**: The token-deriving operation MUST return the display name with every character that is not a letter, mark, or number removed, with no substitute character inserted.
- **token-order**: The token-deriving operation MUST keep the surviving characters in their original order and original case.
- **token-empty-fallback**: The token-deriving operation MUST return the fallback token when no character survives the filter, including for an empty input.
- **token-non-ascii**: The token-deriving operation MUST keep non-ASCII letters and digits (the filter matches any letter, mark, or number, not just ASCII ones), so `"Café"` stays `"Café"`.
- **display-name-source**: The display-name reader MUST read the app's declared display name from platform bundle metadata, resolved through the platform's own localization mechanism when the app localizes that value.
- **display-name-fallback**: The display-name reader MUST return the fallback token when the platform's declared display name is absent, is not a string, or is the empty string; absent and empty are the same answer.
- **display-name-unfiltered**: The display-name reader MUST return the name unfiltered ("spaces and all"); filtering happens only in the token-deriving operation.
- **running-token**: The default token MUST equal the token-deriving operation applied to the display name.
- **directory-shape**: The storage-directory operation MUST return the given home directory with one path component appended: `"."` followed by the token lowercased.
- **directory-case-fold**: The storage-directory operation MUST return the same location for two tokens that differ only in letter case.
- **directory-default-token**: The storage-directory operation MUST default its token argument to the default token.
- **directory-no-io**: The storage-directory operation MUST NOT touch the filesystem; it neither creates nor checks the directory.
- **shared-directory-distinct-files**: Each store MUST pick its own filename inside the shared directory and MUST NOT name that file after the token (naming it after its own contents instead); two stores MUST NOT share a file.

### Bounded Database: Construction

- **init-signature**: Constructing a bounded database MUST take a file path, a reader count (default `3`), a read deadline (default 10 seconds), a write deadline (default 60 seconds), a busy timeout in seconds (default `5`), a read-only flag (default `false`), and an optional prepare hook — a function that receives the raw connection and may raise (default none).
- **init-throws**: Construction MUST raise whatever the underlying database library raises while opening the database; it defines no error of its own for construction.
- **reader-count**: Construction MUST pass the reader count unchanged as the underlying database library's reader-count setting; this source does not validate it, and the behavior for values below 1 is owned by that library.
- **busy-mode**: Construction MUST configure every connection to wait up to the busy timeout, in seconds, on a locked database before failing.
- **temp-store-memory**: Every connection MUST apply a temp-store-in-memory setting at open, before the caller's prepare hook runs.
- **prepare-order**: The caller's prepare hook MUST run on every connection at open, after the temp-store setting and before the ejection mechanism is installed.
- **prepare-failure**: An error raised by the prepare hook MUST propagate out of the connection open (out of construction for the writer, out of the first read that opens a new reader).
- **ejection-installed**: Every connection MUST have the ejection mechanism installed at open without the caller asking for it.
- **file-backed-pool**: For any path other than exactly `":memory:"`, construction MUST open a write-ahead-logged, pooled connection at that path, giving one writer connection and up to the configured reader count of reader connections.
- **open-retries-busy**: When opening a file database that is not read-only fails with the underlying library's busy error, construction MUST try again, with a new connection and after a pause of at most 10 milliseconds. Once the busy timeout has passed since the first try began, it MUST NOT start another after one that fails, and MUST raise that one's error unchanged. A try is not cut short: a statement in it that SQLite makes wait can wait for the whole busy timeout, so an open whose last try waits once takes up to about twice the busy timeout, and longer when more than one of its statements waits. Any other error MUST be raised at once. Without this an open can fail at once: SQLite does not wait, whatever the busy timeout, when it switches a file to write-ahead logging while another connection holds the file's RESERVED lock, which a write transaction takes with `BEGIN IMMEDIATE` or with its first write. Two processes that open one new file together can meet so. For a read lock or an exclusive lock SQLite does wait. A failed try MUST leave no connection open.
- **in-memory-queue**: For a path of exactly `":memory:"`, construction MUST open a single shared connection, so reads and writes share one connection; ejection and metrics MUST still apply.
- **writer-exposed**: The bounded database MUST expose the underlying writer connection object for direct access to the underlying database library; access through it bypasses deadlines and metrics.
- **read-only-open**: When the read-only flag is set, construction MUST open every connection, the writer included, read-only, MUST skip the write-ahead-log setup the underlying library would otherwise perform, and MUST NOT write to the database file or its log at open; the file MUST already exist. The temp-store setting still applies, since it is per connection and writes nothing. A read-only connection never checkpoints the log.
- **read-only-exposed**: The bounded database MUST expose whether it was opened read-only.
- **no-directory-creation**: Construction MUST NOT create the parent directory of the path; a missing directory surfaces as the underlying database library's open error.

### Bounded Database: Operations

- **write-transaction**: The write operation MUST run its body on the writer connection inside a transaction and return its result; a failure from the body MUST roll the transaction back and propagate.
- **read-reader**: The read operation MUST run its body on a reader connection and return its result; a reader MUST see every write committed before it started.
- **read-concurrency**: Top-level reads on a file-backed database MUST NOT wait for the writer; up to the configured reader count of them MAY run in parallel.
- **write-serialised**: Top-level writes MUST be serialised on the single writer connection.
- **write-no-transaction**: The transaction-free write operation MUST run its body on the writer connection without opening a transaction, for bodies that issue their own begin/commit or run statements that cannot sit inside one (such as attaching another database file or reclaiming space).
- **open-transaction-rollback**: When a top-level transaction-free write's body returns or fails with a transaction still open, the database MUST roll that transaction back after the deadline is disarmed and before the connection is returned to the pool.
- **rollback-failure**: The safety-net rollback MUST be issued in a way that discards its own failure: if it fails, the error is lost, no signal reaches the caller or the metrics, and the writer connection returns to the pool still inside a transaction.
- **read-only-refuses-writes**: On a database opened read-only, the write and transaction-free write operations MUST raise the read-only error, carrying the database path, before acquiring any connection or running the body, whether called top-level or nested inside a read.
- **default-deadlines**: A top-level read with no explicit deadline MUST use the configured read deadline; a top-level write or transaction-free write with no explicit deadline MUST use the configured write deadline.
- **explicit-deadline**: An explicit deadline on a top-level call MUST replace the default for that call only.
- **synchronous-calls**: Every operation MUST be synchronous: it blocks the calling thread until its body finishes and returns the value or raises.

### Bounded Database: Ejection

- **deadline-clock**: The deadline MUST be measured on a monotonic clock, so a wall-clock step backward or a sleep/wake cannot stop ejection.
- **deadline-armed-on-connection**: The deadline MUST be armed after the connection is acquired and disarmed before any cleanup, so time spent waiting for the writer or a reader slot does not count against it and cleanup cannot itself be ejected.
- **non-positive-deadline**: A zero or negative deadline MUST eject at the first progress check instead of trapping.
- **progress-interval**: The ejection check MUST run every 1000 low-level execution steps on the statement's own thread and MUST abort the statement once the current monotonic time is at or past the armed deadline.
- **no-deadline-no-abort**: The ejection check MUST allow the statement to continue when no deadline is armed on the current thread, so statements run through direct writer access are never ejected.
- **eviction-error**: A top-level call whose statement is aborted by the deadline MUST raise the deadline-exceeded error, carrying a lane name of `"read"` for a read and `"write"` for a write or transaction-free write, and the elapsed milliseconds since the call began.
- **eviction-replaces-error**: The underlying low-level interruption error from an ejected statement MUST be replaced by the deadline-exceeded error; other errors from the body MUST propagate unchanged.
- **swallowed-eviction**: When the body catches the interruption itself and returns normally, the call MUST return that value and record a completion, not an eviction.
- **error-type**: The error type MUST be comparable and have two cases: deadline-exceeded, carrying a lane name (`"read"` or `"write"`) and elapsed milliseconds, and read-only, carrying the database path, whose description reads `write refused: <path> was opened read-only`.

### Bounded Database: Reentrancy

- **reentrant-inline**: A read, write, or transaction-free write called on a thread already inside one MUST run its body inline on the enclosing operation's connection instead of re-entering the pool.
- **read-your-writes**: A read nested inside a write MUST see the enclosing write's uncommitted changes.
- **nested-no-transaction**: A nested write MUST NOT open its own transaction or savepoint; it runs inside whatever the enclosing operation has open.
- **nested-deadline-inherited**: A nested call MUST be bounded by the enclosing operation's armed deadline; its own deadline argument MUST be ignored.
- **nested-eviction-error**: An ejection inside a nested call MUST raise the deadline-exceeded error with the nested call's lane and an elapsed value of `0`; the enclosing top-level call then records one eviction on its own lane and re-raises that same error.
- **nested-not-metered**: A nested call MUST NOT change the in-flight, completed, or evicted counters; it is counted by its enclosing operation.
- **is-reentrant**: The reentrancy indicator MUST be true exactly when the calling thread is inside a read, write, or transaction-free write, so a consumer can translate errors only at the outermost boundary.
- **cross-instance-reentrancy**: The current-connection slot MUST be treated as a single per-thread value shared by every bounded database instance: a call on database B made inside an operation on database A runs B's body inline on A's connection, and B's reentrancy indicator reports `true`, even though its documentation says "on this database." Cross-instance nesting is unsupported.

### Bounded Database: Metrics

- **in-flight-accounting**: Each top-level call MUST increment its lane's in-flight counter before acquiring a connection and decrement it when the call ends, whether it returns or raises.
- **completion-record**: A top-level call that returns MUST increment its lane's completed counter and append its duration to the lane's window.
- **eviction-record**: A top-level call that raises the deadline-exceeded error MUST increment its lane's evicted counter and MUST NOT add its duration to the window.
- **other-errors-unrecorded**: A top-level call that raises any other error MUST NOT change the completed counter, the evicted counter, or the window.
- **duration-includes-wait**: The recorded duration MUST run from before connection acquisition to the end of the call, so it includes queueing for the writer or a reader slot.
- **percentile-window**: Each lane MUST compute its 50th- and 99th-percentile durations over at most the 128 most recent completed durations, choosing the sorted element at index `round((count - 1) * q)`, in milliseconds.
- **percentile-empty**: A lane with no completed durations MUST report both percentile values as `0`.
- **stats-shape**: The metrics snapshot MUST hold exactly two lane records in the order `"write"`, then `"read"`, each carrying a lane name, in-flight count, completed count, evicted count, and 50th-/99th-percentile durations.
- **stats-consistency**: The metrics snapshot MUST read both lanes under one lock acquisition, so the snapshot is internally consistent.
- **stats-sendable**: The metrics snapshot and its lane records MUST be plain, comparable data values, safe to pass across threads, with a straightforward public initializer.

### Bounded Database: Concurrency

- **sendable-class**: The bounded database MUST be safe to call concurrently from multiple threads and tasks, relying on the underlying database library's own thread safety for connections, a lock around the metrics, and per-thread state for the current operation's deadline and connection.
- **per-thread-state**: The armed deadline and the current connection MUST be stored per thread, so operations on different threads never observe each other's deadline or connection.

### Account Credential Store

- **credential-store-contract**: An `AccountCredentialStore` MUST offer `load()`, returning the set saved last or an empty list when none is, and `save(_:)`, replacing the saved set; both may throw.
- **credential-store-empty-save**: Saving an empty set MUST remove the saved set: the Keychain store deletes its item rather than writing an empty list.
- **keychain-store-item**: `KeychainAccountCredentialStore(service:)` MUST keep the whole set as JSON in one generic-password item named `claude-credentials` (`itemKey`) under the injected service, through AIPluginKit's `SecretStoring`.
- **keychain-store-write-failure**: A write the secret store refuses MUST throw `AccountCredentialStoreError.writeFailed`.
- **in-memory-store**: `InMemoryAccountCredentialStore` MUST keep the set in memory only, under a lock, and count every `save(_:)` in `saves`.

### Account Quota Probe

- **probe-one-per-daemon**: A daemon MUST build exactly one `AccountQuotaProbe` and hand it to both the database (as its quota source) and the account router (as its credential source), because a Claude refresh token is single-use and two evaluators spending one void each other's rotation.
- **probe-load-once**: The probe MUST load its store once, at init; a store that cannot be read MUST be logged and the probe MUST start with an empty set.
- **take-credentials**: `takeCredentials(_:refreshing:now:)` MUST evaluate the pushed set, keep only each probeable credential's probe half through `setCredentials(_:)`, record the secret-free token statuses, and return a `ClaudeCredentialEvaluationDTO` carrying `changed` and the logins it rotated. The set and its statuses MUST be swapped in under one lock, so no reader sees a new login under the judgment of the one it replaced.
- **take-credentials-serial**: Evaluations MUST run one at a time, so two relays can never both spend the same refresh token.
- **classify-only**: With `refreshing: false` the evaluation MUST NOT refresh any login; it only classifies the set.
- **set-credentials-change**: `setCredentials(_:)` MUST compare the new set to the held one by account, credential kind, token fingerprint and known expiry, in any order; on a change it MUST replace the set, invalidate the quota cache and save the set to the store, and return `true`; otherwise it MUST leave the three as they are and return `false`. Either way it MUST drop the judgments of the last round, because it judges nothing and a login now held back looks exactly like the probe half of one judged before.
- **set-credentials-save-failure**: A store that throws on save MUST be logged; the in-memory set still changes.
- **held-token**: `heldToken(itemKey:)` MUST be the only read of a secret the probe allows, for the account router; it returns nil when nothing probeable is held under that key.
- **held-token-expiry**: A held token MUST carry the credential's own expiry, which is saved with it and so is known after a restart, and the state the last evaluation gave it, which is not saved and is nil until one has run.
- **held-token-unjudged**: `HeldToken.isUnjudgedLogin` MUST be true for a login (`oauth`) whose state is nil or `.unknown`, whatever its expiry, and false for a setup token. A daemon that hands tokens to terminals MUST refuse such a login: it is, or may be, the one Claude Code is using and refreshing.
- **pool-expired-token**: The account pool MUST treat a held token whose expiry is within the expiry margin as unusable, a login relayed without its refresh token included. Nothing refreshes that one: it is usable again when the client relays the pair Claude Code has refreshed. A token with no known expiry is usable.
- **probe-on-demand**: Probes MUST run on a private utility queue and only when a consumer asks while the cache is past its TTL (`refreshIfStale`); the default TTL is 300 seconds (`defaultTTL`).
- **probe-shared-request**: The probe MUST build its request and judge its reply with the shared `ClaudeQuotaProbe` functions that `claude-accounts usage` also uses, and MUST hold no request-building code of its own: no address, header, body, model or status mapping. The queue, the synchronous send, the replaceable session and the injectable header source stay the daemon's.
- **probe-user-agent**: Every probe MUST send the user agent the daemon was built with.
- **probe-refusal-error**: A 401 or 403 MUST reach the round as an error of domain `AccountQuota` with the status as its code, and a transport failure as an error of domain `NSURLErrorDomain`; `probe-network-retry` and `probe-last-good-reading` depend on those domains.
- **probe-network-retry**: After a round in which a probe failed in transport, the readings MUST count as stale after 30 seconds (`networkRetryTTL`) or the TTL, whichever is shorter, and the next round MUST start on a new session. A 401 or 403 is an answer and waits the whole TTL.
- **probe-last-good-reading**: When the login Claude Code is using (relayed probe-only, with no refresh pair) answers 401 or 403, the round MUST keep that credential's last reading that has no error text, when there is one, instead of an error. The daemon MUST NOT refresh that login.
- **probe-error-text**: A failed probe's text, in the reading and in the log, MUST be the shared function's, which removes the token.
- **probe-burn-rate**: Each reading of a round MUST carry its windows' burn rates, computed when the reply is read. A kept reading keeps the rates it was measured with.
- **observe-burn-rate**: When a routed response's headers are folded into a held reading (`observe`), a window whose percentage the response carried MUST have its rate recomputed from the merged percentage and reset at that instant. A window whose percentage it did not carry MUST keep the rate it had.

### Account Router Routes

- **router-routes-table**: `AccountRouterRoutes.table(router:probe:)` MUST return a route table that claims `GET /router/<sub>` (exactly two path components) and `POST /accounts/credentials`, and nothing else.
- **router-routes-endpoints**: `AccountRouterRoutes.endpoints` MUST list `GET /router/status`, `GET /router/report`, `GET /router/exchanges` and `POST /accounts/credentials`, for a daemon's endpoint index.
- **router-unavailable**: When the table was built with no router, every `GET /router/<sub>` MUST answer 503 with `{"status":"unavailable","error":"no account router on this daemon"}`.
- **router-status**: `GET /router/status` MUST answer 200 with the router's status in snake_case; the status names saved credentials by item key only.
- **router-report**: `GET /router/report` MUST answer the router's report for `since_hours` hours, defaulting to 24 (`defaultReportHours`); `0` means all time.
- **router-report-window**: `since_hours` MUST be ASCII digits only and MUST be clamped to `AccountRouterServer.maxReportHours` (a century), a run of digits too long for an integer included; anything else MUST answer 400 "since_hours must be a whole number of hours (0 for all time)".
- **router-exchanges**: `GET /router/exchanges` MUST pass `account` through unchanged and accept `after_id`, `before_id`, `limit` and `since_hours` as ASCII digits, a run too long for an integer reading as the largest integer; a malformed number MUST answer 400 naming the parameter.
- **router-exchanges-rule**: `rule` MUST be one of `AccountRouterRuleFilter`'s raw values; any other value MUST answer 400 listing the valid ones.
- **router-store-error**: A report or exchange query that throws MUST answer 500 with the error's description scrubbed by `AccountRouterLog.scrub`.
- **router-unknown-path**: Any other `GET /router/<sub>` MUST answer 404.
- **credential-relay**: `POST /accounts/credentials` MUST decode the body as a snake_case JSON array of `ClaudeCredentialDTO`, hand it to the probe classify-only (`takeCredentials(_:refreshing: false)`, which stores through `setCredentials(_:)`), and answer 200 with `{"changed": <Bool>}`.
- **credential-relay-no-echo**: The relay's reply MUST carry no token, and an undecodable body MUST answer 400 "the body must be a JSON array of credentials" without quoting the body or the decoding error.
- **credential-relay-router-free**: The relay MUST work whether or not the table has a router.

### Billing Routes

- **billing-routes-endpoints**: `BillingRoutes.endpoints` MUST list every billing route for a daemon's endpoint index: clients, projects and repos (list, save, delete), entries (list, save, audit, status, description, delete), segments (list, assign, promote, assign-repository), timers (list, start, stop), app names, backfill, the preferences push and the overview.
- **billing-routes-forward**: Every billing handler MUST forward to `BillingStore`, `BillingRollup`, `BillingTimer` or `BillingPrefs` and decide nothing itself, so each rule stays where a store test covers it.
- **billing-routes-writes-post**: Every billing write MUST be a `POST`, so a daemon's token gate on writes covers all of them.
- **billing-routes-bad-body**: A write whose body does not decode MUST answer 400 and change nothing.
- **billing-routes-since**: A billing `since` (`GET /billing/entries`, `POST /billing/backfill`) MUST be the whole of a real calendar day `YYYY-MM-DD` or an ISO-8601 timestamp, never a value that merely starts with a day; anything else answers 400. Backfill MUST also refuse an empty `since`, which would re-derive the whole history, and MUST pass a timestamp to the store as a whole-second UTC instant. Entries MUST read a timestamp as the earliest calendar day that instant falls on in any zone (UTC-12), never as its first ten characters: entries are filed by the local day of their own segment's zone, so that is the one day bound that leaves out no entry on or after the instant. The 400 MUST name both accepted forms.
- **billing-routes-failures**: A billing write that throws MUST answer 400 with the error's sentence only when a store refused it (`BillingStore.BillingError`, `BillingRollup.RollupError`, `BillingTimer.TimerError` or a wire error); a busy or locked database (SQLITE_BUSY or SQLITE_LOCKED, extended forms and a write deadline included) MUST answer 503 and any other failure 500, each with a fixed sentence, and the database's own text MUST reach only the log, never the reply.
- **billing-routes-preferences-values**: `POST /billing/preferences` MUST accept a JSON object whose values are strings, numbers or bools, storing each as the text `RawSetting` reads (`15`, `1.5`, `true`); a body that is not such an object (not JSON, an array, a `null`, an array or object value) MUST answer 400 and write nothing, and an empty body MUST write nothing and answer the snapshot in force.

### Activity Routes

- **activity-routes-table**: `ActivityRoutes.table(database:workTracking:appRegistry:)` MUST serve `GET /activity/status`, `POST /activity/preferences`, `POST /activity/recheck` and `GET /activity/spans`, and `POST /app/register` and `POST /app/unregister` only when given an app registry.
- **activity-not-running**: With no `WorkTrackingControl`, status, preferences and recheck MUST answer 503 "Work tracking is not running".
- **activity-status-quiet**: `GET /activity/status` MUST answer the tracker's last known state and MUST NOT ask the system for Accessibility.
- **activity-preferences**: `POST /activity/preferences` MUST decode a whole snake_case `WorkTrackingPreferences`, apply it and answer the status it produced; an undecodable body MUST answer 400 and change nothing.
- **activity-recheck**: `POST /activity/recheck` MUST ask for Accessibility again and answer the resulting status.
- **activity-spans**: `GET /activity/spans` MUST answer the spans since `since`, limited to 1...1000 (default 100); a malformed `since` MUST answer 400.

### Project Registry Follower

- **follower-subscribes-first**: `ProjectRegistryFollower.start(onFailure:)` MUST subscribe to the registry's `changes` before it reads the projects, so no change made between the read and the subscription is lost.
- **follower-syncs-then-applies**: The follower MUST `sync` the local `LocalProjectMirror` to the registry's projects, then `apply` each change as it arrives, so the local file's rows match the registry's.
- **follower-keeps-local-path**: Given `keepingLocal`, the follower MUST NOT mirror a project at that path, neither in the first sync nor in a later upsert.
- **follower-stop**: `stop()` MUST end the follow and leave the rows already mirrored in place; a failure to read or subscribe MUST reach `onFailure`.

### Pipeline Quarantine Heal

- **heal-after-clean-drain**: The `PipelineDrainer` worker MUST, after each drain that did not fail and completed at least one record, send back through the pipeline the quarantined records whose reason starts with one of `PipelineDrainer.transientFailurePrefixes` (a sink or the events.db write failed), without a restart and without a caller asking. An empty drain reached neither the store nor a sink, so it MUST NOT heal; a daemon left idle after an outage heals after the next record it completes.
- **heal-keeps-record-failures**: The heal MUST NOT requeue a record quarantined for itself (invalid JSON, an archive conflict, any reason without a transient prefix); it stays in quarantine.
- **record-store-failure-reason**: When the events.db write of a batch fails with an error that is not a store outage, the drainer MUST write each record on its own. A record refused while others in the batch were stored MUST be charged under `PipelineDrainer.recordStoreFailurePrefix` (`record not stored: `), which is not a transient prefix; when no record of the batch could be stored, every record MUST be charged under `storeFailurePrefix`, because the store, not the record, is at fault, except a record whose last attempt was already charged under `recordStoreFailurePrefix`, which MUST keep it.
- **record-sink-failure-reason**: When a sink refuses a batch of more than one record with an error that is not a store outage, the drainer MUST write each record to that sink on its own. If the sink took some, each record it still refuses MUST be charged under `PipelineDrainer.recordSinkFailurePrefix` (`record refused by `), which is not a transient prefix, and the records it took MUST go on to the later sinks and be completed. If it took none, or the error is an outage, every record MUST be charged under `sinkFailurePrefix` and the pass fails, except a record whose last attempt was already charged under `recordSinkFailurePrefix` for the same sink, which MUST keep it.
- **record-failure-sticky**: A record refused on its own is alone in its batch on every later attempt, where a failure cannot tell the record from an outage. The drainer MUST read the record's last charged reason from the spool (`SpooledRecord.lastError`) and keep a record prefix it already holds, so the record is quarantined under it and the heal never requeues it.
- **heal-interval**: The heal MUST requeue at most once per `PipelineDrainer.quarantineHealInterval` (15 minutes, measured on the monotonic clock so a change to the wall clock neither stretches nor skips it), counted from the last heal that found anything in quarantine, so a record that keeps failing costs at most `ProviderSpool.maxAttempts` attempts per interval. A heal that finds the quarantine empty MUST NOT start the interval.
- **heal-drains-promptly**: A heal that requeued records MUST wake the worker so they drain without waiting for the idle poll.
- **heal-after-stop**: The worker MUST NOT heal once a stop has been asked for, including a stop asked for while it compacted the spool, so no record moves into the spool after its owner stopped it.
- **heal-report**: The drainer MUST keep the last heal that requeued records or failed in `lastQuarantineHeal` (when, how many, the error), and MUST log it; a failed heal MUST NOT stop draining.
- **heal-report-served**: `GET /ingestion/errors/count` MUST carry the provider drainer's last heal as `last_heal_requeued`, `last_heal_at` (ISO 8601) and `last_heal_error`, and MUST omit those keys until a heal has requeued records or failed, so a heal that keeps failing is visible without reading the log.

### Notations Store

- **notations-one-active**: `NotationsStore` MUST hold at most one active notation per `(project_id, branch, fork_point)`, enforced by a partial unique index so it holds against every writer of the file, not only this class.
- **notations-archive**: `archive(id:)` MUST move an active notation to `archived`, setting `archived_at`, and MUST return false, changing nothing, when the notation is already archived or does not exist.
- **notations-restore**: `restore(id:)` MUST move an archived notation back to `active`, clearing `archived_at` and setting `modified_at`, and MUST return false, changing nothing, when the notation is already active or does not exist. When its branch already has an active notation the write MUST fail with the unique index's error rather than leave two active notations.
- **notations-delete-archived-only**: `deleteArchived(id:)` MUST throw `NotationsStoreError.notArchived` for an active notation, MUST delete an archived one, and MUST return false when there is no such notation.
- **notations-changes**: Every write call that returns without throwing (save, archive, restore, delete and the rest), including one that changed nothing, MUST send one change after the store's lock is released; `changes` MUST coalesce them to the newest, so a consumer that falls behind re-reads once.
- **suite-app-support-folder**: For an app whose bundle names its application suite's App Group, the app's support folder (and so its one database) MUST be `<home>/Library/Group Containers/<group>/<display name>/`, never `Application Support` (`ApplicationSuiteDataRule`).
