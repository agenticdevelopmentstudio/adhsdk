
| Version | Date | Author | Summary |
|---------|------|--------|---------|
| 1.0.0 | 2026-09-22 | Mike Fullerton | Initial creation |
| 1.1.0 | 2026-09-22 | Mike Fullerton | Lint pass: renamed requirements to subject-only kebab-case; corrected Platform Notes native APIs and rewrote them as thin wrappers around a presentational SearchDialog per platform; fixed the searchIndex and entry.slug edge cases to match their type guarantees; added test vectors for renders-dialog and the empty-sections case; clarified States and the onClose requirement; split Design Decisions into Decision/Rationale/Approved entries; added a Compliance table; added a depends-on link to search-dialog.
| 1.1.1 | 2026-09-25 | Mike Fullerton | Added best-practices compliance rows (separation-of-concerns: passed, unit-test-coverage: passed). |
| 1.1.2 | 2026-11-14 | Mike Fullerton | Restated the navigate-before-close rationale as a contract, marked unit-test-coverage partial and cited the one covering test, made Accessibility and the vectors checkable, fixed the platform notes, and added duplicate-key and navigate-throws edge cases with vectors. |
| 1.1.3 | 2027-01-01 | Mike Fullerton | Compliance cites guideline rules in place of the retired compliance checks |
