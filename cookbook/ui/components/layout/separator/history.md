
| Version | Date | Author | Summary |
|---------|------|--------|---------|
| 1.0.0 | 2026-09-22 | Claude Haiku 4.5 | Initial creation from web source |
| 1.1.0 | 2026-09-22 | Mike Fullerton | Lint pass: cross-link divider recipe and explain the difference; neutralize and rename Behavioral Requirements off must-/should- prefixes with citations updated everywhere; reformat Design Decisions into Decision/Rationale/Approved; convert Compliance to a check table; correct shrink behavior (shrink-0 means it does not shrink) and rename the background bullet to a semantic token; ground the invalid-orientation edge case in actual source/CSS behavior instead of leaving it undefined; fix SwiftUI accessibility trait, AppKit background/accessibility guidance, WinUI AccessibilityView value, and Compose color token in Platform Notes |
| 1.1.1 | 2026-09-25 | Mike Fullerton | Added a fifth Conformance Test Vector row covering an unrecognized `orientation` value. Added best-practices compliance rows (separation-of-concerns: passed, unit-test-coverage: failed). |
| 1.1.2 | 2026-11-14 | Mike Fullerton | Lint findings applied: a named orientation-values requirement, orientation-sync scoped to supported values and separator-005 repointed, semantic-role made platform-conditional with corrected SwiftUI, UIKit, AppKit and WinUI notes, hairline and thickness wording, and a Design Decision recording the missing-test debt. |
| 1.1.3 | 2027-01-01 | Mike Fullerton | Compliance cites guideline rules in place of the retired compliance checks |
