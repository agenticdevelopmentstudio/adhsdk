
| Version | Date | Author | Summary |
|---------|------|--------|---------|
| 1.0.0 | 2026-09-22 | Claude Haiku 4.5 | Initial creation |
| 1.1.0 | 2026-09-22 | Mike Fullerton | Lint pass: renamed requirements to subject-only kebab-case; resolved the autoHideTopics filter/pass-through contradiction between must-ignore-cascade-only-props and must-preserve-other-props; added a temporary-router design decision; reformatted design decisions to Decision/Rationale/Approved; replaced the compliance table with real Artifact Formatting checks; added depends-on references to the menu-detail and topic-detail ingredients; added two conformance test vectors; templated the feature-flag key; fixed the AppKit/UIKit platform note to avoid hidden global state; unquoted frontmatter dates |
| 1.1.1 | 2026-09-25 | Mike Fullerton | Corrected superset-prop-compatibility edge case and Configuration prop-type paragraph: HMD lacks surfaceScope, is not a true superset of HTDV props (bucket-14_2). Added best-practices compliance rows (separation-of-concerns: passed, unit-test-coverage: failed). |
| 1.1.2 | 2026-11-14 | Mike Fullerton | Merged cascade-only-props into preserve-other-props, stopped the router from requiring behavior of HierarchicalTopicDetail, recorded the naming and silent-fallback decisions, made Feature Flags not applicable, linked HierarchicalTopicDetail, corrected platform notes, and added hdv-011 plus a test-gap blocker note. |
| 1.1.3 | 2027-01-01 | Mike Fullerton | Compliance cites guideline rules in place of the retired compliance checks |
