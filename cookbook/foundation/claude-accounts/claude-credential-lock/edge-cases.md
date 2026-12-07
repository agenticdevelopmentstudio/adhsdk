
- **Null and empty input**: There is no nullable input; `timeout` is a duration and the body is required. A timeout of zero gives one `LOCK_NB` attempt, then the deadline has passed; the waiter throws `.timedOut` if the lock is held. This follows from the polling rule; the design names no test for it. The behavior SHOULD be kept.
- **Boundary values**: The poll interval is 25 ms, so a waiter may notice a release up to 25 ms late, and the deadline is checked between polls. The engine's default timeout is 30 seconds. A MUST: a waiter past its deadline throws and never runs its body.
- **Concurrent access**: Many waiters in one process or many processes serialize on the kernel's `flock`; there is no queue and no fairness rule, each waiter polls on its own. A MUST: two holders never run bodies at once. Waiters in a task tree that already holds the path are the exception under re-entrancy.
- **Re-entrancy across tasks**: A task spawned outside the holder's task tree does not see the inherited holds and MUST wait for the lock like any other waiter.
- **Missing directory**: The directory is created with intermediates before the open. MUST.
- **Unopenable file**: A lock file that cannot be opened (permission, read-only volume, a directory in place of the file) throws `.unavailable` with the `strerror` text and the path. MUST. The design names no error for a directory that cannot be created; the Core idiom in `ClaudeHookInstaller` lets the `FileManager` error propagate.
- **Throwing body**: The error propagates to the caller after the lock is released. MUST.
- **Crashed or killed holder**: The kernel frees the lock; the next waiter acquires on its next poll. MUST.
- **Holder that never lets go**: A live process that holds the lock without end makes every waiter throw `.timedOut` at its deadline, naming the path. There is no steal or force option.
- **Non-contention `flock` failure while polling**: The design says what happens on contention and on an open failure; it does not say what a `flock` failure other than contention does. The existing Core idiom in `ClaudeHookInstaller` throws on any `errno` other than `EWOULDBLOCK` or `EINTR`, and the lock SHOULD follow it; the design does not state it.
- **Offline or disconnected state**: Not applicable: the lock touches only a local file and makes no network call.
- **Cancellation**: The design states no cancellation behavior. The design's loop has no cancellation step, so a cancelled task is not described as stopping early; it polls until it acquires or reaches its deadline.
- **Sleeping while polling**: Between polls the waiter sleeps 25 ms; whether the wait blocks a thread or suspends the task is the implementation's choice, and this recipe states no requirement for it.

