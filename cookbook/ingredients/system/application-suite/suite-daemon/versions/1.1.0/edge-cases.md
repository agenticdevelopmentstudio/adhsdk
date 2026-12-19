
- A host bundle with no daemon in `Contents/Library/LoginItems/` reports *Not found in the app bundle* once, and nothing registers, connects, retries or prompts.
- SMAppService says `notFound` for a login item that is in the bundle but was never registered; with the bundle present that is *Not registered*, and the launch path registers it.
- A helper cannot ask SMAppService about the host's login item (only the bundle holding it can): it reads the status the host published in the suite's shared preferences, and asks the host to register by opening it quietly.
- launchd will not start a login item again within ten seconds of its last start (its minimum run time): a daemon killed just after it started comes back only after that, still inside the ten-second recovery limit when it had run for a while.
- Restart re-attaches only to a daemon whose pid differs from the old one, so it never reports the daemon it just stopped.
- A call to a name nobody vends, or to a daemon that never answers, fails within 4.5 seconds, not hangs.
- A caller not signed by the suite's team is refused by the listener: its call gets an error and no reply.
- A login item turned off in Login Items is prompted for once per state; the app starts nothing while it waits and reconnects once the user allows it.
- Under `APP_TEST_HOME` nothing registers or unregisters, unless a test opts in (`registersDaemonUnderTestHome`).
