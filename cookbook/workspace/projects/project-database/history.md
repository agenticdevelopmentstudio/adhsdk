
| Version | Date | Author | Summary |
|---------|------|--------|---------|
| 1.0.0 | 2026-09-24 | Mike Fullerton | Initial creation; documents the migration transaction's crash-safety rationale and the open question on malformed-row handling. |
| 1.0.1 | 2026-09-24 | Mike Fullerton | Phase 6 lint: removed source line-number citations; recipes cite files and symbols, not lines. |
| 1.0.2 | 2026-09-25 | Mike Fullerton | Moved into the library cookbook; added Reference Implementations. |
| 1.1.0 | 2026-09-27 | Mike Fullerton | Platform-neutral description; platform specifics in Platform Notes; moved to workspace/projects/. |
| 1.2.0 | 2026-10-04 | Mike Fullerton | Resolved the malformed-row NEEDS REVIEW marker against source: the row guard silently drops rows with a bad id or null path; restated as current behavior with a pending decision. |
| 1.2.1 | 2026-10-04 | Mike Fullerton | Swift-only constructs in normative sections restated as platform-neutral behavior; the Apple mechanism is in Platform Notes. |
| 1.3.0 | 2026-11-15 | Mike Fullerton | Adds repos-of-a-kind and vector 014 |
| 1.4.0 | 2026-11-16 | Mike Fullerton | Schema version 7: migrations 5 to 7 listed; migration 7 clears a stored top edge choice. |
| 1.5.0 | 2026-11-23 | Mike Fullerton | Moved to the Database tier; serialized by its own lock; migration data steps are injected (Upgrades); conforms to ProjectRegistry over its project rows. |
| 1.5.1 | 2027-01-01 | Mike Fullerton | Compliance cites guideline rules in place of the retired compliance checks |
