
Vectors kv-001 and kv-002 are derived from the assertions in `site-elements-a.test.tsx` (`describe('KeyValueList')`, test "renders a dl with a muted key column"). The remaining vectors are derived directly from the component source; the test file has no assertion for them.

| ID | Requirements | Input | Expected |
|----|-------------|-------|----------|
| kv-001 | renders-description-list, key-element, value-element, pair-count | Render with `items` of two pairs: Model / claude-sonnet-4-6 and Workers / 4. Test: "renders a dl with a muted key column". | The container holds a `dl` with 2 `dt` and 2 `dd`; the first `dt` has text "Model"; the second `dd` has text "4". |
| kv-002 | key-muted | Same render as kv-001. Test: "renders a dl with a muted key column". | The first `dt` has class `text-apt-text-muted`. |
| kv-003 | marks-slot | Render with any single pair. | The root `dl` has attribute `data-slot` equal to `key-value-list`. |
| kv-004 | item-order, no-pair-wrapper | Render with items A / 1, B / 2, C / 3. | The `dl` children, in order, are dt "A", dd "1", dt "B", dd "2", dt "C", dd "3", with no other element between them. |
| kv-005 | empty-items | Render with `items` equal to an empty array. | A `dl` is present with 0 children; no `dt` or `dd`. |
| kv-006 | class-merge, two-column-grid | Render with `className="mt-4"`. | The root class list contains `grid`, `grid-cols-[max-content_minmax(0,1fr)]` and `mt-4`. |
| kv-007 | column-gap, row-gap, root-font-size, root-margin | Render with any pair. | The root class list contains `gap-x-[18px]`, `gap-y-1`, `text-[0.8rem]` and `m-0`. |
| kv-008 | value-text-color, value-margin, value-wrapping | Render with one pair. | The `dd` class list contains `text-apt-text`, `m-0` and `break-words`. |
| kv-009 | accept-rich-content | Render with a pair whose value is an element, a `strong` containing "Live". | The `dd` contains a `strong` element with text "Live". |
| kv-010 | keys-not-deduplicated | Render with two items that both have key "Region" and values "eu" and "us". | Two `dt` elements with text "Region" and two `dd` elements, "eu" and "us", in that order; no error is raised. |
| kv-011 | pair-count, accept-rich-content | Render with a pair whose value is the number 0. | The `dd` has text "0" (a zero value still renders its cell). |

