
Vectors lt-001, lt-003, lt-008, lt-010 and lt-011 are tested in the `LogTail` block of `packages/web/packages/ui/src/__tests__/site-elements-b.test.tsx` (named below). jsdom lays nothing out, so that file stubs `scrollHeight`, `clientHeight` and a writable `scrollTop`. The other vectors are derived from the component code and are not covered by an automated test. Times are shown in local time, so vectors lt-006 and lt-007 name the expected shape.

| ID | Requirements | Input | Expected |
|----|-------------|-------|----------|
| lt-001 | newest-lines-kept, line-order, row-key | Test "keeps only the newest maxLines lines": lines with seq 1 to 10, `maxLines` 3 | 3 rows; the first contains "line 8", the last "line 10" |
| lt-002 | newest-lines-kept | 500 lines, default `maxLines` | All 500 rows are rendered; with 501 lines the first row is dropped |
| lt-003 | line-number-shown | Test "numbers each line by its seq, zero-padded to four digits": seq 7 and seq 412 | "0007" and "0412" are present |
| lt-004 | line-number-hidden, time-hidden | `numbered` false, `timestamps` false, one line with `at` set | Row shows only the glyph and text; no number and no time |
| lt-005 | line-number-shown | seq 123456 | The number reads "123456" (padding is a minimum, not a truncation) |
| lt-006 | time-shown, time-parsing | `at` "2026-12-01 13:05:09" (zone-less Postgres text) | Time reads `HH:MM:SS` of that instant as UTC, converted to the viewer's zone, e.g. "13:05:09" when the zone is UTC |
| lt-007 | time-blank | `at` undefined, null, "" and "not a date" in four lines | Each row's time column is empty; no "Invalid Date" text |
| lt-008 | live-region | Test "is a polite live log": two lines | The element with role `log` has `aria-live` "polite" |
| lt-009 | kind-glyph, kind-row-tint, glyph-decorative | One line of each kind | Glyphs "✗", "✓", "▶", "!" and "·" in the order error, ok, start, warn, info; only the error row has the red tint; every glyph has `aria-hidden` |
| lt-010 | follow-measure, hold-position, unseen-flag, jump-button-presence, jump-action, auto-follow | Test "shows Jump to latest after scrolling up and a new line, and hides it on click": 20 lines, scrollHeight 1000, clientHeight 320, scroll to 100, then a 21st line | No button after the scroll; after the new line the scroll position is still 100 and the button appears; clicking it hides the button and sets the position to 1050; a 22nd line then moves the position to 1100 with no button |
| lt-011 | empty-state | Test "shows the empty label with no lines": `lines` empty, `emptyLabel` "Nothing yet" | "Nothing yet" is shown |
| lt-012 | empty-state | `lines` empty, no `emptyLabel` | "No lines yet." is shown and no row exists |
| lt-013 | kind-fallback | A line whose `kind` is "debug" (a value outside the type) | Info glyph and info styling; the row's `data-kind` is "debug" |
| lt-014 | title-heading, title-absent, title-as-name | `title` "Deploy log", then no title | Heading "Deploy log" and a log region named "Deploy log"; without a title, no heading |
| lt-015 | follow-measure, jump-clears-on-scroll | Scrolled up with the button showing, then scrolled to within 24px of the end | Following resumes and the button hides |
| lt-016 | follow-measure | Distance from the end of 25px, then 24px | At 25px the list is not following; at 24px it is |
| lt-017 | follow-start, auto-follow | First render with 20 lines | The list's scroll position is set to its scroll height |
| lt-018 | keyboard-scroll, focus-ring | Press Tab from before the component | Focus lands on the log region and the 2px ring shows |

