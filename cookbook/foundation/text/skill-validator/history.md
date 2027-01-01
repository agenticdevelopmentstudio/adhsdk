
| Version | Date | Author | Summary |
|---------|------|--------|---------|
| 1.0.5 | 2027-01-01 | Mike Fullerton | Compliance cites guideline rules in place of the retired compliance checks |
| 1.0.4 | 2026-12-01 | Mike Fullerton | Vector 013's nested path moves from a docs folder to notes/guide.md, so the repo's doc-link guard no longer reads test data as a dangling citation; the rule it exercises is unchanged. |
| 1.0.3 | 2026-11-29 | Mike Fullerton | File paths refuse an empty segment (a//b, a trailing /) and a . segment, matching adhbackend f9d3df71 (path-no-empty-segment, path-no-dot-segment, vectors 033 to 035); path-order and separator-unit extended. |
| 1.0.2 | 2026-11-29 | Mike Fullerton | Separators are found by UTF-16 unit (separator-unit requirement, vectors 031 and 032); the overview says the validator is applied in adh-daemon's MirrorServer before staging, not on every push; unicode-support passed. |
| 1.0.1 | 2026-11-29 | Mike Fullerton | Path equality in the file set compares UTF-16 code units, matching the hub; path-equality-parity resolved and vector 030 added. |
| 1.0.0 | 2026-11-29 | Mike Fullerton | Initial creation |
