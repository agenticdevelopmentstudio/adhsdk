
**Decision**: `usage` refreshes an expired saved login before probing it, and measures the current machine login with Claude Code's live token without ever refreshing it.
**Rationale**: A saved login's access token lasts about eight hours, so most saved logins would otherwise read as errors. The engine's refresh already holds the lock, re-reads the record and stores the new pair. The current login's refresh token is shared with Claude Code and single use, and its saved copy goes stale, so only the live item gives a true answer. The owner decided this in answer to contract question Q3.
**Approved**: yes

**Decision**: The request and the burn rate live in the foundation framework, not in the accounts engine or in Core.
**Rationale**: `project.yml` gives the command library the engine and the foundation framework, and the command recipe forbids it Core. The database framework links Core, which links the foundation framework, and does not link the engine. The foundation framework is the only one both already reach, it holds the reading type and the token refresher, and using it adds no dependency.
**Approved**: pending

**Decision**: The shared code is the request and the reply, not the send.
**Rationale**: The daemon sends synchronously on its own queue, on a session it replaces after a network loss, and its tests inject at the header map. Sharing one send would mean rewriting that. The parts that must not drift apart are the bytes sent and the meaning of the reply.
**Approved**: pending

**Decision**: The network step is injected below the reply reader.
**Rationale**: A seam that hands back only headers, like the daemon's, cannot show that a token in a reply's body stays out of the error text.
**Approved**: pending

**Decision**: An error's text is its own description with the token removed, not a fixed phrase per failure.
**Rationale**: The daemon already shows the system's description, such as `The Internet connection appears to be offline.`, and its text should not change. The replacement guards against an error from below that does hold the token.
**Approved**: pending

**Decision**: A 403 always reads `token invalid or expired`.
**Rationale**: It is the daemon's present text, and its last-good-reading rule treats 401 and 403 alike. A 403 from Cloudflare is worded wrongly, which naming the user agent prevents.
**Approved**: pending

**Decision**: One measurement uses one instant for `measuredAt` and for every burn rate.
**Rationale**: A reader can recompute each rate from the document. The probes run together and each has the same 15-second timeout, so the shared instant is close to every reply.
**Approved**: pending

**Decision**: The formula is the one Stenographer's Usage window uses, moved without a change of result.
**Rationale**: The window and `claude-accounts` must not show different paces for the same numbers. Its integer subtraction becomes floating point, which gives the same values for every real reset and does not overflow on an absurd one.
**Approved**: pending

