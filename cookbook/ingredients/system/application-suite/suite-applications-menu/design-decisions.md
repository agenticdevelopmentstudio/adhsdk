
**Decision**: The slug is the name lower-cased with runs of non-alphanumerics as hyphens, with no split at a case change.
**Rationale**: The contract's examples (`menu.applications.adcode`) and the bundle id scheme (the name lower-cased) agree; the toolkit's `AccessibilityID.slug` would split `SampleHelper` into `sample-helper`.
**Approved**: pending
