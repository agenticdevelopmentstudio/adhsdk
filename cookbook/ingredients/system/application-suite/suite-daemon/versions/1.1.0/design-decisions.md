
**Decision**: The daemon is a login item (`SMAppService.loginItem(identifier:)`), never an agent or a launchd plist.
**Rationale**: The contract; the spike showed launchd gives a login item one Mach service, its bundle id, which the suite's apps (sandboxed too, when the id starts with the App Group) can reach.
**Approved**: pending

**Decision**: Both run modes register the login item; *While Apps Are Running* exits ten seconds after the last attached app and is started again on demand by the next app's Mach lookup. The default is *While Apps Are Running*.
**Rationale**: One registration path; the contract leaves the default open (recorded as an assumption).
**Approved**: pending

**Decision**: A sandboxed daemon's bundle id is the App Group id, a dot and its name lower-cased.
**Rationale**: A sandboxed app may only look up a Mach service whose name starts with its group.
**Approved**: pending
