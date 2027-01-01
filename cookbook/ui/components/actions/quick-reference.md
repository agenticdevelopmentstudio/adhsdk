---
id: 40a6b717-cbdb-4d49-9f98-b318668b396c
title: "Syntax Quick Reference"
type: ingredient
version: 2.0.1
status: review
language: en
created: 2026-09-22
modified: 2027-01-01
author: Mike Fullerton
copyright: 2026 Mike Fullerton
license: MIT
summary: "Toolbar control that opens a dismissible popover displaying a syntax cheatsheet for language features."
platforms:
  - typescript
  - web
tags:
  - toolbar
  - popover
  - cheatsheet
  - reference
depends-on:
  - c61a220c-b63e-4dcd-a12b-715de20f7b5d
related: []
references: []
approved-by: ""
approved-date: ""
---

# Syntax Quick Reference

## Overview

A toolbar control that opens a dismissible popover listing a language syntax cheatsheet. The component provides a reusable shell for displaying reference material as labeled code examples. It is language-agnostic: the entries (label and syntax pairs) are provided by the consumer. Built on the shared Popover primitive, it inherits outside-click and Escape dismissal, plus automatic focus restoration to the trigger button on close.

## Behavioral Requirements

- **trigger-button-style**: The trigger MUST render as a subdued (non-primary) button at a small size, so it reads as a toolbar utility rather than a call to action. (Web: `variant="outline" size="sm"` — see React/Web platform note.)
- **trigger-book-icon**: The trigger MUST display a book icon positioned at the inline start of any visible label. (Web: lucide-react `BookText` — see React/Web platform note.)
- **trigger-accessible-name**: The trigger MUST have an `aria-label` set to the `ariaLabel` prop. The component does not validate or derive it. Consumer integration notes: the consumer supplies a non-empty `ariaLabel` describing the cheatsheet's purpose (e.g., "Markdown quick reference"), and when `triggerLabel` is also provided, `ariaLabel` contains the visible text that `triggerLabel` renders (WCAG 2.5.3 Label in Name; for a non-string node, that is the text the node renders) — see #edge-cases/empty-aria-label, #edge-cases/label-in-name-mismatch and #test-vectors/quick-ref-002.
- **trigger-disclosure-state**: The trigger MUST expose `aria-expanded` reflecting whether the popover is open, and MUST expose `aria-haspopup` identifying it as a popup trigger (both inherited from the Popover primitive's Base UI `Trigger`; see accessibility ([adhsdk.ingredient.popover](cookbook:c61a220c-b63e-4dcd-a12b-715de20f7b5d))). On web, `aria-expanded="true"` additionally switches the trigger's own background/foreground color (the outline variant's `aria-expanded:` styling).
- **popover-opens-on-click**: The component MUST open the popover when the trigger button is clicked, or activated via keyboard (the trigger is a native `button`, so Enter/Space also activate it).
- **popover-title-display**: The popover MUST display the provided title using field-caption typography styling. (Web: `fieldCaptionClass` — see React/Web platform note.)
- **entries-definition-list**: The component MUST render syntax entries as a definition list (`dl`) in a two-column layout with label (`dt`) and code (`dd`) pairs, the label column narrower than the code column.
- **entry-label-style**: Entry labels (`dt`) MUST render at a small font size and in a muted foreground color, distinguishing them from the code values below them.
- **entry-code-style**: Code values (`dd`) MUST render in a monospace font, smaller than the label text, with whitespace preserved (line breaks and indentation in the source syntax are not collapsed) and normal (non-loose) line spacing.
- **escape-dismissal**: The popover MUST close when the Escape key is pressed (inherited from Popover primitive; see accessibility ([adhsdk.ingredient.popover](cookbook:c61a220c-b63e-4dcd-a12b-715de20f7b5d))).
- **outside-click-dismissal**: The popover MUST close when the user clicks outside the popover bounds (inherited from Popover primitive).
- **focus-restoration**: The component MUST restore focus to the trigger button after the popover is dismissed (inherited from Popover primitive).
- **optional-trigger-label**: The component MUST accept an optional `triggerLabel` prop to display visible text on the trigger button.
- **customizable-width**: The component MUST accept an optional `contentClassName` prop to customize the popover's rendered width; the default renders at 20rem (see React/Web platform note for the literal class).
- **customizable-columns**: The component MUST accept an optional `columnsClassName` prop to customize the entries grid's column split; the default makes the label column narrower than the code column (see React/Web platform note for the literal class).
- **customizable-position**: The component MUST accept optional `side` and `align` props to position the popover relative to the trigger — `side` picks which edge of the trigger it opens from (default `bottom`), and `align` positions it along that edge (default `end`).
- **isolate-code-direction**: The component SHOULD isolate the direction of the syntax examples (`dir="ltr"` on each code cell), so syntax such as `**text**` does not reorder under an RTL ancestor.
- **customizable-trigger-classes**: The component MUST accept an optional `className` prop to apply additional CSS classes to the trigger button.

## Appearance

- **Trigger button**: Subdued outline variant, small size, with a book icon positioned at inline-start and an optional text label.
- **Title**: Field-caption typography, with vertical spacing between the title and the entries.
- **Entry label (dt)**: Small font size, muted foreground color.
- **Code block (dd)**:
  - Font: monospace
  - Size: extra-small
  - Whitespace: preserved, wrapping within the cell
  - Line height: snug
  - Foreground: default text color
  - Width constraint: may shrink below its natural width so it cannot overflow the grid
- **Grid layout**: Two-column definition list with a moderate horizontal gap and a smaller vertical gap.
- **Popover container**: Default width of 20rem, with vertical spacing between the title and the list.
## States

| State | Appearance change |
|-------|------------------|
| Default (closed) | Trigger button displays in outline style. Popover is hidden. |
| Open | Popover is visible above, below, or beside the trigger (per `side` and `align` props). The trigger reflects `aria-expanded="true"` and switches to the muted background/foreground treatment (outline variant's `aria-expanded:` styling). |
| Hover | Trigger background lightens (`hover:bg-input/50`) and text moves to full foreground color (outline variant hover styling). |
| Pressed | The trigger does not get the usual dip/brighten pressed treatment — buttons carrying `aria-haspopup` are excluded from it (`not-aria-[haspopup]` in the shared button styles), though `data-pressed` is still set while held. |
| Focused | Trigger button receives keyboard focus and shows a focus ring (`focus-visible:ring-3`), inherited from the button element. |

## Accessibility

- **Button role**: The trigger is a native `button` element with semantic button role.
- **Accessible name**: See #requirements/trigger-accessible-name. The trigger's `aria-label` is the `ariaLabel` prop. The consumer is responsible for a non-empty value that contains the visible `triggerLabel` text (WCAG 2.5.3 Label in Name); the component does not check either.
- **Disclosure state**: See #requirements/trigger-disclosure-state. `aria-expanded` and `aria-haspopup` are set on the trigger by the Popover primitive, not by this component's own code.
- **Popover accessible name**: The popover panel itself sets no `aria-labelledby` linking it to the title text (the `<p>` element). Popover's own spec only recommends, but does not require, this association (`label-association`; see accessibility ([adhsdk.ingredient.popover](cookbook:c61a220c-b63e-4dcd-a12b-715de20f7b5d))), and this component does not add it. Screen readers get the panel's content without an explicit accessible name tied to the title.
- **Definition list structure**: Entries are marked up as `dl`, `dt`, and `dd` elements, providing semantic structure for assistive technology.
- **Focus management**: The popover is non-modal and does not contain focus while open; restoring focus to the trigger on dismiss is handled by the Popover primitive (see accessibility ([adhsdk.ingredient.popover](cookbook:c61a220c-b63e-4dcd-a12b-715de20f7b5d))), not reimplemented here.
- **Keyboard interaction**: Escape dismisses the popover (inherited from Popover; see accessibility ([adhsdk.ingredient.popover](cookbook:c61a220c-b63e-4dcd-a12b-715de20f7b5d))). Tab and Shift+Tab navigate within the popover while it is open.
- **Minimum touch target**: On web, the trigger MUST meet at least 24×24 CSS px (WCAG 2.5.8 Target Size Minimum) — the `sm` button size renders at 28px tall (`h-7`), which satisfies this. Native ports (iOS/Android) MUST meet the platform minimum (44×44pt / 48×48dp respectively).

## Conformance Test Vectors

| ID | Requirements | Input | Expected |
|----|-------------|-------|----------|
| quick-ref-001 | trigger-button-style, trigger-book-icon | Component rendered | Trigger button is visible, subdued/outline style, small size, with book icon at inline start |
| quick-ref-002 | trigger-accessible-name | ariaLabel="Markdown quick reference" | Trigger has aria-label="Markdown quick reference" |
| quick-ref-003 | popover-opens-on-click | User clicks trigger button | Popover becomes visible |
| quick-ref-004 | popover-title-display | title="Markdown Syntax" | Popover displays "Markdown Syntax" in field-caption style |
| quick-ref-005 | entries-definition-list | entries=[{label: "Bold", syntax: "**text**"}, {label: "Italic", syntax: "*text*"}] | Popover displays two rows in grid: "Bold" / "**text**" and "Italic" / "*text*" |
| quick-ref-006 | entry-label-style | Entry with label "Bold" | Label rendered at a small font size, in muted color (the code text is smaller still — see quick-ref-007) |
| quick-ref-007 | entry-code-style | Syntax with newlines: "line1\nline2" | Code block preserves newlines, uses monospace font, smaller than label text, normal line spacing |
| quick-ref-008 | escape-dismissal | Popover is open; user presses Escape | Popover closes |
| quick-ref-009 | outside-click-dismissal | Popover is open; user clicks outside popover | Popover closes |
| quick-ref-010 | focus-restoration | Popover is open; user dismisses it by pressing Escape while focus is inside the popover panel | Focus moves back to the trigger button (not to `document.body` or elsewhere) |
| quick-ref-011 | optional-trigger-label | triggerLabel="Syntax" | Trigger button displays "Syntax" text alongside icon |
| quick-ref-012 | customizable-width | contentClassName="w-96" | Popover renders with width class w-96 (24rem) instead of default w-80 |
| quick-ref-013 | customizable-columns | columnsClassName="grid-cols-[10rem_1fr]" | Entry grid uses 10rem / 1fr column split instead of default 7rem / 1fr |
| quick-ref-014 | customizable-position | side="top", align="start" | Popover opens above trigger (top) and aligns to the start of that edge |
| quick-ref-015 | customizable-trigger-classes | className="custom-trigger-class" | Trigger button receives custom-trigger-class in addition to its style and size classes |
| quick-ref-016 | popover-opens-on-click | Trigger button is focused; user presses Enter or Space | Popover becomes visible (native `button` keyboard activation) |
| quick-ref-017 | trigger-disclosure-state | Popover transitions from closed to open | Trigger's `aria-expanded` changes from "false" to "true"; trigger carries `aria-haspopup` in both states |
| quick-ref-018 | entries-definition-list | entries=[] | Popover renders the title and an empty `dl` with no `dt`/`dd` rows |
| quick-ref-019 | trigger-accessible-name | triggerLabel="Syntax", ariaLabel="Syntax reference" | Trigger has aria-label="Syntax reference", which contains the visible text "Syntax" |
| quick-ref-020 | trigger-accessible-name | triggerLabel="Syntax", ariaLabel="Reference panel" | Trigger has aria-label="Reference panel" exactly as given; the component neither reconciles it with `triggerLabel` nor warns (the consumer owns label-in-name) |
| quick-ref-021 | isolate-code-direction | Render inside a `dir="rtl"` ancestor with syntax "**text**" | The code cell keeps left-to-right direction |
## Edge Cases

- **Empty entries array**: If no entries are provided, the popover still renders the title and a definition list with no rows (see quick-ref-018). Result: a popover with only the title text is shown.
- **No triggerLabel**: If `triggerLabel` is undefined or null, the trigger button displays only the BookText icon without text. Result: icon-only button.
- **Very long syntax text**: The `dd` element has `min-w-0` to allow its content to shrink below its grid column's default size, preventing overflow. If syntax text is exceptionally long, the `whitespace-pre-wrap` class breaks lines within the code block. Result: text wraps instead of overflowing.
- **Narrow customized width**: If `contentClassName` is set to a very narrow width, the popover may be too small to display entries clearly. Responsibility rests with the consumer to provide appropriate width. Result: entries may be cramped or wrap unexpectedly.
- **Custom className conflicts**: If `className` prop contains classes that conflict with outline/size styling, the merged classes follow Tailwind's conflict resolution (later classes override). Result: unexpected styling if conflicting classes are intentional.
- **Empty aria-label**: If `ariaLabel` is an empty string or omitted, the trigger button has no accessible name. The component performs no runtime validation: it does not fail fast with a dev-time assertion, and it does not fall back to `title`. Result: screen readers cannot announce the button's purpose. Consumers MUST supply a non-empty, descriptive `ariaLabel` (see #requirements/trigger-accessible-name).
- **Label-in-name mismatch**: `ariaLabel` and `triggerLabel` are independent props — the component does not derive one from the other or reconcile them. If `triggerLabel` shows visible text (e.g., "Syntax") and `ariaLabel` is unrelated text (e.g., "Reference panel"), the accessible name will not contain the visible label, which can fail WCAG 2.5.3 Label in Name. Result: consumers MUST choose an `ariaLabel` that contains the visible `triggerLabel` text (see #requirements/trigger-accessible-name). `triggerLabel` is a `ReactNode`, so for a non-string node the visible text is whatever the node renders, which the component cannot inspect.

## Configuration

| Option | Type | Default | Description |
|--------|------|---------|-------------|
| `title` | string | required | The popover's heading text, e.g., "Markdown quick reference" |
| `entries` | ReadonlyArray<{label: string; syntax: string}> | required | Array of syntax entries to display as label-code pairs |
| `ariaLabel` | string | required | The accessible name for the trigger button, typically matching the title |
| `triggerLabel` | React.ReactNode | undefined | Optional visible text to display on the trigger button alongside the icon |
| `side` | "top" \| "right" \| "bottom" \| "left" | "bottom" | Which edge of the trigger the popover opens from |
| `align` | "start" \| "center" \| "end" | "end" | Alignment of the popover along the edge named by `side` (perpendicular to `side` — e.g., vertical when `side` is `left` or `right`) |
| `className` | string | undefined | Additional CSS classes to apply to the trigger button |
| `contentClassName` | string | "w-80" | CSS class(es) for the popover width; override for wider content |
| `columnsClassName` | string | "grid-cols-[7rem_1fr]" | CSS class(es) for grid column layout; adjust label column width if needed |

## Deep Linking

Not applicable: this component is a toolbar control for displaying reference material within a page, not a navigable destination or route target.

## Localization

String content (title, triggerLabel, ariaLabel, entry labels, syntax) is provided entirely by the consumer; the component renders no hard-coded UI strings. Each `code` element that holds a syntax example carries `dir="ltr"`, so under an RTL-locale ancestor syntax such as `**text**` keeps its left-to-right order (see `must-support-rtl-languages` in [adc.guideline.implementing.internationalization.rtl-support](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/4cb7c242-3ade-4d59-9c74-67c1d5f9c107)).

## Accessibility Options

Known limitation: the component inherits focus management and popover behavior from the shared Popover primitive. It adds no handling of its own for system accessibility display options such as Reduce Motion, Increase Contrast, or Differentiate Without Color. The contrast result in Compliance is `partial` for the same reason: it depends on how the `apt-*` tokens resolve, which this component does not check.
## Feature Flags

Not applicable: no feature flags are present in the source code. The component is always enabled.

## Analytics

Not applicable: no analytics instrumentation is present in the source code. Applications using this component MAY instrument interactions (e.g., trigger click, dismiss) themselves if desired.

## Privacy

Not applicable: the component does not collect, store, or transmit user data. It renders static reference material provided by the consumer.

## Logging

Not applicable: no logging is implemented in the source code.

## Platform Notes

- **React/Web**: Source files are in `packages/web/packages/ui/src/components/quick-reference.tsx`. Uses React hooks, the shared Popover primitive (PopoverTrigger, PopoverContent), button variants from the component library, and Tailwind CSS for styling. Trigger: `buttonVariants({ variant: "outline", size: "sm" })`; the book icon is lucide-react's `BookText`. Title: `fieldCaptionClass`. Code: `font-mono text-xs leading-snug whitespace-pre-wrap text-apt-text`, with `min-w-0` on the `dd`. Entry label: `text-sm text-apt-text-muted`. Layout: `space-y-3` around the title and list, `gap-x-3 gap-y-2` on the grid. Defaults: `contentClassName="w-80"` (20rem), `columnsClassName="grid-cols-[7rem_1fr]"`.
- **SwiftUI**: Use the `.popover(isPresented:)` modifier on the trigger `Button`, whose label is the SF Symbol `book.closed` (or `book.closed.fill`) plus optional text. The popover content is a `VStack` with a `Text` title and a `Grid` of `GridRow`s — one row per entry, label in the first column and code in the second using `.monospaced()`. `.popover(isPresented:)` has no `onDismiss` parameter, so restore focus to the trigger by watching the `isPresented` binding with `.onChange` and resetting `@FocusState` when it becomes false.
- **Compose**: Use a Button composable as the trigger with an Icon from Material Icons. Wrap the popover content in a Popup or Dialog composable. Entries can be rendered as a LazyColumn with rows displaying label and code. Use Material's color tokens and typography.
- **AppKit / UIKit**: 
  - **macOS (AppKit)**: Create an NSButton with an icon image and optional label. Use NSPopover for the content, positioning it with NSRectEdge. Display entries in an NSTableView with two columns (label and code) or a custom stack view. Restore responder chain focus on close.
  - **iOS (UIKit)**: Create a UIButton styled as a system button. Use UIPopoverPresentationController to present the reference content. Display entries in a UITableView or a UIScrollView with UIStackViews for rows. Manage focus and accessibility via UIAccessibility.
- **WinUI 3**: Use a `Button` styled to look subdued (a subtle/transparent style, not an accent style) containing a `FontIcon` glyph from Segoe Fluent Icons — a book glyph such as `Library` — plus optional `Content` text. Use a `Flyout` (not `MenuFlyout`, which is for menu commands) to host the reference content. Define a `DataTemplate` for entries with a `TextBlock` for the label and a `TextBlock` set to a monospace font (e.g. Cascadia Mono) for the code — not `RichEditBox`, which is editable. Rely on the `Flyout`'s built-in light-dismiss behavior for focus return and keyboard (Escape) dismissal.

## Reference Implementations

| Platform | Location | Conformance |
|----------|----------|-------------|
| web | `packages/web/packages/ui/src/components/quick-reference.tsx` | confirmed (2.0.0) |

## Design Decisions

**Decision**: Build the component on the shared Popover primitive rather than reimplementing outside-click dismissal, Escape handling, and focus restoration.
**Rationale**: This ensures consistent behavior across the application and reduces code duplication — all popovers behave identically.
**Approved**: pending

**Decision**: Mark up entries as a definition list (`dl`, `dt`, `dd`) rather than a table or unordered list; the grid layout is applied via CSS (Tailwind), decoupling presentation from semantics.
**Rationale**: This gives each label-syntax pair explicit semantic meaning (term and definition) for assistive technology.
**Approved**: pending

**Decision**: Default the popover width to 20rem (`w-80`) and the column split to 7rem (labels) / 1fr (code), customizable via `contentClassName` and `columnsClassName`.
**Rationale**: These defaults fit common use cases (Markdown, code snippets); a language needing more or less space can override them per call site.
**Approved**: pending

**Decision**: Position the BookText icon at the inline-start of the trigger using the `data-icon="inline-start"` data attribute rather than hardcoding absolute positioning.
**Rationale**: This lets the icon participate in the button's icon-handling logic and flips correctly for RTL (left in LTR, right in RTL) without extra styling.
**Approved**: pending

**Decision**: Make `triggerLabel` optional so the trigger can be icon-only in space-constrained toolbars.
**Rationale**: When present, the label appears alongside the icon; when absent, the icon-only trigger still has an accessible name via `ariaLabel`.
**Approved**: pending

**Decision**: Render code values with `whitespace-pre-wrap` to preserve formatting (indentation, line breaks) in syntax examples.
**Rationale**: This is essential for code reference material, where exact formatting is part of what is being taught.
**Approved**: pending

## Compliance

| Check | Status | Category |
|-------|--------|----------|
| should-follow-wai-aria-authoring-practices ([adc.guideline.implementing.accessibility.accessibility](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/3d970d6a-2d71-48f3-9f84-69c1d823d6e8)) | passed | Accessibility |
| must-support-keyboard-and-switch-control ([adc.guideline.implementing.accessibility.accessibility](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/3d970d6a-2d71-48f3-9f84-69c1d823d6e8)) | passed | Accessibility |
| must-trap-focus-in-modals ([adc.guideline.implementing.accessibility.accessibility](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/3d970d6a-2d71-48f3-9f84-69c1d823d6e8)) | passed | Accessibility |
| must-size-targets-for-accurate-input ([adc.guideline.implementing.ui.touch-click-targets](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/73b254b4-c611-434a-a9f4-67c8a7155576)) | passed | Accessibility |
| must-fully-support-screen-readers ([adc.guideline.implementing.accessibility.accessibility](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/3d970d6a-2d71-48f3-9f84-69c1d823d6e8)) | partial | Accessibility |
| must-meet-wcag-aa-contrast ([adc.guideline.implementing.accessibility.accessibility](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/3d970d6a-2d71-48f3-9f84-69c1d823d6e8)) | partial | Accessibility |
| should-use-dynamic-type-throughout ([adc.guideline.implementing.accessibility.dynamic-type](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/9dae85c5-85ff-4dd1-9bc4-5e923452dba8)) | partial | Accessibility |
| should-store-in-platform-resource-files ([adc.guideline.implementing.internationalization.localization](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/57cbdb9d-4cf7-4a39-bdd8-99d28be983ca)) | passed | Internationalization |
| must-make-user-facing-strings-localizable ([adc.guideline.implementing.internationalization.localization](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/57cbdb9d-4cf7-4a39-bdd8-99d28be983ca)) | passed | Internationalization |
| must-support-full-unicode ([adc.guideline.implementing.internationalization.localization](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/57cbdb9d-4cf7-4a39-bdd8-99d28be983ca)) | passed | Internationalization |
| must-support-rtl-languages ([adc.guideline.implementing.internationalization.rtl-support](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/4cb7c242-3ade-4d59-9c74-67c1d5f9c107)) | passed | Internationalization |
| should-separate-ui-logic-and-data ([adc.principle.separation-of-concerns](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/1357be12-5a58-4143-a570-849c114770c5)) | passed | Best Practices |
| must-unit-test-business-logic ([adc.guideline.implementing.testing.testing](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/42220186-4305-45cd-8e7d-a8d1172b6fbd)) | passed | Best Practices |

Statuses rest on: `dl`/`dt`/`dd` markup and the native `button` role with `aria-label` (should-follow-wai-aria-authoring-practices, must-support-keyboard-and-switch-control); Popover's own focus-restore, inherited rather than reimplemented (the popover is non-modal and traps no focus) (must-trap-focus-in-modals); the `sm` button's 28px height meeting WCAG 2.5.8 (must-size-targets-for-accurate-input); rem-based Tailwind text sizing whose actual scaling behavior isn't verified in source (should-use-dynamic-type-throughout: partial); the absence of runtime `aria-label` validation and of `aria-labelledby` on the popover panel (must-fully-support-screen-readers: partial); `apt-*` design tokens whose resolved contrast can't be checked from source alone (must-meet-wcag-aa-contrast: partial); consumer-supplied-only text with no hardcoded strings in the component (should-store-in-platform-resource-files, must-make-user-facing-strings-localizable); plain JS string rendering, which is Unicode-transparent (must-support-full-unicode); and `dir="ltr"` on each code cell, so syntax samples stay left-to-right under an RTL ancestor (must-support-rtl-languages). `SyntaxQuickReference` is the shell only — entries belong to whoever owns the language, with no business logic in the component (should-separate-ui-logic-and-data passed); `syntaxQuickReference.test.tsx` covers quick-ref-001 to quick-ref-021 with passing tests (must-unit-test-business-logic).

## Change History

| Version | Date | Author | Summary |
|---------|------|--------|---------|
| 1.0.0 | 2026-09-22 | Claude Haiku 4.5 | Initial creation from source |
| 1.1.0 | 2026-09-22 | Mike Fullerton | Lint pass: renamed requirements to subject-only names; moved web-specific requirement details to Platform Notes; added Popover to depends-on; reformatted Design Decisions to Decision/Rationale/Approved; replaced Compliance with canonical linked checks; fixed the touch-target contradiction and the focus-containment overclaim; corrected align-axis wording; added non-empty-aria-label and WCAG 2.5.3 label-in-name requirements and edge cases; corrected WinUI 3 and SwiftUI platform notes; added missing test vectors; corrected the Localization bidi note |
| 1.1.1 | 2026-09-25 | Mike Fullerton | Fixed entry-label-style/quick-ref-006 to stop contradicting entry-code-style/quick-ref-007 (code is smaller, not the label); renamed stale should-associate-label ref to popover's label-association. Added best-practices compliance rows (separation-of-concerns: passed, unit-test-coverage: partial). |
| 2.0.0 | 2026-11-14 | Mike Fullerton | Code cells carry dir="ltr"; quick-ref-021 passes |
| 2.0.1 | 2027-01-01 | Mike Fullerton | Compliance cites guideline rules in place of the retired compliance checks |
