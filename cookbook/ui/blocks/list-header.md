---
id: a8f66760-7db0-4a10-927e-856c2170dd4f
title: "ListHeader"
type: ingredient
version: 1.2.3
status: review
language: en
created: 2026-07-10
modified: 2027-01-01
author: Mike Fullerton
copyright: 2026 Mike Fullerton
license: MIT
summary: "The shared header above a list: title, filter text field, and right-aligned actions in the recessed ButtonBar strip."
platforms:
  - typescript
  - web
tags:
  - component
  - list
  - filter
  - toolbar
  - ui
depends-on:
  - 81db83fc-b30c-4ba3-b4d5-572dc8b4e335
  - 0f5b7167-b375-4f44-977b-566f720a453d
related:
  - 6acd3c5f-7bb5-4d6d-8c8d-141e1909cf73
  - c57b1aed-ef38-4803-b38a-2d7e0aeced5f
  - 0bba1f5b-bc8d-4f76-b1c9-329b627f7ee8
references: []
approved-by: ""
approved-date: ""
---

# ListHeader

## Overview

The one home for the "header above a list" pattern in `@adh-sdk/ui`
(`blocks/list-header.tsx`): a single row hosting an optional left-aligned title,
a filter text field (search icon, controlled value), a flexible space, and
right-aligned actions (e.g. a `+ New` button, Delete) — all inside the same
recessed `ButtonBar` strip every toolbar on the platform uses, so list headers
look identical everywhere.

Consumers:

- `ListWithDetailsPane` renders it above its `DataTable`.
- A `HierarchicalTopicDetail` level hosts it via the level's `headerSlot` (a
  pinned, non-scrolling strip between the level's title header and its rows), so
  entity lists inside the stack get the same filter + actions header.

Related, NOT absorbed: `SearchFilterBar` is the stacked search-plus-filter-axes
region (`role="search"`, `<select>` rows under the field) for full search pages;
`ListHeader` is the one-row list toolbar. They share the `Input` primitive.

## Behavioral Requirements

- **one-row-layout**: The header MUST render title (when set), filter field
  (when set), a flexible space, then actions — in that order — in one
  `ButtonBar` row. The flexible space is omitted when `search.grow` is true,
  because the growing field takes that room itself (see **filter-width-cap**).
- **controlled-filter**: The filter field MUST be fully controlled
  (`search.value` / `search.onChange` fired per keystroke) — the header never
  owns filter state.
- **optional-parts**: Title, filter, and actions MUST each be independently
  omittable; an absent part reserves no space.
- **filter-width-cap**: The filter field MUST be `min-w-0 flex-1` and capped at
  `max-w-xs` unless `search.grow` is true. When `grow` is true the cap MUST be
  removed and the field MUST take ALL the row's remaining width, so the trailing
  flex spacer MUST NOT render (a second `flex-1` beside the field would halve it).
  When `grow` is false the spacer renders and pushes `actions` to the right edge.
- **accessible-names**: The bar MUST take an `ariaLabel`; the filter field's
  accessible name defaults to `"Filter"` and is overridable via `search.label`.
- **autofocus-remount**: When `search.autoFocus` is true, the filter field MUST
  receive focus every time the header is newly shown (attached to the DOM); it
  MUST NOT receive focus again merely because the header re-rendered while it
  remains shown (e.g. a keystroke updating `search.value`).
- **touch-target-minimum**: The filter field MUST be at least 24×24 CSS px (WCAG 2.2
  AA); the native minimums (44×44pt on iOS, 48×48dp on Android) apply to ports and are
  listed in the Platform Notes. Sizing the `actions` is the consumer's job: `actions`
  is a consumer-supplied node the header cannot size (use the shared `Button` by default).
- **title-never-truncates**: The title MUST render at its full natural width — it is
  `shrink-0` with no `truncate`/ellipsis styling — so when the row is too narrow the
  filter field shrinks first, then actions, before the title is affected.
- **state-without-color**: The filter field MUST NOT rely solely on color to convey
  state: its focus ring (border plus ring) and its filled versus empty state MUST be
  distinguishable without color.
## Appearance

```
┌──────────────────────────────────────────────────┐
│ Title  [🔍 Filter…        ]        [+ New] [Del] │  ButtonBar strip
└──────────────────────────────────────────────────┘
```

- **Container**: The strip is the shared `ButtonBar` (recessed, `border-b`).
- **Title**: mono font, `text-xs`, `text-apt-text-muted`, non-shrinking left section.
- **Filter field**: shared `Input` component with `type="search"`, leading `Search`
  icon (`text-apt-text-muted` colored), `min-w-0 flex-1`, capped at `max-w-xs` unless `grow` is true
  (see **filter-width-cap**); when `grow` is true the cap is removed and it takes all
  of the row's remaining width.
- **Flexible space**: A `flex-1` spacer renders between the filter and actions unless
  `grow` is true — a growing field is the flex, and a second `flex-1` beside it would
  halve the field.
- **Actions**: Right-aligned content, no size constraint.
- **No raw hex colors**: All colors use `apt-*` design tokens.
- **No `!important` declarations**: Specificity is managed via composition.

## States

| State | Appearance change |
|---|---|
| Default | Filter placeholder (`"Filter…"` default) and no value |
| Filter focused | Shared Input focus ring applied |
| Filter with value | Text visible in field, `onChange` called per keystroke |
| No search supplied | Title (if set) and actions render; no search field at all |
| Search grows | With `grow={true}` the filter field loses its `max-w-xs` cap and takes all remaining row width; no trailing spacer renders |

## Accessibility

- **Toolbar role**: The strip inherits `ButtonBar`'s toolbar semantics via `ariaLabel`
  (required prop).
- **Search field**: Input is `type="search"` with an accessible name via `aria-label`
  (defaults to `"Filter"`, overridable via `search.label`).
- **Icon**: The Search icon is `aria-hidden="true"` (decorative, not focusable).
- **Keyboard navigation**: Users can tab to the filter field and type. `Escape`
  follows the browser's native `type="search"` behavior: in browsers that
  implement it, pressing `Escape` while the field has focus and a non-empty
  value clears the field and fires `onChange` with `""`. `Enter` has no
  component-specific handling — the component attaches no `onKeyDown`, so the
  browser default applies (form submission if the header is inside a `<form>`,
  otherwise no-op).
- **Touch target**: see **touch-target-minimum**.

## Conformance Test Vectors

| ID | Requirements | Input | Expected |
|---|---|---|---|
| T1 | one-row-layout, controlled-filter | `{ title: "Sites", search: { value: "", onChange }, actions: <Button> }` | All three parts render, in the order title → filter → spacer → actions; typing in the field fires `onChange` with the new text |
| T2 | optional-parts | `{ title: "Sites", actions: <Button> }` (no `search`) | Title and actions render; no search field appears; the flex spacer still pushes actions right |
| T3 | optional-parts, filter-width-cap | `{ search: { value: "", onChange } }` (no `title`, no `actions`) | Only the search field renders; it remains capped at `max-w-xs` — the absence of `title`/`actions` does not make it grow |
| T4 | optional-parts, filter-width-cap | `{ title: "Sites", search: { value: "", onChange, grow: true }, actions: <Button> }` | Filter field loses its `max-w-xs` cap and takes all remaining row width up to `actions`; no trailing spacer element renders |
| T5 | autofocus-remount | (a) render `{ search: { value: "", onChange, autoFocus: true } }`, unmount it, then mount it again; (b) with it mounted, move focus to another element, then re-render with a new `search.value` | (a) after the first mount and again after the remount, `document.activeElement` is the filter input; (b) after the re-render, `document.activeElement` is still the other element — focus was not stolen back |
| T6 | accessible-names | Render with `ariaLabel="Filter list"` and `search.label="Search"` | Toolbar reports accessible name "Filter list"; input reports "Search" |
| T7 | title-never-truncates, filter-width-cap | `{ title: "A title long enough to exceed the available row width", search: { value: "", onChange }, actions: <Button> }` | Title renders at full width, never wrapping or truncating (no `truncate`/ellipsis styling); the filter field (`min-w-0 flex-1`, capped at `max-w-xs`; see **filter-width-cap**) shrinks first to make room, then actions |
| T8 | touch-target-minimum | Render with default classes | Filter input's computed height is `h-9` (36px) and action buttons use the shared `Button` component's default sizing — both meet the 24×24 CSS px web minimum |
| T9 | state-without-color | focus the filter field, then compare it with an unfocused one | the focused field gains a border change plus a 2px ring (a shape change, not only a hue change); an empty field shows the placeholder while a filled one shows the text |
## Edge Cases

- **Long title**: The title is `shrink-0` with no `truncate`/ellipsis styling, so
  it never wraps or truncates on its own — it always renders at its full natural
  width. When title, filter, and actions together exceed the available row
  width, the filter field (`min-w-0 flex-1` within `max-w-xs`, or uncapped per
  **filter-width-cap**) shrinks first, then actions, before the title is
  affected. See T7.
- **No actions**: When no `actions` are supplied, only the title and filter render;
  the flex spacer has no visible effect.
- **No consumer state**: The header renders no filter state of its own (no "no results"
  message, no counts). Filtering, result display, and empty-state handling are
  entirely the consumer's responsibility.
- **Uncontrolled usage**: The consumer MUST feed the value passed to `onChange` back
  into `search.value`; a consumer that does not will see a frozen field (React's
  controlled-component pattern).

## Configuration

| Option | Type | Default | Description |
|---|---|---|---|
| `title` | `React.ReactNode` | — | Left-aligned name of the list (e.g., `"Sites"`). Optional. |
| `search` | `ListHeaderSearch` | — | The controlled filter field. Optional. See below. |
| `search.value` | `string` | — | The current filter text (required if `search` is supplied). |
| `search.onChange` | `(value: string) => void` | — | Called with the new text on every keystroke (required if `search` is supplied). |
| `search.label` | `string` | `"Filter"` | Accessible name for the input. |
| `search.placeholder` | `string` | `"Filter…"` | Placeholder text when empty. |
| `search.autoFocus` | `boolean` | `false` | Focus the field when its `<input>` attaches — re-fires on every remount, unlike the native attribute. Re-renders never steal focus (stable ref identity). |
| `search.grow` | `boolean` | `false` | Remove the `max-w-xs` cap so the field takes ALL remaining row width, and drop the trailing spacer (the field is the flex). See **filter-width-cap**. |
| `actions` | `React.ReactNode` | — | Right-aligned actions (e.g., `+ New` button, Delete). Optional. |
| `ariaLabel` | `string` | — | Accessible name for the toolbar (required). |
| `className` | `string` | — | Extra CSS classes applied to the `ButtonBar` container. |

## Deep Linking

Not applicable: ListHeader is a presentational toolbar component with no deep-linkable
content or state. Consumers (e.g., `ListWithDetailsPane`, `HierarchicalTopicDetail`)
handle deep linking at the list or page level.

## Localization

The component's only default strings — the `"Filter"` accessible-name label and
the `"Filter…"` placeholder — are hard-coded, user-visible English in the source
(`blocks/list-header.tsx`); they are not externalized into a localization
resource file. Consumers that need a localized experience MUST supply
`search.label` and `search.placeholder` with locale-appropriate strings (or
localize the two defaults upstream) — the component does not localize them on
its own.

## Accessibility Options

- **Reduce Motion**: `ListHeader` adds no animation of its own. The only motion in
  the header is the unconditional `transition-colors` the shared `Input`
  ([adhsdk.ingredient.ui.components.inputs.input](cookbook:0f5b7167-b375-4f44-977b-566f720a453d))
  applies to its border/ring on focus; honoring `prefers-reduced-motion` is that
  ingredient's requirement, and `ListHeader` inherits whatever it does. The source does not
  yet gate it, which Compliance records as a failed `reduced-motion` check.
- **Increase Contrast**: The component uses `apt-text-muted` and `apt-text-default`
  tokens; if the active theme applies increased-contrast overrides to those tokens,
  the component inherits them automatically.
- **Differentiate Without Color**: See **state-without-color**.

## Feature Flags

Not applicable: ListHeader is a foundational UI component without feature-flag
control. Consumers that need to conditionally show or hide the header SHOULD manage
that at the consumer level.

## Analytics

Not applicable: ListHeader is a presentational toolbar. It emits no analytics events
of its own. Consumers that need to track filter changes or actions SHOULD attach
their own handlers to `onChange` and the action buttons' click events and emit
events at that level.

## Privacy

Not applicable: ListHeader does not collect, transmit, or store any user data.
Filter text remains in the caller's React state and is never persisted or sent
anywhere by the component itself.

## Logging

Not applicable: ListHeader is a presentational toolbar and emits no structured log
events. Consumers that need to log filter changes, debug re-renders, or monitor
performance SHOULD add their own logging at the consumer level.

## Platform Notes

- **React/Web**: Implemented in `packages/web/packages/ui/src/blocks/list-header.tsx`,
  exported from `@adh-sdk/ui/blocks`. Built on `ButtonBar` (toolbar
  container, `role="toolbar"`) and the shared `Input` (native `<input type="search">`);
  uses Lucide's `Search` icon (`aria-hidden`). Behavior (see **autofocus-remount**):
  the filter field is focused whenever the header is newly attached to the DOM,
  never merely because it re-rendered. The implementation achieves this with a
  `ref` callback (`focusOnAttach`) passed only when `search.autoFocus` is true —
  React calls a `ref` callback on attach/detach, not on every render, so a stable
  callback identity (via `useCallback`) avoids stealing focus on a same-element
  re-render (e.g. a keystroke).
- **SwiftUI**: A SwiftUI port would compose an `HStack` with `Text` for the title
  (monospace, small, secondary color), a `TextField` styled as a search field with a
  leading `Image(systemName: "magnifyingglass")` — or, when the header sits at the
  top of a `NavigationStack`, the native `.searchable(text:)` modifier — a `Spacer()`
  for flex fill, and an `HStack` for actions, all wrapped in a toolbar-like container
  (e.g., `.background(Color.secondary.opacity(0.1))` with a bottom border). Autofocus
  (see **autofocus-remount**) maps to `@FocusState` set in `.onAppear` (or
  `.defaultFocus` on the field), which fires each time the view appears — including
  on remount — but not on a mere re-render of an already-appeared view. The filter
  field's cap and grow (see **filter-width-cap**) map to `.frame(maxWidth: 320)` on the
  field, or `.frame(maxWidth: .infinity)` with the `Spacer()` omitted when the port's
  grow option is true. On iOS the field and any buttons need at least 44×44pt
  (see **touch-target-minimum**).
- **Compose**: A Compose port would use a `Row` (`Modifier.fillMaxWidth()`) with
  `Text` (mono style, small size, muted color) for the title, a `TextField` with a
  leading icon for the search field — or Material 3's `SearchBar` where the platform
  idiom calls for it — a `Spacer(Modifier.weight(1f))` for flex fill, and a `Row` for
  actions. Autofocus (see **autofocus-remount**) maps to `LaunchedEffect(Unit)`
  calling `FocusRequester.requestFocus()`: the effect runs once each time the
  composable enters composition (mirroring attach/remount); recomposition of an
  already-composed instance does not re-enter composition, so it does not re-run
  the effect. The cap and grow (see **filter-width-cap**) map to
  `Modifier.weight(1f).widthIn(max = 320.dp)` on the field, or `Modifier.weight(1f)`
  with the `Spacer` omitted when the port's grow option is true. On Android the field
  and any buttons need at least 48×48dp (see **touch-target-minimum**).
- **AppKit / UIKit**: A native port would use `NSSearchField` (AppKit) or a
  `UISearchBar` / the `.searchable` modifier (UIKit) for the search field, laid out
  with `NSStackView` (AppKit) or `UIStackView` (UIKit) using content-hugging and
  compression-resistance priorities — title highest hugging (never stretches),
  search lowest hugging (shrinks/grows first), actions in between — inside a
  toolbar-style container such as an `NSVisualEffectView` (AppKit) or a bar
  background (UIKit). Autofocus (see **autofocus-remount**) maps to
  `becomeFirstResponder()` called in `viewDidAppear()`, which fires on each
  appearance including remount, but is skipped on mere layout passes of an
  already-visible view. The cap and grow (see **filter-width-cap**) map to a
  `widthAnchor` constraint of `<= 320` on the field plus low hugging, or no width
  constraint and no spacer view when the port's grow option is true. On iOS the field
  and any buttons need at least 44×44pt (see **touch-target-minimum**).
- **WinUI 3**: A WinUI 3 port would use a `Grid` with column widths `Auto` (title),
  `*` (search — the `AutoSuggestBox` given an explicit `MaxWidth` to mirror the
  `max-w-xs` cap, see **filter-width-cap**, with `MaxWidth` cleared and
  `HorizontalAlignment="Stretch"` set when the port's grow equivalent is true),
  `*` (spacer, omitted when the port's grow option is true), and `Auto` (actions). The native search control is `AutoSuggestBox`
  with `QueryIcon="SymbolIcon Symbol=Find"` and `PlaceholderText` for the placeholder.
  Autofocus (see **autofocus-remount**) maps to calling `Focus(FocusState.Programmatic)`
  in the `Loaded` event, which fires each time the control loads (mirroring
  attach/remount) but not on a mere property-change re-render of an already-loaded
  control. The container applies `Background="{ThemeResource ControlFillColorDefaultBrush}"`
  with a bottom `Border BorderBrush="{ThemeResource DividerStrokeColorDefaultBrush}"`.

## Reference Implementations

| Platform | Location | Conformance |
|----------|----------|-------------|
| web | `packages/web/packages/ui/src/blocks/list-header.tsx` | confirmed (1.2.2) |

## Design Decisions

**Decision**: Build the list header on `ButtonBar` rather than re-rolling a new
toolbar chrome beside it.
**Rationale**: Every toolbar on the platform is the same recessed strip;
composing `ButtonBar` keeps that chrome in one place. `ListWithDetailsPane`'s
inline toolbar was extracted into this block to establish a single source of
truth for list headers.
**Approved**: pending

**Decision**: Leave `SearchFilterBar` intact as a separate component rather
than merging it with `ListHeader`.
**Rationale**: The stacked search-region (field over `<select>` axes) serves
full search pages; merging the two would force each consumer to configure
away the other's shape. They remain separate patterns.
**Approved**: pending

**Decision**: `autoFocus` re-fires on every remount rather than only once at
first mount.
**Rationale**: Unlike the native HTML `autoFocus` attribute (which fires once
at first mount), this accommodates navigation stacks where filters need to
re-focus as users return to a list level (e.g. a topic level that unmounts on
exit and remounts on re-entry).
**Approved**: pending

**Decision**: The header owns no filter state of its own.
**Rationale**: It is a fully controlled component; the consumer holds the
filter text and calls `onChange` on every keystroke. This keeps the header
stateless and composable.
**Approved**: pending

**Decision**: Ship with four known gaps recorded as accepted debt rather than fixing them in
this version: the `Input` focus `transition-colors` is not gated behind
`prefers-reduced-motion` (`reduced-motion` failed); the `"Filter"` and `"Filter…"`
defaults are hard-coded English (`string-externalization` and `no-hardcoded-strings`
failed); and the Search icon's `left-2.5` and the input's `pl-8` are physical, not
logical, properties (`rtl-layout-support` partial).
**Rationale**: Each is small and contained. Consumers localize the two strings through
`search.label` and `search.placeholder`; the motion gate belongs to the shared `Input`
ingredient; the RTL fix is `start-2.5` and `ps-8`. Compliance keeps the failed and
partial statuses until they are fixed.
**Approved**: pending
## Compliance

| Check | Status | Category |
|---|---|---|
| must-fully-support-screen-readers ([adc.guideline.implementing.accessibility.accessibility](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/3d970d6a-2d71-48f3-9f84-69c1d823d6e8)) | passed | Accessibility |
| must-support-keyboard-and-switch-control ([adc.guideline.implementing.accessibility.accessibility](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/3d970d6a-2d71-48f3-9f84-69c1d823d6e8)) | passed | Accessibility |
| must-trap-focus-in-modals ([adc.guideline.implementing.accessibility.accessibility](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/3d970d6a-2d71-48f3-9f84-69c1d823d6e8)) | passed | Accessibility |
| should-follow-wai-aria-authoring-practices ([adc.guideline.implementing.accessibility.accessibility](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/3d970d6a-2d71-48f3-9f84-69c1d823d6e8)) | passed | Accessibility |
| must-meet-wcag-aa-contrast ([adc.guideline.implementing.accessibility.accessibility](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/3d970d6a-2d71-48f3-9f84-69c1d823d6e8)) | partial | Accessibility |
| must-size-targets-for-accurate-input ([adc.guideline.implementing.ui.touch-click-targets](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/73b254b4-c611-434a-a9f4-67c8a7155576)) | partial | Accessibility |
| must-respect-reduced-motion ([adc.guideline.implementing.ui.animation-motion](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/9f13dbec-cecb-482b-824b-f7d3e341878a)) | failed | Accessibility |
| should-use-dynamic-type-throughout ([adc.guideline.implementing.accessibility.dynamic-type](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/9dae85c5-85ff-4dd1-9bc4-5e923452dba8)) | partial | Accessibility |
| should-store-in-platform-resource-files ([adc.guideline.implementing.internationalization.localization](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/57cbdb9d-4cf7-4a39-bdd8-99d28be983ca)) | failed | Internationalization |
| must-make-user-facing-strings-localizable ([adc.guideline.implementing.internationalization.localization](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/57cbdb9d-4cf7-4a39-bdd8-99d28be983ca)) | failed | Internationalization |
| must-tolerate-text-expansion ([adc.guideline.implementing.internationalization.localization](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/57cbdb9d-4cf7-4a39-bdd8-99d28be983ca)) | partial | Internationalization |
| must-support-rtl-languages ([adc.guideline.implementing.internationalization.rtl-support](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/4cb7c242-3ade-4d59-9c74-67c1d5f9c107)) | partial | Internationalization |
| must-support-full-unicode ([adc.guideline.implementing.internationalization.localization](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/57cbdb9d-4cf7-4a39-bdd8-99d28be983ca)) | passed | Internationalization |
| should-separate-ui-logic-and-data ([adc.principle.separation-of-concerns](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/1357be12-5a58-4143-a570-849c114770c5)) | passed | Best Practices |
| must-unit-test-business-logic ([adc.guideline.implementing.testing.testing](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/42220186-4305-45cd-8e7d-a8d1172b6fbd)) | passed | Best Practices |

`should-separate-ui-logic-and-data` passes because `list-header.tsx` is a pure layout
component — title, filter field, and `actions` slot — that owns no state of
its own; `search.value`/`onChange` and `actions` are supplied entirely by the
caller. `must-unit-test-business-logic` passes: `listHeader.test.tsx` renders
`ListHeader` directly and covers the title/filter/actions layout, `autoFocus`,
and the action-only (no `search`) header.

The remaining `passed` statuses rest on what `list-header.tsx` shows directly: `ButtonBar`'s
`role="toolbar"`/`ariaLabel`, the input's `aria-label` and the icon's
`aria-hidden`, tab-key operability, the ref-callback focus mechanic, and
delegating all text entry to the native `<input>` (Unicode-safe by
construction). `partial`/`failed` rest on: `apt-text-muted`/`apt-text-default`
contrast depending on the active theme's token values, which this source
doesn't set; the input's `h-9` (36px) meeting the web (24×24 CSS px) minimum
with no native iOS/Android port yet to verify against; `Input`'s unconditional
`transition-colors` having no `prefers-reduced-motion` guard; fixed Tailwind
text sizes not verified against OS-level type scaling; `"Filter"`/`"Filter…"`
being hard-coded English with no resource-file externalization; and the
Search icon's `left-2.5` / input's `pl-8` being physical (not logical/`start`)
properties, which will misplace the icon under RTL even though the row's own
`flex` direction follows the document's writing mode.

## Change History

| Version | Date | Author | Summary |
|---|---|---|---|
| 1.2.3 | 2027-01-01 | Mike Fullerton | Compliance cites guideline rules in place of the retired compliance checks |
| 1.2.2 | 2026-11-14 | Mike Fullerton | Corrected the filter width and trailing-spacer rules to match the source (capped by default, uncapped with no spacer when grow), promoted title-never-truncates and state-without-color to named requirements with vectors, scoped touch targets to the filter field, recorded the accepted debt as a Design Decision, and fixed edge cases, T5 and the platform notes. |
| 1.2.1 | 2026-09-25 | Mike Fullerton | search.grow shares free space 50/50 with trailing spacer; filter-width-cap/T4/config fixed. |
| 1.2.0 | 2026-09-22 | Mike Fullerton | Lint pass: reword autofocus-remount and touch-target as named, behavior-stated requirements; add filter-width-cap requirement; fix T3/T4 test vectors and add T7/T8; specify long-title truncation behavior; correct Platform Notes (native search controls, and the Compose/WinUI/AppKit/SwiftUI-specific errors); reformat Design Decisions to Decision/Rationale/Approved; rewrite Compliance as a table; correct Localization to acknowledge the user-visible defaults; strengthen Reduce Motion guidance; add depends-on for ButtonBar and Input; correct the 1.1.0 row's author. |
| 1.1.0 | 2026-09-22 | Mike Fullerton | Expand to full ingredient template (AI-assisted); correct domain to agenticdevelopercookbook; add all five Platform Notes bullets; complete Accessibility, Edge Cases, Conformance Test Vectors; mark not-applicable sections (Deep Linking, Localization, Feature Flags, Analytics, Privacy, Logging); add autofocus-remount requirement; add Configuration section with full prop definitions; set status to review. |
| 1.0.0 | 2026-07-10 | Mike Fullerton | Initial ingredient — extracted from ListWithDetailsPane's inline toolbar; HierarchicalTopicDetail `headerSlot` integration. |
