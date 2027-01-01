
| Version | Date | Author | Summary |
|---------|------|--------|---------|
| 1.0.0 | 2026-09-23 | Mike Fullerton | Initial creation |
| 1.1.0 | 2026-09-23 | Mike Fullerton | Lint pass: state requirements and test vectors as observable behavior instead of private internals, rebuild the Compliance table to only the checks that apply with corrected statuses and categories, move documented quirks from Design Decisions to Edge Cases, correct the WinUI glyph and SwiftUI shape, sharpen test vector precision, add a stack-order tie-break vector, and shorten the summary. |
| 1.1.1 | 2026-09-24 | Mike Fullerton | Phase 6 lint: re-audited open-question markers against the marker rules; kept markers are one-line named bullets. |
| 1.1.2 | 2026-09-25 | Mike Fullerton | Moved into the library cookbook; added Reference Implementations. |
| 1.2.0 | 2026-09-27 | Mike Fullerton | Platform-neutral description; platform specifics in Platform Notes; moved to ui/layout/tabbed-view/. |
| 1.3.0 | 2026-10-04 | Mike Fullerton | Restated onReorder behavior as current (bar never fires reorder) with a pending decision; added Compliance rows for separation-of-concerns and unit-test-coverage |
| 1.3.1 | 2026-10-04 | Mike Fullerton | UI-thread confinement restated as the shared confines-to-ui-thread requirement, with a test vector; the @MainActor mechanism is in Platform Notes. |
| 1.4.0 | 2026-11-15 | Mike Fullerton | The close button has the tooltip Close Tab |
| 1.5.0 | 2026-12-08 | Mike Fullerton | Every tab, hosted items too, is an accessibility button (tab-bar.select.<scope>) that takes the keyboard focus from Tab whatever the full keyboard access setting, never from a click, and is selected by Space or Return |
| 1.5.1 | 2026-12-09 | Mike Fullerton | A tab accepts first responder while the key loop is walked, so Tab reaches the tabs and their close buttons (Phase 10). |
| 1.5.2 | 2026-12-11 | Mike Fullerton | A tab takes the focus from Tab only while full keyboard access is on; with it off Tab passes over the tabs, as it does any button (Phase 11). |
| 1.5.3 | 2026-12-11 | Mike Fullerton | With full keyboard access off a tab is no valid key view, so the platform's own loop (a web page handing Tab on) passes over it too (Phase 11). |
| 1.5.4 | 2027-01-01 | Mike Fullerton | Compliance cites guideline rules in place of the retired compliance checks |
