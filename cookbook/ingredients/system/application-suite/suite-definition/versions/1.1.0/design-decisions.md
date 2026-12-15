
**Decision**: A member carries an explicit bundle id, and validation checks it against the scheme, rather than computing the id and having nothing to check.
**Rationale**: The ids are spelled in each target's project settings; the definition is what the code reads, so the validator is how a mismatch between the two is caught.
**Approved**: pending

**Decision**: A validation failure lists every member that is wrong, not only the first.
**Rationale**: One build should show every mismatch.
**Approved**: pending
