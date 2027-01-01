---
id: 97fd36fe-589c-451b-9f89-f500c8802341
title: "CodeSnippet"
type: ingredient
version: 2.0.1
status: review
language: en
created: 2026-12-01
modified: 2027-01-01
author: Mike Fullerton
copyright: 2026 Mike Fullerton
license: MIT
summary: "A bordered monospace code block that scrolls sideways, with an optional uppercase language label and a copy button; plain text, no syntax highlighting."
platforms:
  - typescript
  - web
tags:
  - component
  - code
  - clipboard
  - ui
depends-on: []
related:
  - ecaba9e2-de10-45ac-80d8-398e9ab02626
references: []
approved-by: ""
approved-date: ""
---

# CodeSnippet

## Overview

The shared `CodeSnippet` in `@adh-sdk/ui`: a bordered block that shows a piece of code verbatim in a monospace face. Per the source comment it "follows the Code card in the ADH Sites elements mockup" (`pre.code`): the block scrolls sideways instead of wrapping (or wraps, with `wrap`), the language appears as a small label, and a copy button sits in the top-right corner.

It takes three props: `code` (the text, required), `language` (an optional label) and `className`. The source states that there is no syntax highlighting: "`ui` cannot import a highlighter, so the code renders as plain text."

The copy button is the shared [adc.recipe.ui.copy-button](cookbook:ecaba9e2-de10-45ac-80d8-398e9ab02626) with the label `Copy code`; the clipboard behavior, the success flash and the silent failure on a denied clipboard all belong to it. `CodeSnippet` is stateless and is marked `"use client"` because the copy button is a client component.

## Behavioral Requirements

- **renders-code-verbatim**: The component MUST render the `code` string as the text of a `code` element inside a `pre` element, with no transformation of its characters.
- **preserves-whitespace**: The component MUST keep spaces and line breaks in `code` as written (`whitespace-pre` on the `code` element, or `whitespace-pre-wrap` with `wrap`).
- **no-highlighting**: The component MUST NOT apply syntax highlighting; the code is one run of plain text with one color.
- **scrolls-horizontally**: Without `wrap`, the component MUST let the `pre` scroll horizontally when a line is wider than the block (`overflow-x-auto`).
- **no-line-wrap**: Without `wrap`, the component MUST NOT wrap a long line onto a second line.
- **wraps-when-asked**: With `wrap`, the component MUST wrap a long line inside the block, breaking anywhere when a word is wider than it (`whitespace-pre-wrap` on the `pre` and the `code`, `overflow-wrap: anywhere` on the `code`), and MUST NOT scroll sideways.
- **never-widens-container**: The outer block MUST be able to shrink below its content's width (`min-w-0`), so a long line never widens a flex or grid container.
- **marks-slot**: The component MUST set `data-slot="code-snippet"` on its outer `div`.
- **language-label-shown**: When `language` is a non-empty string, the component MUST render it in a `span` marked `data-slot="code-snippet-language"`.
- **language-label-uppercase**: The language label MUST be displayed in uppercase mono type by CSS (`uppercase`), leaving the stored text in its original case.
- **language-label-omitted**: When `language` is omitted or an empty string, the component MUST NOT render the language `span`.
- **language-not-used-elsewhere**: The component MUST NOT change highlighting, copy output or layout based on the value of `language`; it is a display label only.
- **copy-button-present**: The component MUST render one copy button whose accessible name is `Copy code`.
- **copy-copies-code**: Activating the copy button MUST copy the exact `code` string, unmodified.
- **copy-reads-current-code**: The text to copy MUST be read from the `code` prop at click time.
- **copy-overlay-position**: The copy button and the language label MUST sit in a flex row pinned `0.5rem` from the top and right edges of the outer block (`absolute right-2 top-2`), with a `0.5rem` gap between them.
- **label-before-button**: The language label MUST come before the copy button in that row, so the label sits to the left of the button.
- **reserves-overlay-space**: The `pre` MUST reserve `6rem` of right padding (`pr-24`) so the first line is not covered by the overlay row.
- **clips-corners**: The outer block MUST clip its content to its rounded corners (`overflow-hidden`, `rounded-lg`).
- **merges-classname**: The component MUST merge `className` onto the outer `div` through `cn()`, after its own classes.
- **empty-code-copies-nothing**: When `code` is the empty string, activating the copy button MUST NOT write to the clipboard.
- **focus-scroll-access**: NEEDS REVIEW: Not implemented in source. The scrolling `pre` has no `tabindex` and no accessible name, so a keyboard-only user may be unable to scroll a long line; testing in the target browsers would settle whether the `pre` needs `tabindex="0"` and a label.

## Appearance

- **Corner radius**: `rounded-lg` on the outer block.
- **Padding**: on the `pre`, `0.625rem` vertical (`py-2.5`) × `0.875rem` left (`px-3.5`), with the right side set to `6rem` (`pr-24`) for the overlay row.
- **Font**: mono family; code at `0.78rem` with relaxed line height (`leading-relaxed`); the label at `0.65rem`, uppercase, letter spacing `0.08em`.
- **Background**: `apt-surface-2` on the outer block; the `pre` is transparent.
- **Foreground/Text**: code in `apt-text`; the language label in `apt-text-dim`.
- **Border**: 1px (`border`), `apt-border`, on the outer block.
- **Shadow**: none.
- **Min/Max size**: no constraints; the block fills its container's width as a block-level `div` and never grows past it, because overflow scrolls inside the `pre`. The `pre` has `m-0`, so it adds no default margin.

The copy button itself is `size-6` (24px; the shared `Button` can raise that floor through its `--adh-button-min-height` and `--adh-button-min-width` custom properties when a surface sets them) and is described in [adc.recipe.ui.copy-button](cookbook:ecaba9e2-de10-45ac-80d8-398e9ab02626).

## States

| State | Appearance change |
|-------|------------------|
| Default | Bordered block with the code, the optional label and the copy button |
| With language | The uppercase label appears to the left of the copy button |
| Without language | No label; only the copy button sits in the corner |
| Copied | The copy button flashes a check in `apt-green` for 1200ms; this state belongs to the copy button, the snippet itself does not change |
| Overflowing | A horizontal scrollbar appears on the `pre` when a line is wider than the block; with `wrap`, the line wraps instead and the block grows taller |
| Pressed | Not applicable: the snippet is not a control; only the nested copy button is pressable, and it owns its own pressed styling. |
| Disabled | Not applicable: the component has no disabled prop or styling. |
| Focused | Not applicable: the snippet adds no focus styling; the nested copy button is the only focusable element it renders. |
| Loading | Not applicable: the code is a synchronous prop and nothing loads. |

## Accessibility

- **Role/trait**: none is set. The code is exposed as a `pre` containing a `code` element, so it is read as preformatted code text.
- **Label requirements**: the copy button's accessible name is `Copy code` (set by `CodeSnippet` as the `label`); the language label is visible text in the flow of the overlay row.
- **State announcements**: Not applicable: `CodeSnippet` has no state of its own. The copy button changes its title to `Copied!` and swaps its icon, but the source adds no live region.
- **Keyboard path**: the copy button is a native `button`, so it takes focus and activates from the keyboard. The scrolling `pre` is covered by the open question on `focus-scroll-access`.
- **Tap target**: NEEDS REVIEW: Not implemented in source. The copy button is `size-6` (24px), below the 44×44pt Apple and 48×48dp Android minimums and below the 44 CSS pixel target of WCAG 2.1 success criterion 2.5.5 (level AAA); a decision on whether a desktop-web 24px target is acceptable here would settle it.
- **Contrast**: NEEDS REVIEW: Not implemented in source. The label is drawn at `0.65rem` in `apt-text-dim` on `apt-surface-2` and the code in `apt-text` at `0.78rem`; the source states no ratio, and measuring those token pairs against WCAG 2.1 AA (4.5:1) would settle it.

## Conformance Test Vectors

Tests sit beside the component in `packages/web/packages/ui/src/__tests__/site-elements-a.test.tsx` (the `CodeSnippet` describe block). Vectors 001, 002 and 003 are drawn from its two tests; the others, including 004, are derived from the source.

| ID | Requirements | Input | Expected |
|----|-------------|-------|----------|
| code-snippet-001 | renders-code-verbatim, copy-button-present | `code="adh sites data put <run> /progress"`, `language="bash"` (test "renders the code as text in a pre/code with a language label and copy button") | `pre > code` text equals the code string exactly; a button named `Copy code` exists |
| code-snippet-002 | language-label-shown | same input | the element with `data-slot="code-snippet-language"` has text `bash` |
| code-snippet-003 | language-label-omitted | `code="x"`, no `language` (test "omits the language label when none is given") | no element with `data-slot="code-snippet-language"` |
| code-snippet-004 | language-label-omitted | `code="x"`, `language=""` | no element with `data-slot="code-snippet-language"` |
| code-snippet-005 | marks-slot | any render | the outer `div` has `data-slot="code-snippet"` |
| code-snippet-006 | preserves-whitespace, no-line-wrap | `code="a\n  b"` | the `code` element has class `whitespace-pre` and its text is `a`, a newline, two spaces, `b` |
| code-snippet-007 | scrolls-horizontally, reserves-overlay-space | any render | the `pre` has classes `overflow-x-auto` and `pr-24` |
| code-snippet-008 | copy-copies-code | clipboard write stubbed; `code="npm test"`; click `Copy code` | the stub is called once with `npm test` |
| code-snippet-009 | empty-code-copies-nothing | clipboard write stubbed; `code=""`; click `Copy code` | the stub is not called |
| code-snippet-010 | merges-classname | `className="mt-4"` | the outer `div` class contains `mt-4` and `border-apt-border` |
| code-snippet-011 | no-highlighting | `code="const x = 1"` | the `code` element contains one text node and no child elements |
| code-snippet-012 | language-label-uppercase, language-not-used-elsewhere | `language="bash"` then `language="python"`, same `code` | the label text is the given value with class `uppercase`; the `pre` markup and the copied text are identical in both renders |
| code-snippet-013 | label-before-button, copy-overlay-position | `language="bash"` | in the overlay row (`absolute right-2 top-2`) the label `span` precedes the button |
| code-snippet-014 | copy-reads-current-code | render with `code="one"`, rerender with `code="two"`, click `Copy code` | the stub is called with `two` |
| code-snippet-015 | wraps-when-asked, never-widens-container | `code="adh sites data put …"`, `wrap` | the `pre` has `whitespace-pre-wrap` and not `overflow-x-auto`; the `code` has `whitespace-pre-wrap`; the outer `div` has `min-w-0` |
## Edge Cases

- **Empty `code`.** The block renders an empty `pre`/`code` with the copy button; the copy button does nothing because the empty string is not copied (MUST, via the shared `CopyButton`).
- **Empty `language`.** An empty string is falsy, so no label renders (MUST).
- **Very long line.** The line does not wrap; the `pre` scrolls horizontally (MUST). With `wrap`, it wraps inside the block, breaking inside a word when it has to (MUST). Either way the block never grows wider than its container.
- **Many lines.** The block grows in height with the line count; the source sets no maximum height and no vertical scroll (MUST NOT truncate).
- **Long language name.** The label has no truncation and sits in an absolutely positioned row. A name wider than about `3.5rem` (the `6rem` reserve minus the `0.5rem` right inset, the 24px button and the `0.5rem` gap) can overlap the first line of code; the source does not guard against it (SHOULD keep names short).
- **Short first line.** The `pre` reserves `6rem` on the right even when the first line is short, so the code never sits under the overlay row (MUST).
- **HTML-like text.** `code` is rendered as a React text child, so markup characters such as angle brackets are shown literally and not interpreted (MUST).
- **Clipboard unavailable or denied.** Not handled by `CodeSnippet`; the shared copy button treats a failed write as a silent no-op, so no error is shown to the user (MUST NOT show an error, per its recipe).
- **Concurrent access.** Not applicable: the component is a pure function of its props with no shared state; the only timer belongs to the copy button.
- **Offline or disconnected state.** Not applicable: the component makes no network request and copying uses the local clipboard.
- **Prop changes.** Because the text is read when the button is clicked, a changed `code` prop is what gets copied, not the value from first render.

## Configuration

| Option | Type | Default | Description |
|--------|------|---------|-------------|
| `code` | `string` | required | The code, rendered verbatim as text and copied by the button. |
| `language` | `string` | none | Optional label shown in uppercase beside the copy button; omit for no label. |
| `wrap` | `boolean` | `false` | Wrap long lines inside the box instead of scrolling it sideways; for a narrow surface such as a dialog. Line breaks in `code` stay, and copy still copies `code` exactly. |
| `className` | `string` | none | Extra classes merged onto the outer block through `cn()`. |

## Deep Linking

Not applicable: CodeSnippet is a display block with no navigation behavior; the source defines no URL or anchor.

## Localization

| String Key | Default (en) | Context |
|-----------|-------------|---------|
| (hardcoded) | `Copy code` | Accessible name of the copy button; set in the source as a literal and not externalized. |
| (hardcoded) | `Copied!` | Title of the copy button after a successful copy; set inside the shared `CopyButton`. |

The code and the language label come from the consumer. The code is rendered verbatim and is not translated; the label is shown as given, with `uppercase` applied by CSS.

## Accessibility Options

| Option | Behavior |
|--------|----------|
| Reduce Motion | Not applicable: the snippet has no animation; the copy button's check flash is a timed icon swap, covered in its own recipe. |
| Increase Contrast | Not applicable: the component reads no contrast preference; colors come from the `apt-*` tokens. |
| Differentiate Without Color | Not applicable: the snippet conveys no meaning by color; the copied state in the button is shown by an icon swap as well as a green tint. |

## Feature Flags

Not applicable: CodeSnippet is a primitive library component; the source contains no flag check, and flagging belongs to consuming applications.

## Analytics

Not applicable: the source emits no events; the copy button's `onCopied` callback is not wired by `CodeSnippet`.

## Privacy

- **Data collected**: None.
- **Storage**: None; the component keeps no state.
- **Transmission**: None from the component. When the user activates the copy button, the code text is written to the system clipboard, which other applications can read.
- **Retention**: Not applicable: the component retains nothing; the clipboard's contents are managed by the operating system.

## Logging

Not applicable: CodeSnippet has no branching logic that could fail and the source logs nothing.

## Platform Notes

- **SwiftUI**: Compose a `ScrollView(.horizontal)` holding a `Text(code)` with `.font(.system(.callout, design: .monospaced))`, `.fixedSize(horizontal: true, vertical: false)` so lines do not wrap and `.textSelection(.enabled)`. Wrap it in a `ZStack(alignment: .topTrailing)` with the label and a `Button` bearing a `Label("Copy code", systemImage: "doc.on.doc")` that calls `UIPasteboard.general.string = code` (`NSPasteboard` on macOS). Apply `.background(...)` plus `.clipShape(RoundedRectangle(cornerRadius: 8))` and `.overlay(RoundedRectangle(cornerRadius: 8).stroke(...))`. Add trailing padding so the first line clears the overlay.
- **Compose**: Use a `Surface` with `shape = RoundedCornerShape(8.dp)` and `border = BorderStroke(1.dp, ...)`, containing a `Box`. Put a `Text(code, fontFamily = FontFamily.Monospace, softWrap = false)` inside `Modifier.horizontalScroll(rememberScrollState())`, and an `IconButton` with `contentDescription = "Copy code"` aligned `Alignment.TopEnd` that calls `LocalClipboardManager.current.setText(AnnotatedString(code))`. Material 3 sets a 48dp minimum touch target on `IconButton`, which is larger than the source's 24px button.
- **React/Web**: Source is `packages/web/packages/ui/src/components/code-snippet.tsx`: a function component marked `"use client"`, using `cn()` from `../lib/utils` and `CopyButton` from `./copy-button`. The block is `div[data-slot="code-snippet"]` holding an absolute overlay row and a `pre` with a `code` child. Colors are Tailwind `apt-*` tokens. Its tests are in `packages/web/packages/ui/src/__tests__/site-elements-a.test.tsx`. A consumer who wants highlighting must do it outside `ui` and cannot pass markup, because `code` is a string.
- **AppKit / UIKit**: Use an `NSScrollView` (AppKit) or `UIScrollView` (UIKit) holding a non-wrapping, non-editable `NSTextView` or `UITextView` with a monospaced system font (`NSFont.monospacedSystemFont(ofSize:weight:)` or `UIFont.monospacedSystemFont`), `textContainer.widthTracksTextView = false` and a very large container width so lines scroll sideways instead of wrapping. Round the container with `layer.cornerRadius`, `layer.borderWidth = 1` and `masksToBounds = true`. Place the label and a copy button over the top-right corner and write to `NSPasteboard.general` or `UIPasteboard.general`.
- **WinUI 3**: Build it from a `Border` (`CornerRadius="8"`, `BorderThickness="1"`, `BorderBrush` and `Background` bound to theme brushes) holding a `Grid`. Row content is a `ScrollViewer HorizontalScrollBarVisibility="Auto" VerticalScrollBarVisibility="Disabled"` around a `TextBlock` with `FontFamily="Consolas"`, `FontSize="12.5"`, `TextWrapping="NoWrap"`, `IsTextSelectionEnabled="True"` and `Padding="14,10,96,10"` so the first line clears the overlay (the 96 matches the source's 6rem). In the same `Grid`, a `StackPanel Orientation="Horizontal" Spacing="8" HorizontalAlignment="Right" VerticalAlignment="Top" Margin="8"` holds a `TextBlock` for the label (`CharacterSpacing="80"`, uppercased in the view model because `TextBlock` has no text-case property) and a `Button` with a `FontIcon` glyph for copy, `AutomationProperties.Name="Copy code"` and `ToolTipService.ToolTip="Copy code"`. On click, call `Windows.ApplicationModel.DataTransfer.Clipboard.SetContent` with a `DataPackage` whose `SetText(code)` is set. Make the scrolling area keyboard reachable with `IsTabStop="True"` on the `ScrollViewer`, which the source does not do for its `pre`, and swap the icon to `Accept` for about 1.2 seconds with a `VisualStateManager` state or a `DispatcherTimer`. Take brushes from `ThemeResource` dictionaries so Light, Dark and HighContrast themes each supply a value.

## Reference Implementations

| Platform | Location | Conformance |
|----------|----------|-------------|
| web | `packages/web/packages/ui/src/components/code-snippet.tsx` | confirmed (2.0.0) |

## Design Decisions

**Decision**: The code renders as plain text with no syntax highlighting.
**Rationale**: The source comment states that `ui` cannot import a highlighter, so the shared layer stays dependency-free and any highlighting has to live outside it.
**Approved**: pending

**Decision**: The block scrolls sideways and never wraps (`overflow-x-auto` on the `pre`, `whitespace-pre` on the `code`).
**Rationale**: The source comment describes "a bordered monospace block that scrolls sideways", following the mockup's `pre.code`, so that command lines and indentation keep their shape.
**Approved**: pending

**Decision**: A `wrap` option wraps long lines inside the box instead, and the block always carries `min-w-0`.
**Rationale**: In a dialog's grid, a long command's min-content width widened the whole dialog and gave it a horizontal scrollbar; wrapping in place keeps the command readable in a narrow surface, and copying still reads `code` itself, so the pasted command is unchanged.
**Approved**: pending

**Decision**: The language label and the copy button are absolutely positioned over the block, and the `pre` reserves `6rem` of right padding instead of laying them out in a header row.
**Rationale**: The overlay keeps the block a single bordered surface as in the mockup; the fixed padding is a trade-off that works only while the label is short, which is why a long language name can collide with code.
**Approved**: pending

**Decision**: The copy button is the shared `CopyButton` with the fixed label `Copy code`, and the text is supplied by a getter reading `code` at click time.
**Rationale**: Every copy affordance stays one component, and the getter form is the shared button's own contract; it also means an empty `code` copies nothing.
**Approved**: pending

**Decision**: The language is a display label only and has no effect on rendering or copying.
**Rationale**: Without a highlighter there is nothing for it to select; the source renders it in a `span` and uses it nowhere else.
**Approved**: pending

## Compliance

| Check | Status | Category |
|-------|--------|----------|
| should-follow-wai-aria-authoring-practices ([adc.guideline.implementing.accessibility.accessibility](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/3d970d6a-2d71-48f3-9f84-69c1d823d6e8)) | passed | Accessibility |
| must-support-keyboard-and-switch-control ([adc.guideline.implementing.accessibility.accessibility](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/3d970d6a-2d71-48f3-9f84-69c1d823d6e8)) | partial | Accessibility |
| must-size-targets-for-accurate-input ([adc.guideline.implementing.ui.touch-click-targets](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/73b254b4-c611-434a-a9f4-67c8a7155576)) | failed | Accessibility |
| must-make-user-facing-strings-localizable ([adc.guideline.implementing.internationalization.localization](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/57cbdb9d-4cf7-4a39-bdd8-99d28be983ca)) | failed | Internationalization |
| must-support-full-unicode ([adc.guideline.implementing.internationalization.localization](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/57cbdb9d-4cf7-4a39-bdd8-99d28be983ca)) | passed | Internationalization |
| should-separate-ui-logic-and-data ([adc.principle.separation-of-concerns](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/1357be12-5a58-4143-a570-849c114770c5)) | passed | Best Practices |
| must-unit-test-business-logic ([adc.guideline.implementing.testing.testing](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/42220186-4305-45cd-8e7d-a8d1172b6fbd)) | partial | Best Practices |

`should-follow-wai-aria-authoring-practices` passes because the code sits in `pre` and `code` elements and the copy control is a real button. `must-support-keyboard-and-switch-control` is partial: the button is reachable, but the scrolling `pre` has no `tabindex`. `must-size-targets-for-accurate-input` fails because the copy button is 24px. `must-make-user-facing-strings-localizable` fails because `Copy code` is a literal in the source. `must-support-full-unicode` passes because `code` is rendered as a text child without transformation. `should-separate-ui-logic-and-data` passes: the component only lays out a block and delegates copying to `CopyButton` and class merging to `cn()`. `must-unit-test-business-logic` is partial: the two tests in `site-elements-a.test.tsx` cover the markup, the language label and its omission, but not the copy action, the empty-string case, `className` merging or the layout classes.

## Change History

| Version | Date | Author | Summary |
|---------|------|--------|---------|
| 2.0.1 | 2027-01-01 | Mike Fullerton | Compliance cites guideline rules in place of the retired compliance checks |
| 2.0.0 | 2026-12-02 | Mike Fullerton | Add wrap option (wraps inside the box) and min-w-0 so a long line never widens its container |
