---
id: d2c5b1eb-2a0a-42ba-b544-10ac44c2f39b
title: "LogTail"
type: ingredient
version: 1.0.1
status: review
language: en
created: 2026-12-01
modified: 2027-01-01
author: Mike Fullerton
copyright: 2026 Mike Fullerton
license: MIT
summary: "Monospace tail of a stream's newest lines with sequence number, time and kind glyph; follows the end until the reader scrolls up, then offers Jump to latest."
platforms:
  - typescript
  - web
tags:
  - log
  - stream
  - list
  - live-region
depends-on: []
related: []
references: []
approved-by: ""
approved-date: ""
---

# LogTail

## Overview

LogTail is the "Log stream" card of the ADH Sites element mockups: a monospace tail of a stream's newest lines. Each line shows its sequence number, its time and a glyph for its kind (info, start, ok, warn or error), then its text with whitespace kept. The host owns the lines and their order; the component owns only the trimming to the newest `maxLines`, the scroll behavior and the "Jump to latest" button.

The defining behavior is the follow rule. While the reader is at the bottom the list stays pinned to its newest line as lines arrive. Once the reader scrolls up it stops following, so a burst of new lines cannot pull them back from what they were reading, and a "Jump to latest" button floats over the corner of the list once newer lines exist. "At the bottom" is measured when the list scrolls, never when lines arrive. The list is a polite live log region and is a keyboard focus stop so it can be scrolled with the keyboard.

## Behavioral Requirements

- **line-order**: The component MUST render one row per shown line in the order of `lines`, and MUST NOT sort or reorder them.
- **newest-lines-kept**: When `lines` holds more than `maxLines` entries, the component MUST render only the last `maxLines` of them; `maxLines` defaults to 500.
- **row-key**: Each row MUST be keyed by the line's `seq`, which the source documents as unique within the stream.
- **line-text**: Each row MUST render the line's `text` as text with its whitespace preserved and without wrapping.
- **line-number-shown**: When `numbered` is true (the default), each row MUST show the line's `seq` zero-padded on the left to at least four digits.
- **line-number-hidden**: When `numbered` is false, the component MUST NOT render the sequence number column.
- **line-number-unselectable**: The sequence number MUST NOT be selectable, so copying a line's text does not pick up its number.
- **time-shown**: When `timestamps` is true (the default), each row MUST show a time as `HH:MM:SS` with two-digit zero-padded fields, in the viewer's local time zone.
- **time-hidden**: When `timestamps` is false, the component MUST NOT render the time column.
- **time-parsing**: The time MUST be derived from `at` with the shared backend timestamp parser, so Postgres text such as a space-separated, zone-less value is read as UTC.
- **time-blank**: When `at` is absent, null, empty or not parseable as a timestamp, the row's time column MUST be present but empty, and MUST NOT show "Invalid Date" or the raw value.
- **kind-glyph**: Each row MUST show one glyph by kind: a cross for error, a check mark for ok, a right-pointing triangle for start, an exclamation mark for warn and a middle dot for info.
- **kind-glyph-color**: The glyph MUST be colored by kind: red for error, green for ok, blue for start, orange for warn and dim text color for info.
- **kind-row-tint**: An error row MUST have a red-tinted background (10 percent) with red text.
- **kind-row-text-color**: A row of kind ok, start or warn MUST use the normal text color, and an info row MUST use the muted text color.
- **kind-fallback**: A line whose `kind` is not one of the five known values MUST be styled and glyphed as info, while its row keeps the original value in its `data-kind` attribute.
- **kind-attribute**: Each row MUST expose its kind as a `data-kind` attribute.
- **glyph-decorative**: The kind glyph MUST be hidden from assistive technology.
- **title-heading**: When `title` is a non-empty string, the component MUST render it as a heading above the list.
- **title-absent**: When `title` is absent or empty, the component MUST render no heading.
- **title-as-name**: The component MUST pass `title` as the accessible name of the log region.
- **empty-state**: When no lines are shown, the component MUST render the `emptyLabel` text, defaulting to "No lines yet.", inside the list in place of any rows.
- **height-cap**: The list MUST grow with its lines up to `height` (a CSS length, or a number of pixels; default 320) and scroll beyond it.
- **auto-follow**: While following, the component MUST scroll the list to its end whenever the newest line's `seq` changes.
- **follow-start**: The component MUST start in the following state, so the first lines render scrolled to the end.
- **follow-measure**: On every scroll event the component MUST set following to true if the distance from the list's end is at most 24px, and to false otherwise.
- **hold-position**: While not following, a change of the newest line's `seq` MUST NOT change the list's scroll position.
- **unseen-flag**: While not following, a change of the newest line's `seq` MUST mark newer lines as unseen.
- **jump-button-presence**: The component MUST render the "Jump to latest" button only while newer lines are unseen, and MUST render no button of any kind otherwise.
- **jump-button-position**: The "Jump to latest" button MUST float over the bottom-right corner of the list (12px from the right, 10px from the bottom), not inside the scrolling content.
- **jump-action**: Activating "Jump to latest" MUST scroll the list to its end, resume following and hide the button.
- **jump-clears-on-scroll**: When the reader scrolls back to within 24px of the end, the component MUST resume following and hide the button.
- **live-region**: The list MUST be a log region that announces additions politely.
- **keyboard-scroll**: The list MUST be a keyboard focus stop so a keyboard user can scroll it.
- **focus-ring**: The focused list MUST show a 2px ring in the strong border color and no default outline.
- **no-state-outward**: The component MUST NOT report its follow or unseen state to the host; it has no callback props.

## Appearance

- **Root**: A `section` with `data-slot="log-tail"`, `min-w-0` so it can shrink inside a flex or grid parent, plus the host's `className`.
- **Title**: Extra-small (`text-xs`) medium-weight heading in the muted text color, 6px (`mb-1.5`) above the card.
- **Card**: A relatively positioned box with hidden overflow, `rounded-lg`, a 1px border in the theme border color and the theme background.
- **List**: Scrolls on both axes (`overflow-auto`), 8px vertical padding, monospace, `text-xs`, relaxed line height, `max-height` from `height`.
- **Row**: A flex row with a 10px (`gap-2.5`) gap and 12px (`px-3`) horizontal padding; an error row adds the red 10 percent background and red text.
- **Number column**: Right-aligned, `2.6em` wide, does not shrink, dim text color, not selectable.
- **Time column**: Does not shrink, dim text color; empty text when there is no time, though the column still takes its gap.
- **Glyph column**: `1em` wide, centered, does not shrink, colored by kind.
- **Text column**: Can shrink (`min-w-0`) with `white-space: pre`, so long lines do not wrap and the list scrolls sideways.
- **Empty state**: 12px horizontal and 4px vertical padding, dim text color.
- **Jump button**: A secondary-variant extra-small button (24px tall, 12px text, a 12px down-arrow icon) with a medium shadow, `absolute` at right 12px and bottom 10px.
- **Min/Max size**: Maximum list height is `height`; no minimum, no maximum width.

## States

| State | Appearance change |
|-------|------------------|
| Default (following) | Rows pinned to the newest line; no button |
| Scrolled up, no new lines | List stays where the reader left it; no button |
| Scrolled up, newer lines unseen | The "Jump to latest" button floats over the bottom-right corner |
| Focused (keyboard) | 2px ring in the strong border color around the list |
| Empty | Only the `emptyLabel` text in the list |
| Error row | Red-tinted background, red text and red cross glyph |
| Hover | Not applicable to the list: the source defines no hover style on rows or the list. The button's hover comes from the shared Button |
| Pressed (active) | Not applicable to the list: no `:active` style. The shared Button defines its own pressed style for the jump button |
| Disabled | Not applicable: neither the list nor the jump button is ever disabled in source |
| Loading | Not applicable: the component receives all lines as props and has no loading state; an empty list shows the empty label |

## Accessibility

- **log-role**: The list MUST have the `log` role with `aria-live` set to `polite`, so new lines are announced without interrupting.
- **log-name**: The log region's accessible name is `title`; with no `title` the region has no accessible name.
- **list-focusable**: The list has `tabIndex` 0, so Tab reaches it and the arrow, Page and Home/End keys scroll it natively.
- **focus-ring-visible**: A keyboard-focused list MUST show the ring described under **focus-ring**.
- **glyph-hidden**: The kind glyph is `aria-hidden`; the sequence number, time and text remain readable.
- **jump-button-name**: The jump button's accessible name comes from its visible text "Jump to latest"; its arrow icon is `aria-hidden`.
- **jump-button-keyboard**: The jump button is a native button, so Tab reaches it and Enter or Space activates it.
- **kind-announced**: NEEDS REVIEW: Not implemented in source. A row's kind is carried by its glyph and color, and the glyph is hidden from assistive technology, so a screen reader hears an error line the same as an info line; `data-kind` is not an accessible property. Settling it needs a decision on whether a hidden text prefix or label per kind is wanted, tested with a screen reader.
- **touch-target-size**: NEEDS REVIEW: Not implemented in source. The jump button is the shared extra-small size, 24px tall with 8px side padding; LogTail sets no larger target, though the shared Button grows to a floor an ancestor sets through the `--adh-button-min-height` and `--adh-button-min-width` variables (both default to 0px) and nothing here sets them. Settling it needs a decision on whether 24x24 CSS px (WCAG 2.2) or 44x44 (Apple HIG) applies to a floating control in a dense operator view.
- **contrast-ratio**: NEEDS REVIEW: Not implemented in source. Text, glyph and tint colors are theme tokens (`apt-text-muted`, `apt-text-dim`, `apt-red`, `apt-green`, `apt-blue`, `apt-orange`) and the numbers and times use the dim color at 12px; whether any theme meets 4.5:1 needs measured token values per theme.

## Conformance Test Vectors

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

## Edge Cases

- **Empty lines**: With `lines` empty the component MUST show the empty label and no button. The effect that follows or flags new lines does nothing when there is no newest line.
- **Lines cleared while a button shows**: The unseen flag is not reset by an empty list, so the "Jump to latest" button stays until it is clicked or the reader scrolls to the end. The source does not handle this case.
- **Lines fewer than the height**: Content that does not fill the list leaves the distance from the end at zero, so the list stays in the following state.
- **Trimming at maxLines**: Only the newest `maxLines` render. Trimming alone does not mark lines unseen; only a change of the newest `seq` does.
- **Newest seq unchanged**: If new content arrives with the same newest `seq` (a line replaced in place, or a lower line prepended), the component does not scroll and does not flag unseen. The follow logic watches only the last `seq`.
- **maxLines zero or negative**: With a non-empty `lines`, a `maxLines` of 0 slices from the end of the array and shows no rows, so the empty label appears; a negative value slices from past the end and does the same. The source has no guard or validation, so a host SHOULD NOT pass either.
- **Duplicate seq**: Rows are keyed by `seq`, which the source says is unique. Duplicates are not detected and produce duplicate React keys.
- **Very long text**: A long line does not wrap (`white-space: pre`); the list scrolls horizontally. The text column is never truncated.
- **Multiline or indented text**: Newlines and runs of spaces in `text` are preserved.
- **Unknown kind**: Falls back to info styling; see **kind-fallback**.
- **Unparseable time**: Shows a blank time column; see **time-blank**.
- **Burst of lines while reading**: The list does not move; the button appears once. Further lines do not change it.
- **Burst of lines while following**: Each change of the newest `seq` scrolls to the end after layout, before paint, so the reader does not see the list jump.
- **Concurrent access**: Not applicable: state lives in one component instance, updated from the browser's single UI thread. Rapid prop updates are applied in order.
- **Error states, network and offline**: Not applicable: the component performs no I/O and has no error state; the host decides how failures in its stream appear, for example by adding an error line.

## Configuration

| Option | Type | Default | Description |
|--------|------|---------|-------------|
| `lines` | `readonly LogTailLine[]` | (required) | The stream's lines in order. Each has `seq` (number, unique), `kind` ("info", "start", "ok", "warn" or "error"), `text` (string) and optional `at` (backend timestamp string or null). |
| `title` | `string` | `undefined` | Heading above the card and accessible name of the log region. |
| `numbered` | `boolean` | `true` | Show each line's `seq`, zero-padded to four digits. |
| `timestamps` | `boolean` | `true` | Show each line's `HH:MM:SS` in local time. |
| `maxLines` | `number` | `500` | Only the newest this many lines are kept. |
| `height` | `number \| string` | `320` | The most the list grows to before it scrolls; any CSS length, or pixels. |
| `emptyLabel` | `string` | `"No lines yet."` | Text shown when there are no lines. |
| `className` | `string` | `undefined` | Extra classes for the root element. |

The module also exports `formatLogTime(at)`, which returns `HH:MM:SS` in local time, or an empty string for a missing or unparseable value, and the `LogTailKind`, `LogTailLine` and `LogTailProps` types.

## Deep Linking

Not applicable: LogTail is an inline display block and reads or writes no URL or route.

## Localization

| String Key | Default (en) | Context |
|-----------|-------------|---------|
| `log_tail.empty` | "No lines yet." | Default `emptyLabel` (overridable by the host) |
| `log_tail.jump_to_latest` | "Jump to latest" | Label of the button that appears while newer lines are unseen |

"Jump to latest" is hardcoded English with no override prop. The time is formatted as `HH:MM:SS` by hand in 24-hour form and does not follow the user's locale; it does follow the user's time zone. `title`, line `text` and `emptyLabel` are the host's to translate. The layout uses physical placement for the jump button (`right` and `bottom`) and right alignment for the number column, so a right-to-left layout is not mirrored.

## Accessibility Options

| Option | Behavior |
|--------|----------|
| Reduce Motion | Not handled: LogTail itself defines no animation and scrolls by setting the scroll position directly rather than smoothly, but the jump button is the shared Button, whose base classes include `transition-all` and a one-pixel press dip, with no reduced-motion branch. |
| Increase Contrast | Not handled: no contrast-preference branch; contrast depends on the theme tokens named under Accessibility. |
| Differentiate Without Color | A line's kind is shown by both a glyph and a color, and an error row also gets a tint. The glyph is hidden from assistive technology; see the open question on `kind-announced`. |

## Feature Flags

Not applicable: the source has no flag lookup; whether LogTail appears is the host's concern.

## Analytics

Not applicable: the source emits no events and has no callback props; the host cannot observe scrolling or the jump button.

## Privacy

- **Data collected**: None. The component displays lines it is given.
- **Storage**: None. The only state is an in-memory unseen flag and a following flag.
- **Transmission**: None.
- **Retention**: None; at most the newest `maxLines` lines are rendered.

## Logging

Not applicable: the source performs no logging.

## Platform Notes

- **SwiftUI**: Source platform is web, so this is translation guidance. Use a `ScrollViewReader` around a `ScrollView` holding a `LazyVStack(alignment: .leading)` of rows, each an `HStack` of a monospaced `Text(String(format: "%04d", seq))`, a `Text` time built with `Date.FormatStyle` (`hour().minute().second()` in 24-hour form), a glyph `Text` with `accessibilityHidden(true)` and the line `Text` with `lineLimit(1)` inside a horizontal `ScrollView` or `fixedSize`. Follow the end by calling `scrollTo(lastSeq, anchor: .bottom)` from `onChange(of: lastSeq)` only while a `following` flag is true; detect scroll position with a `GeometryReader` preference key on a bottom sentinel, because SwiftUI has no scroll callback before iOS 18 (`onScrollGeometryChange` from iOS 18 and macOS 15 is the direct equivalent of the 24pt slop test). Overlay a `Button("Jump to latest")` aligned bottom-trailing. Set `accessibilityElement(children: .contain)` on the list, and add a label per kind since the web glyph is hidden.
- **Compose**: Use a `LazyColumn` with `rememberLazyListState()`. Derive `atBottom` from `derivedStateOf` comparing the last visible item index with `totalItemsCount - 1` (the 24px slop becomes whether the last item is at least partly visible), and call `animateScrollToItem` or `scrollToItem(lastIndex)` from a `LaunchedEffect(lastSeq)` when following. Set `following` from `snapshotFlow` of the list state, updating only on user-driven scrolls (`state.isScrollInProgress`). Rows are `Row`s with a monospaced `Text`; use `softWrap = false` and `horizontalScroll`. Place a `FilledTonalButton` (or `SuggestionChip`) in a `Box` with `Modifier.align(Alignment.BottomEnd)` while `unseen` is true. For the live region use `Modifier.semantics { liveRegion = LiveRegionMode.Polite }` on the list container, and hide the glyph with `clearAndSetSemantics {}`.
- **React/Web**: `packages/web/packages/ui/src/blocks/log-tail.tsx`. A client component (`"use client"`) using `useRef`, `useState` and `useLayoutEffect`; the layout effect scrolls before paint, which is what keeps a followed list from flashing. Classes come from the app's `apt-*` Tailwind tokens and the `cn` helper. The jump control is the shared `Button` (secondary variant, extra-small size) with the `ArrowDown` icon from `lucide-react`, and the time uses `parseBackendTimestamp` from `../lib/timestamps`. Tests are in `src/__tests__/site-elements-b.test.tsx`. It is also rendered by the `site-renderer` package's status element (`src/elements/status.tsx`).
- **AppKit / UIKit**: On iOS use a `UITableView` or a `UICollectionView` with a diffable data source, monospaced `UILabel`s for the number and time and `isAccessibilityElement = false` on the glyph label. Decide following from `scrollViewDidScroll` by comparing `contentOffset.y + bounds.height` with `contentSize.height` using a 24pt slop, and call `scrollToRow(at:at:animated:)` with `animated: false` after `performBatchUpdates` when following. A floating `UIButton` with `UIButton.Configuration.tinted()` pinned to the bottom-trailing safe area is the jump control. Post `UIAccessibility.post(notification: .announcement)` for new lines, since UIKit has no polite live region. On macOS use an `NSScrollView` over an `NSTableView` and observe `NSView.boundsDidChangeNotification` on the clip view for the same test.
- **WinUI 3**: Put an `ItemsRepeater` with a `StackLayout` inside a `ScrollViewer x:Name="LogScroll"` (`VerticalScrollBarVisibility="Auto"`, `HorizontalScrollBarVisibility="Auto"`, `MaxHeight` bound to `height`, `IsTabStop="True"`, `TabNavigation="Once"`). The row `DataTemplate` is a `Grid` with four `Auto` columns (number, time, glyph, text) and `ColumnSpacing="10"`; use `TextBlock` with `FontFamily="Consolas"`, `FontSize="12"`, `IsTextSelectionEnabled="False"` on the number and `TextWrapping="NoWrap"` on the text. Bind the glyph's and row's brushes through a `DataTemplateSelector` or a converter keyed on kind, using `SystemFillColorCriticalBrush`, `SystemFillColorSuccessBrush`, `SystemFillColorCautionBrush`, `AccentFillColorDefaultBrush` and `TextFillColorTertiaryBrush`, and `SystemFillColorCriticalBackgroundBrush` for the error tint. Track following in the `ViewChanged` handler: following is `ExtentHeight - VerticalOffset - ViewportHeight <= 24`; when `lastSeq` changes and following, call `ChangeView(null, ScrollableHeight, null, true)` (disable animation) after `UpdateLayout`. Float the jump control as a `Button` (`Style="{StaticResource AccentButtonStyle}"` or the default) in the same `Grid` as the `ScrollViewer` with `HorizontalAlignment="Right"`, `VerticalAlignment="Bottom"`, `Margin="0,0,12,10"` and `Visibility` bound to `Unseen`; it is shown and hidden through a `VisualStateManager` group with `Following` and `Unseen` states. For the live region set `AutomationProperties.LiveSetting="Polite"` on the list and raise `AutomationPeer.RaiseNotificationEvent` for each added line, set `AutomationProperties.AccessibilityView="Raw"` on the glyph `TextBlock`, and give the `ScrollViewer` an `AutomationProperties.Name` from `title`. The `ScrollViewer` takes arrow, Page and Home/End keys natively once it has focus, and the default `FocusVisualPrimaryBrush` gives the ring.

## Reference Implementations

| Platform | Location | Conformance |
|----------|----------|-------------|
| web | `packages/web/packages/ui/src/blocks/log-tail.tsx` | unverified |

## Design Decisions

**Decision**: "At the bottom" is measured only in the scroll handler, never when lines arrive, with a 24px slop.
**Rationale**: The source comment says a burst of lines must not drag a reader back down from what they were reading. If the check ran on arrival, the new content would already have pushed the list away from the end, and the check would wrongly decide the reader had left it. The slop lets a reader a few pixels short of the end, from rounding or a partial line, still follow.
**Approved**: pending

**Decision**: Following and the unseen flag follow only the newest line's `seq`, not the line count.
**Rationale**: Keying the effect on the last `seq` means trimming to `maxLines` does not count as a new line, and a re-render with the same lines does nothing. The cost is that a replacement of the newest line in place with the same `seq` is not scrolled to or flagged.
**Approved**: pending

**Decision**: The following flag is a ref and the unseen flag is state.
**Rationale**: The following flag is read in the layout effect and written on every scroll event and never drives rendering, so a ref avoids a re-render per scroll event. The unseen flag decides whether the button appears, so it is state.
**Approved**: pending

**Decision**: The list scrolls by assigning `scrollTop` in a layout effect, not by smooth scrolling.
**Rationale**: Assigning before paint keeps the list from flashing to the old position, and a jump is instant, so no motion preference needs handling.
**Approved**: pending

**Decision**: A line's kind is shown by a decorative, assistive-technology-hidden glyph and color, and only error rows get a tint.
**Rationale**: The glyph and color match the ADH Sites mockup. Hiding the glyph keeps symbols such as the right-pointing triangle from being read aloud, at the cost of the open question on `kind-announced`.
**Approved**: pending

**Decision**: The time column is rendered, empty, when a line has no usable time, rather than omitted.
**Rationale**: An empty column keeps the glyph and text of every row aligned with rows that have a time. The source falls back to an empty string rather than the raw text because a raw value would be noise in a narrow column.
**Approved**: pending

**Decision**: `maxLines`, `height` and the default labels are fixed defaults of 500, 320 and "No lines yet.", and the lines are not virtualized.
**Rationale**: Capping at the newest 500 lines bounds the number of DOM rows, which is how the source keeps a long stream cheap without a virtual list. A host that needs more history raises `maxLines`.
**Approved**: pending

**Decision**: The shared Button, the shared timestamp parser and the shared `cn` helper are used rather than local code.
**Rationale**: The jump control matches every other button, and the backend's zone-less Postgres timestamps are parsed by the one module that knows that rule, so a line's time cannot be shifted by the viewer's offset.
**Approved**: pending

## Compliance

| Check | Status | Category |
|-------|--------|----------|
| should-separate-ui-logic-and-data ([adc.principle.separation-of-concerns](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/1357be12-5a58-4143-a570-849c114770c5)) | passed | best-practices |
| must-unit-test-business-logic ([adc.guideline.implementing.testing.testing](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/42220186-4305-45cd-8e7d-a8d1172b6fbd)) | partial | best-practices |
| must-support-keyboard-and-switch-control ([adc.guideline.implementing.accessibility.accessibility](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/3d970d6a-2d71-48f3-9f84-69c1d823d6e8)) | passed | accessibility |
| must-fully-support-screen-readers ([adc.guideline.implementing.accessibility.accessibility](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/3d970d6a-2d71-48f3-9f84-69c1d823d6e8)) | partial | accessibility |
| should-follow-wai-aria-authoring-practices ([adc.guideline.implementing.accessibility.accessibility](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/3d970d6a-2d71-48f3-9f84-69c1d823d6e8)) | passed | accessibility |
| must-size-targets-for-accurate-input ([adc.guideline.implementing.ui.touch-click-targets](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/73b254b4-c611-434a-a9f4-67c8a7155576)) | partial | accessibility |
| must-make-user-facing-strings-localizable ([adc.guideline.implementing.internationalization.localization](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/57cbdb9d-4cf7-4a39-bdd8-99d28be983ca)) | partial | internationalization |

LogTail keeps display, scrolling and the follow rule in one component and leaves line data, ordering and time parsing to the host and a shared module, so should-separate-ui-logic-and-data passes. must-unit-test-business-logic is partial: five tests cover trimming, numbering, the live region, the follow and jump flow and the empty label, but nothing tests `formatLogTime`, the hidden columns, the kind styling and fallback, the title, or the 24px threshold. must-support-keyboard-and-switch-control passes because the list is a focus stop and the button is native. must-fully-support-screen-readers is partial because the log region announces new lines but a line's kind is not announced (the open question on `kind-announced`). should-follow-wai-aria-authoring-practices passes: a `section`, a heading and a log role. must-size-targets-for-accurate-input is partial and the open question on `must-size-targets-for-accurate-input` records why. must-make-user-facing-strings-localizable is partial because "Jump to latest" has no override and the default empty label is English, though the empty label can be overridden.

## Change History

| Version | Date | Author | Summary |
|---------|------|--------|---------|
| 1.0.1 | 2027-01-01 | Mike Fullerton | Compliance cites guideline rules in place of the retired compliance checks |
