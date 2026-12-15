
**Describing a suite**

- **names-every-part**: A definition MUST hold the suite's id, the host member, the helper members in order, an optional daemon member, the App Group id and a sandboxed flag, each readable back unchanged.
- **daemon-optional**: A definition MUST accept no daemon; the daemon is optional, never required and never forbidden.
- **helpers-may-be-empty**: A definition MUST accept zero helpers (a host-only suite).
- **build-from-names**: Building a definition from the host's name, the helper names and an optional daemon name MUST give each member the bundle id the scheme computes.

**The bundle id scheme**

- **host-id-is-suite-id**: The host's expected bundle id MUST be the suite's id.
- **member-id-scheme**: A helper's or the daemon's expected bundle id MUST be the host's id, a dot, and the member's name lower-cased in full (every letter, not only the first); a sandboxed suite's daemon's MUST instead be the App Group id, a dot and its name lower-cased, so its Mach service starts with the group.
- **daemon-mach-service**: The daemon's Mach service name MUST be its bundle id, and the suite's team MUST be read from the App Group id's prefix when that is a ten-character team id.

**Validation**

- **validate-host**: Validation MUST fail when the host's bundle id is not the suite's id, naming the host.
- **validate-helpers**: Validation MUST fail when a helper's bundle id is not its expected id, and the failure MUST name every such helper and no helper whose id is correct.
- **validate-daemon**: Validation MUST fail when the daemon's bundle id is not its expected id, naming the daemon.
- **validate-exact-match**: The comparison MUST be exact: an id that differs from the expected one only by letter case, or sits under another prefix, fails.
- **validate-passes**: A definition whose members all follow the scheme MUST validate without error, with or without a daemon, sandboxed or not.
- **from-info-plist**: A definition MUST be readable from an app's Info.plist (`ApplicationSuiteIdentifier`, `ApplicationSuiteHostName`, `ApplicationSuiteHelperNames` comma-separated in the suite's order, `ApplicationSuiteAppGroupIdentifier`), every member's bundle id given by the scheme; an Info.plist missing the id, the host name or the App Group MUST read as no suite.
- **daemon-from-info-plist**: In the same Info.plist, `ApplicationSuiteDaemonName` MUST name the daemon (absent or empty: no daemon, its bundle id given by the scheme) and `ApplicationSuiteDaemonRunMode` its default run mode (`at-login` or `while-apps-run`; absent or unknown: `while-apps-run`).
- **daemon-default-run-mode**: A definition MUST carry the daemon's default run mode, `while-apps-run` unless given.
- **enclosing-app**: Given an executable inside an app bundle, the definition MUST be readable from the nearest enclosing `.app`'s Info.plist; none, or one that names no suite, reads as no suite.
