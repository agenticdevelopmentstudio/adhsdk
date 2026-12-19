
**Finding**

- **helper-url**: A helper's URL MUST be `<host bundle>/Contents/Helpers/<Name>.app`, `<Name>` its name in the suite definition.
- **installed-helpers**: The installed helpers MUST be the definition's helpers whose bundle exists at their URL, in the definition's order; a named helper the bundle lacks MUST be left out, and an `.app` the definition does not name MUST be ignored.

**Launching**

- **launch-by-url**: Launching MUST open the helper's URL (`/usr/bin/open -g -n <URL>`, through Launch Services), never look an app up by bundle id or name.
- **launch-missing-fails**: Launching a helper whose bundle is absent MUST fail with an error naming the missing path and start nothing.
- **launch-no-second-copy**: Launching a helper that already runs from its URL (started by the host or directly) MUST start no second process and MUST answer the running pid.
- **launch-coalesce**: Two launch requests for the same helper made before the first finishes MUST start one process.
- **launch-quiet**: Launching MUST NOT activate the helper (`activates = false`); the helper comes forward only when the user brings it.
- **launch-environment**: Launching MUST give the helper the user session's standard environment plus the host's `APP_TEST_HOME` (when set) and nothing else of the host's environment (`open` run with an empty environment, `--env APP_TEST_HOME=<home>`).

**Quitting**

- **quit-one**: Quitting a helper MUST ask each process running from its URL to terminate and wait a bounded time for it to end; other helpers and the host MUST keep running.
- **quit-not-running**: Quitting a helper that is not running MUST end no process and MUST NOT fail.
- **quit-all**: Quitting the helpers together MUST quit every running helper and MUST NOT quit the host.
- **quit-all-asks-first**: Quitting the helpers together MUST ask every running helper to terminate, by pid, before waiting for any, then wait for all of them within one bounded time.
- **quit-refused-reported**: A helper still running when the wait ends MUST be reported as not quit, never assumed quit.
- **host-quit-leaves-helpers**: Quitting the host MUST NOT quit its helpers.
