
The tests are the `StepTrack` block of `packages/web/packages/ui/src/__tests__/site-elements-b.test.tsx`. Vectors that name a test are derived from its assertions; the others are derived from the source.

| ID | Requirements | Input | Expected |
|----|-------------|-------|----------|
| step-track-001 | state-before-current, state-at-current, state-after-current, state-attribute | steps Collect, Extract, Card, Draft; `current` 1 (test "marks done, current and later steps") | `data-state` values in order: done, current, todo, todo |
| step-track-002 | current-marker, step-name, mark-number | same input as 001 | The one `aria-current="step"` item contains "Extract" and "2" |
| step-track-003 | mark-done | same input as 001 | The `done` item's text contains the tick glyph |
| step-track-004 | state-at-current, failed-scope, mark-failed, current-marker | same steps; `current` 2, `failed` (test "marks a failed current step with a cross") | States in order: done, done, failed, todo; the `aria-current="step"` item has `data-state="failed"` and contains the cross glyph |
| step-track-005 | none-started, current-marker | same steps; `current` -1 (test "has no current step before the start or after the end") | All four items are `todo`; no `aria-current="step"` item exists |
| step-track-006 | all-done, current-marker | same steps; `current` 4 (same test) | All four items are `done`; no `aria-current="step"` item exists |
| step-track-007 | ordered-list, slot-marker | any non-empty `steps` | The root element is an `ol` with `data-slot="step-track"` |
| step-track-008 | done-announcement, failed-announcement | steps A, B, C; `current` 1, `failed` true | Item A's text ends with hidden " (done)"; item B's text ends with hidden " (failed)"; item C has neither |
| step-track-009 | connector-placement, connector-hidden | steps A, B, C | Two `aria-hidden` connector items, none before A, one between A and B and one between B and C |
| step-track-010 | connector-placement | steps A only | No connector item |
| step-track-011 | out-of-range-failed | steps A, B; `current` 2, `failed` true | Both items `done`; no `failed` item and no cross glyph |
| step-track-012 | helper-pure, state-at-current | `stepTrackState(1, 1)` and `stepTrackState(1, 1, true)` | "current" and "failed" |
| step-track-013 | no-reorder | steps Review, Review; `current` 0 | Two items, both named Review, in states current then todo |
| step-track-014 | mark-hidden, mark-number | steps A, B; `current` 0 | Each mark is `aria-hidden`; B's mark shows 2 |
| step-track-015 | class-merge | `className="w-full"` | The root element's class list contains `w-full` and the base `flex` and `flex-wrap` classes |

Vectors 007 to 015 have no test in the repo. The requirements `connector-flex`, `row-wrap`, `name-no-wrap`, `mark-colours` and `label-colours` are layout and colour requirements that jsdom cannot lay out; they have no vector and are checked by inspecting the class strings and the rendered page. `stateless` is covered by 001 and 004 rendering the same steps in different states.

