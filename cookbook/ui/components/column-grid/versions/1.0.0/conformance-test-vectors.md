
The vectors come from the `ColumnGrid` block in `packages/web/packages/ui/src/__tests__/site-elements-a.test.tsx` (tests "renders its children in a grid that stacks below sm", "sets the template for each split" and "clamps the column count to 2 through 4"), plus vectors derived from the source.

| ID | Requirements | Input | Expected |
|----|-------------|-------|----------|
| column-grid-001 | renders-div, marks-slot, renders-children, grid-display, stacks-narrow, columns-from-sm | Test "renders its children in a grid that stacks below sm": two child `div` elements, no props | An element with `data-slot="column-grid"` has classes `grid`, `grid-cols-1` and `sm:[grid-template-columns:var(--cols)]`, and 2 children |
| column-grid-002 | equal-tracks, cols-property, default-split-equal | Test "sets the template for each split": `equal`, three children | `--cols` is `minmax(0,1fr) minmax(0,1fr) minmax(0,1fr)` |
| column-grid-003 | wide-first-track, cols-property | Same test: `split="wide-first"`, three children | `--cols` is `minmax(0,2fr) minmax(0,1fr) minmax(0,1fr)` |
| column-grid-004 | wide-last-track, cols-property | Same test: `split="wide-last"`, three children | `--cols` is `minmax(0,1fr) minmax(0,1fr) minmax(0,2fr)` |
| column-grid-005 | count-clamped | Test "clamps the column count to 2 through 4": `columnGridTemplate(1)` | `minmax(0,1fr) minmax(0,1fr)` |
| column-grid-006 | count-clamped | Same test: `columnGridTemplate(6)` split on spaces | 4 tracks |
| column-grid-007 | marks-split | Render `<ColumnGrid split="wide-last">` with two children | `data-split="wide-last"` on the grid element |
| column-grid-008 | counts-elements | Children: one `div` and the text `plain` | `--cols` is `minmax(0,1fr) minmax(0,1fr)` (one element, clamped to 2); the text adds no track |
| column-grid-009 | wide-first-track, count-clamped | `columnGridTemplate(0, "wide-first")` | `minmax(0,2fr) minmax(0,1fr)` |
| column-grid-010 | merges-classname | `className="mt-4"` | Class list contains `mt-4` and `grid` |
| column-grid-011 | template-joined, wide-last-track | `columnGridTemplate(4, "wide-last")` | `minmax(0,1fr) minmax(0,1fr) minmax(0,1fr) minmax(0,2fr)` |
| column-grid-012 | default-split-equal, marks-split | Render with no `split` | `data-split="equal"` |

