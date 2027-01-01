---
id: ce223be3-818a-4310-b136-9e1e84e9af54
title: "Topic List"
type: ingredient
version: 1.6.1
status: review
language: en
created: 2026-09-23
modified: 2027-01-01
author: Mike Fullerton
copyright: 2026 Mike Fullerton
license: MIT
summary: "Domain-agnostic sectioned sidebar list: single selection, badges, subtitles, emphasis, row menus, double-click, drag and drop"
platforms:
  - swift
  - macos
tags:
  - sidebar
  - list
  - selection
  - navigation
depends-on: []
related:
  - a41760b2-4ffd-413b-970f-c0373c9bd3b6
references:
  - https://developer.apple.com/design/human-interface-guidelines/lists-and-tables
approved-by: ""
approved-date: ""
---

# Topic List

## Overview

This is a reusable, domain-agnostic component that renders a sectioned,
single-selection sidebar list. It is "a reusable list with optional
section headers, icon-friendly rows, and closure-based selection," and it
knows nothing about settings, the host app, or any specific data domain. A
caller supplies rows through a flat-list setter (no section headers) or a
grouped setter (sections, each optionally titled) and observes the user's
selection through a selection callback.

A caller extends the component through closure and provider seams rather
than by subclassing it: the selection callback, the item-menu and
header-menu providers, the double-click callback, the drag-payload
provider, the drop validator and the drop callback, plus the title,
header accessory and footer setters. A caller that holds an instance and
sets these gets every behavior here. The component is also open to
subclassing, and one consumer subclasses it to back the sidebar of a split
view ([adhsdk.ingredient.ui.settings.settings-panel-list](cookbook:a41760b2-4ffd-413b-970f-c0373c9bd3b6));
see Design Decisions.

Beyond the list itself, the component owns an optional title header (shown
above the list, with an optional client accessory view such as a search
field beneath the title) and an optional client footer view pinned below
the list - both collapse to zero height when unset. The whole view
repaints itself on every theme change.

Two distinct "header" concepts are kept separate throughout this ingredient:
the component's own title header (the custom title + accessory area above
the list) and the list's own built-in column header row, which this
component always disables. A section's optional title renders as a
**group header row** inside the list itself - a third, unrelated use of
"header."

## Behavioral Requirements

- **group-items-by-section**: Component MUST render every section's items,
  in the order sections and items are given to the grouped setter, as leaf
  rows of a single flat list.
- **header-row-for-titled-section**: Component MUST render a group header
  row carrying the section's title for every section whose title is a
  non-empty string.
- **omit-header-for-untitled-section**: Component MUST NOT render a group
  header row for a section whose title is empty or unset - only a
  non-empty title produces a header node.
- **flat-row-hierarchy**: Component MUST report every row - header and
  item alike - as not expandable and MUST use no per-level indentation, so
  no row is ever indented or nested under another.
- **hide-disclosure-controls**: Component MUST hide each row's disclosure
  control.
- **hide-outline-column-header**: Component MUST disable the list's
  built-in column header bar, so it is never drawn above the rows.
- **header-rows-not-selectable**: Component MUST prevent a group header
  row from becoming selected; only an item row can be selected.
- **disabled-item-selectability**: Component MUST allow selecting an item
  marked disabled through exactly the same paths, and with exactly the
  same result, as an item that is not disabled - both the
  selection-gating check and an item row's accessibility press handler
  branch only on whether a row is a header or an item, never on whether
  the item is disabled.
- **mute-disabled-item-appearance**: Component MUST render an item marked
  disabled using the tertiary text color for its label text, its icon
  tint and its subtitle, instead of the primary text color (label), the
  accent color (icon tint) and the secondary text color (subtitle) used
  for an enabled item.
- **render-item-without-icon-when-nil**: Component MUST render an item row
  whose icon is unset with no image in its image view.
- **user-selection-callback**: Component MUST invoke the selection
  callback with the newly selected item, or none if there is no selection,
  whenever the list's selection changes as a direct result of user
  interaction (i.e. outside any selection-suppression scope - see
  **suppress-onselect-on-programmatic-selection**).
- **suppress-onselect-on-programmatic-selection**: Component MUST NOT
  invoke the selection callback for a selection change made during a
  programmatic-selection scope - i.e. the reload-and-restore performed by
  the grouped setter and by a theme change, and the selection made by
  selecting an item by id.
- **select-item-by-id**: Selecting an item by id MUST select the row of
  the first item, in section/item order, whose id matches the given id,
  without firing the selection callback.
- **missing-id-selection**: Selecting an item by id MUST leave the current
  selection unchanged when no item's id matches the given id.
- **noop-select-already-selected-id**: Selecting an item by id MUST leave
  the current selection unchanged, and MUST NOT re-issue a selection
  command, when the matching row is already the selected row.
- **restore-selection-by-id-after-resection**: The grouped setter MUST
  re-select, by id, whichever item was selected immediately before the
  call, if an item with that id is still present in the new sections.
- **restore-selection-across-theme-change**: A theme change MUST preserve
  the list's selected row indexes across the reload it performs,
  re-selecting them when they differ afterward.
- **stable-row-node-identity**: Component MUST let the list resolve a
  given logical row to the same valid row across repeated accesses between
  one grouped-setter call and the next, rather than losing that identity
  (and failing to resolve) because a fresh row representation was
  constructed for that row on each access.
- **hide-header-when-title-and-accessory-empty**: Component MUST hide the
  title header view when the trimmed title is empty AND no header
  accessory view is set.
- **hide-footer-when-unset**: Component MUST hide the footer container
  when no footer view is set.
- **header-accessory-below-title**: When a header accessory view is set,
  component MUST lay it out directly below the title label, spanning the
  full width of the header area.
- **footer-spans-sidebar-width**: A footer view installed via the footer
  setter MUST have its leading, trailing, top, and bottom edges pinned to
  its container's, spanning the sidebar's full width.
- **content-below-titlebar-safe-area**: Component MUST keep its list
  content below the window's non-safe top inset (e.g. a full-height
  window's titlebar) by pinning its content's top edge to the root view's
  safe-area boundary rather than its plain top edge, while its
  leading/trailing/bottom edges match the root view's own edges.
- **preferred-width**: Computing the preferred width MUST return exactly
  the widest text-based candidate (the title's rendered width plus its own
  leading inset; each section header's rendered width plus its own
  leading inset; each item's rendered width plus its own chrome width;
  defaulting to 0 when there is no title, header, or item), plus a fixed
  chrome padding of 64pt (30 leading inset + 16 scroller gutter + 18
  trailing margin) - then MUST widen that further to at least the footer
  view's own fitting width (when a footer is set) and to at least the
  header accessory view's own fitting width plus the title's leading
  inset and the header's trailing inset (when an accessory is set). The
  footer and accessory floors are absolute widths, not added to the fixed
  chrome padding.
- **item-accessibility-id-from-title**: Component MUST set each item row's
  label accessibility identifier to a value derived from the item's
  **title** (slugified, and prefixed to namespace it to this component),
  not its id.
- **list-accessibility-id-scope**: Component MUST identify the list
  itself `topic-list` by default, and, when its item identifier prefix is
  scoped (`topic-list.<scope>.item.`), `topic-list.<scope>`, so two lists
  in one window (a settings sidebar and a settings topic's own list)
  never share an identifier. Changing the prefix after loading MUST
  re-identify the list.
- **accessibility-press-selection**: An item row's label MUST respond to
  an accessibility press action by locating its row in the enclosing list
  and selecting it, and MUST first run the selection-gating check for that
  row and return failure without selecting when that check fails.
- **repaint-on-theme-change**: Component MUST update the background color
  of the root view, content stack, header view, and footer container, the
  title label's font and text color, and the scroll/list view background,
  to the newly observed theme palette's values every time a theme change
  is reported.
- **single-column-fills-width**: The list's one column MUST be resized to
  fill the list's available width on every layout pass, so no row ever
  clips its label regardless of when the enclosing view settles the
  sidebar's width.
- **overlay-autohide-scroller**: Component MUST configure the scroll view
  so its vertical scroller floats over content, appearing only while
  scrolling and while the list overflows, and hides itself otherwise.
- **automatic-outline-style**: Component MUST render the list with a
  theme-following material rather than a forced, fixed-appearance
  material, regardless of the active system appearance.
- **item-badge**: Component MUST show an item's badge, when it has one, as a
  trailing label in the secondary text color after the item's label, and
  MUST hide that label for an item without one. The badge label's
  accessibility identifier is the item label's with `.badge` appended.
- **item-subtitle**: Component MUST draw an item's subtitle, when it has a
  non-empty one, on a second line directly under the item's title, in the
  theme's caption font and the secondary text color, truncating at the
  tail, in a row whose height is the larger of the list's standard row
  height and the title font's line height plus the caption font's line
  height plus 4pt above and 4pt below. An item with no subtitle (none or
  empty) MUST render as a single title line vertically centered in the
  row, with the subtitle label hidden, at the list's standard row height.
- **preferred-width-subtitle**: The preferred width MUST count an item's
  subtitle's rendered width in the caption font as a candidate width for
  that item, beside its title's.
- **item-emphasis**: Component MUST render an emphasized item's label in
  the bold variant of the body font, and every other item's in the body
  font.
- **preferred-width-badge-emphasis**: The preferred width MUST measure an
  emphasized item's title in the bold font and MUST add, for an item with
  a badge, the badge gap and the badge's rendered width in the badge font
  to that item's candidate width.
- **row-context-menu**: Component MUST show, for a secondary click on an
  item row, the menu the item-menu provider returns for that row's item,
  and for a secondary click on a section header row the menu the
  header-menu provider returns for that header's title. A provider that is
  unset or returns none, and a click outside the rows, MUST show no menu.
  The menu is built for the clicked row, not the selected one, and opening
  it MUST NOT change the selection.
- **item-double-click**: Component MUST call the double-click callback
  with an item row's item when that row is double-clicked, and MUST NOT
  call it for a section header row or outside the rows.
- **item-drag-payload**: Component MUST let an item row be dragged exactly when the
  drag-payload provider returns a payload for its item, and MUST write that payload
  as a string of the component's item pasteboard type; a section header row, an item
  the provider declines, and every row while no provider is set MUST NOT drag.
- **item-drop-validation**: Component MUST accept a drag carrying its item pasteboard
  type only onto an item row, and only when the drop validator answers yes for the
  dragged payload and that row's item; a drop between rows, onto a section header,
  and every drop while no validator is set MUST be refused.
- **item-drop-delivery**: An accepted drop MUST call the drop callback once with the
  payload and the target row's item; a refused drop MUST NOT call it.
- **section-accessibility-id**: Component MUST set a group header row's
  label accessibility identifier to the identifier its section supplies,
  and MUST clear it when the section supplies none, on every use of the
  header row.
- **confines-to-ui-thread**: The component MUST be usable only on the UI thread.

## Appearance

- **Corner radius**: 4pt on the selection-highlight rounded rect drawn
  behind a selected row. No other corner radius appears in this
  component.
- **Selection highlight**: The rounded rect is the row's bounds inset 2pt
  horizontally and 1pt vertically, filled with the theme's elevated
  surface color and stroked with a 1pt line in the theme's outline color,
  in a key or non-key window alike; a theme that sets a selection-edge
  color adds a 2pt bar in that color down the rect's leading edge,
  clipped to its rounded corners.
- **Padding**: Title header: 10pt top / 6pt bottom inset from the header
  area's edges to its content; 14pt leading and 14pt trailing inset from
  the header area's edges to its content; 8pt vertical gap between the
  title label and the accessory container. Item cell: 4pt leading inset
  from the cell to the icon; 6pt gap between icon and label; 4pt trailing
  inset from the label to the cell's trailing edge. Header (group) cell:
  2pt leading inset, vertically centered. Badge: 6pt gap after the item
  label, 4pt trailing inset to the cell's trailing edge. Subtitle: no gap
  between the title's bottom and the subtitle's top; in a subtitled row
  the title's bottom sits on the row's vertical center line, and the
  subtitle shares the title's leading edge and 4pt trailing inset.
- **Row height**: A row without a subtitle uses the list's standard row
  height. A subtitled row's height is the larger of that standard height
  and the rounded-up sum of the title font's line height, the caption
  font's line height, and 4pt of padding above and 4pt below.
- **Font**: Item labels use the theme's body font (its bold variant for an
  emphasized item); badges use the theme's caption font; group header labels use
  the theme's caption font; an item's subtitle, drawn under its label,
  uses the theme's caption font; the title label uses the theme's button
  font.
  All five read the live theme palette rather than a fixed point size,
  and are reapplied on every cell reuse rather than baked in once at cell
  creation.
- **Background**: The root view, content stack, header view, and footer
  container are all painted with the theme's window-background color; the
  scroll and list backgrounds are set to the same value.
- **Foreground/Text**: Item label: the primary text color when enabled,
  the tertiary text color when disabled. Item icon tint: the accent color
  when enabled, the tertiary text color when disabled. Group header
  label: the secondary text color. Badge label: the secondary text color.
  Item subtitle: the secondary text color (the tertiary text color when the
  item is disabled).
  Title label: the secondary text color.
- **Border**: Not set explicitly anywhere in this component; the scroll
  view's border keeps its platform default, no border - no border is
  drawn around the scroll view. The only stroke is the selection
  highlight's 1pt outline.
- **Shadow**: Not applicable - no shadow is drawn, and no shadow property
  is configured, anywhere in this component.
- **Min/Max size**: No explicit min/max width or height constraint is
  applied to the component's own view; the preferred-width computation
  instead computes a content-driven width for a caller (e.g. an enclosing
  split view) to size the sidebar to, rather than the sidebar enforcing
  its own bounds. The item icon has a fixed 16x16pt size.

## States

| State | Appearance change |
|-------|------------------|
| Default (unselected, enabled item row) | Item font, primary text color label, accent-color-tinted icon; row background follows the window-background color. |
| Disabled item row | Item font, tertiary text color label, tertiary-text-color-tinted icon, tertiary text color subtitle; identical selection/press behavior to an enabled row (see **disabled-item-selectability**). |
| Emphasized item row | The label is drawn in the bold variant of the body font; colors are unchanged. |
| With badge | A trailing label in the caption font and secondary text color, 6pt after the item label and 4pt from the cell's trailing edge; the badge keeps its full width and the item label truncates first. |
| With subtitle | A two-line row: the title, and under it the subtitle in the caption font and secondary text color. Rows without a subtitle are single-line. |
| Selected row | A 4pt-corner-radius rect, inset 2pt horizontally / 1pt vertically, filled with the theme's elevated surface color and stroked 1pt in its outline color, drawn behind the row, in a key or non-key window alike. |
| Group header row | Header font, secondary text color, marked as a group row; not selectable; no disclosure control. |
| Drop target | The component draws no drop highlight of its own: an item row a drop is offered onto shows the platform list's default drop-on-row feedback. |
| Pressed | Not applicable: this component defines no visual state distinct from Selected for a row's press - a click or an accessibility press both resolve directly to the same selection action, with no separate transient "pressed" appearance. |
| Focused | The list's focus ring is turned off, because the platform ring vanishes in a non-key window; the selected row's outline is the focus indication. |
| Loading | Not applicable: the flat and grouped setters apply their row model synchronously; source defines no async load and no loading/pending indicator. |

## Accessibility

- **Role/trait**: Not explicitly set via a custom accessibility role
  anywhere in this component; the list, its rows, and its cells use the
  platform's default roles, with group header rows marked as group rows.
- **Label requirements**: Each item row's label carries an explicit
  accessibility identifier (a slugified form of the item's title,
  prefixed for this component - see **item-accessibility-id-from-title**;
  the prefix is `topic-list.item.` unless the owner gives the list its own,
  `topic-list.<scope>.item.`, which a list sharing a window with another
  list does so that a title both show is not one identifier for two rows),
  and its accessible name is its own displayed text (the item's title) -
  no separate accessibility-label override is set. A group header's
  label carries the identifier its section supplies (see
  **section-accessibility-id**), set on every use of the pooled cell and
  cleared when the section supplies none; title and
  footer/accessory views carry no accessibility identifier in this
  component.
- **Announce state changes**: Not implemented. When the grouped setter
  reloads the list with a different row count, no accessibility change
  notification informs assistive technology that the visible row set
  changed; a screen-reader user hears nothing until navigating back into
  the list.
- **Keyboard and assistive-technology paths**: Arrow-key row navigation
  and keyboard selection are the list's platform defaults, gated by the
  same selection-gating check as a click; an item row's label answers an
  accessibility press by selecting its row. Drag and drop has no keyboard
  or assistive-technology alternative: the component adds no key command
  or accessibility action that moves a payload onto a row. The row
  context menu has no keyboard path of its own either: the component adds
  no key command or accessibility action for it, and because the menu is
  built for the list's clicked row, opening it with no clicked row yields
  an empty menu, which is not shown. The double-click callback likewise
  has no keyboard equivalent.
- **Minimum tap target**: The list uses its platform's default row-sizing
  style rather than a custom row height, so the row's actual height is
  derived from that default style rather than a literal value this
  component sets. Whatever value that resolves to for the fonts this
  component uses is well under the 44x44pt iOS minimum. This is expected
  for a pointer/keyboard-driven desktop list (not a touch surface); the
  44x44pt (iOS) / 48x48dp (Android) minimum applies to the touch-platform
  translations described in Platform Notes, not to this desktop control.
  Additionally, an item row label's accessibility press handler gives
  assistive technology a press path into a row regardless of its rendered
  size, since activation does not depend on a pointer hitting a physical
  target.

## Conformance Test Vectors

| ID | Requirements | Input | Expected |
|----|-------------|-------|----------|
| topic-list-001 | group-items-by-section | Populating the list with two sections, each holding two items, in a given order | The list's rows, top to bottom, are exactly those items in the given section/item order |
| topic-list-002 | header-row-for-titled-section | A section titled "Recents" with one item | A group header row reading "Recents" appears above that item's row |
| topic-list-003 | omit-header-for-untitled-section | A section with no title and two items | No group header row appears; only the two item rows are shown |
| topic-list-004 | flat-row-hierarchy, hide-disclosure-controls | Any populated list | Every node is reported as not expandable, and no row shows a disclosure control |
| topic-list-005 | hide-outline-column-header | Inspect the list after it loads | The list's built-in column header bar is disabled and never drawn |
| topic-list-006 | header-rows-not-selectable | Click, or send an accessibility press action to, a group header row | The selection-gating check fails; the row does not become selected |
| topic-list-007 | disabled-item-selectability | An item marked disabled; select it by click | The row becomes selected and the selection callback is invoked with that item, identically to an enabled item |
| topic-list-008 | mute-disabled-item-appearance | Two items, each with a subtitle, one marked disabled, one not | The disabled row's label, icon tint and subtitle use the tertiary text color; the enabled row's use the primary text color, the accent color and the secondary text color |
| topic-list-009 | render-item-without-icon-when-nil | An item constructed with no icon | Its row's image view holds no image; no placeholder or broken image appears |
| topic-list-010 | user-selection-callback | User clicks an unselected item row | The selection callback is invoked exactly once with that item |
| topic-list-011 | suppress-onselect-on-programmatic-selection | Select an item by id for an unselected, present id | The row becomes selected but the selection callback is NOT invoked |
| topic-list-012 | select-item-by-id, missing-id-selection | Two items with ids "a" and "b"; select by id "b", then select by id "z" | The first call selects "b"'s row; the second call leaves "b" selected (no change, no crash) |
| topic-list-013 | noop-select-already-selected-id | The row for id "b" is already selected; select by id "b" again | No selection command is re-issued; selection and the selection callback are unaffected |
| topic-list-014 | restore-selection-by-id-after-resection | Item "b" selected; call the grouped setter with a new section list that still contains an item with id "b" | After reload, the row for id "b" is selected again, with no selection callback firing for the transient deselection |
| topic-list-015 | restore-selection-across-theme-change | A row is selected; the active theme changes | After the theme change is applied, the same row is still selected, with no spurious empty-selection callback |
| topic-list-016 | stable-row-node-identity | Call the grouped setter once, then select by id an item present since that call | The list resolves a valid row for that item |
| topic-list-017 | hide-header-when-title-and-accessory-empty | Set the title to none and no header accessory view set | The header view is hidden |
| topic-list-018 | hide-footer-when-unset | Set the footer view to none | The footer container is hidden |
| topic-list-019 | header-accessory-below-title | Set the title to "Panels" and set a header accessory view (e.g. a search field) | The header shows the title label above the accessory view, both spanning the header's width |
| topic-list-020 | footer-spans-sidebar-width | Set a footer view (e.g. an actions bar) | The footer view's leading/trailing edges equal the footer container's; it visually spans the sidebar |
| topic-list-021 | content-below-titlebar-safe-area | Host the component's view in a window whose content extends under the titlebar | The content's top sits at the safe-area inset, not the raw top of the view, so the titlebar does not overlap the list |
| topic-list-022 | preferred-width | One item titled "A very long item title" and no title/footer/accessory | Computing the preferred width returns exactly the item's chrome width plus the rendered width of "A very long item title" in the item font, plus the fixed chrome padding (64pt) |
| topic-list-023 | item-accessibility-id-from-title | An item with id "row-7", title "Appearance" | The row label's accessibility identifier is derived from "appearance" (its slugified title), not from "row-7" |
| topic-list-024 | accessibility-press-selection | Send an accessibility press action to an item row's label | The press selects the row and reports success |
| topic-list-024b | accessibility-press-selection | Install a selection-gating override that fails; send an accessibility press action to an item row's label | The press reports failure; the row does not become selected |
| topic-list-025 | repaint-on-theme-change | Active theme changes from light to dark | Root view, content stack, header view, footer container backgrounds, title label font/color, and list/scroll backgrounds all update to the new palette's values |
| topic-list-026 | single-column-fills-width | Enclosing split view widens the sidebar by 40pt | The list's single column widens by the same amount on the next layout pass; no row clips its label |
| topic-list-027 | overlay-autohide-scroller | Inspect the scroll view after it loads | The vertical scroller floats over content and auto-hides when not scrolling |
| topic-list-028 | automatic-outline-style | Inspect the list's rendering style after it loads | The list renders with the theme-following material, not the forced dark material |
| topic-list-029 | confines-to-ui-thread | Use the component from a thread other than the UI thread | The use is rejected, at build time or by a runtime check; the component's state is unchanged |
| topic-list-030 | item-badge, item-emphasis | Items `main` (badge `↑2 ↓1`, emphasized) and `dev` (no badge) | `main`'s badge label reads `↑2 ↓1`, is visible and is identified `topic-list.item.main.badge`; `main`'s label is bold; `dev`'s badge label is hidden and its label is not bold |
| topic-list-031 | preferred-width-badge-emphasis | One item `main`, then the same item with badge `↑12 ↓34` | The second preferred width is larger than the first |
| topic-list-032 | row-context-menu | Sections `Branches` (`main`) and `Tags` (`v1`); an item provider returning a menu per item, a header provider returning one only for `Tags`; ask each row and rows -1 and 4 | `Branches` header: no menu; `main`: `main`'s menu; `Tags` header: the `Tags` menu; `v1`: `v1`'s menu; outside the rows: no menu |
| topic-list-033 | row-context-menu | The same sections with no providers set | No row has a menu |
| topic-list-034 | item-double-click | Double-click each of the four rows and row 9 | The callback receives `main`, then `v1`, and nothing else |
| topic-list-035 | row-context-menu, item-double-click | Inspect the list after it loads; open its menu with no row clicked | The list carries a menu and a double-click action; the opened menu is empty, so none is shown |
| topic-list-036 | item-drag-payload | Sections `Branches` (`main`, `dev`); a payload provider returning the item's id for `dev` only; ask each row for its drag writer | `dev` writes `dev` as the item type; the header and `main` write nothing; with no provider nothing writes |
| topic-list-037 | item-drop-validation, item-drop-delivery | The same list, a validator accepting only `dev` onto `main`; drop `dev` and then `x` onto `main`, `dev` onto the header and row 9 | Only `dev` onto `main` is valid, and the callback receives (`dev`, `main`) once |
| topic-list-038 | item-drop-validation | Inspect the outline after it loads | It is registered for the item pasteboard type |
| topic-list-039 | item-subtitle | Items `a` (subtitle "Service - API key") and `b` (no subtitle) | `a`'s row shows the subtitle under its title in the caption font and secondary color, truncating at the tail, and is taller than the standard row height; `b`'s row is a single title line at the list's standard row height with its subtitle label hidden |
| topic-list-040 | item-subtitle | An item whose subtitle is "" | The row is a single title line at the list's standard row height with its subtitle label hidden |
| topic-list-041 | preferred-width-subtitle | One item, title "A", subtitle wider than the title | The preferred width is computed from the subtitle's width |
| topic-list-042 | section-accessibility-id | Sections `Branches` (accessibility identifier `refs.branches`) and `Tags` (none), each with one item; render both header rows, then re-render the reused header cell for `Tags` | The `Branches` header label's accessibility identifier is `refs.branches`; the `Tags` header label has no accessibility identifier |
| topic-list-043 | list-accessibility-id-scope | Load a list; scope its item prefix to `AI Connections`; then reset the prefix to the default; then ask for the list identifier of prefix `custom.` | The list is `topic-list.ai-connections` once scoped, `topic-list` once reset, and `topic-list` for the unscoped custom prefix |
## Edge Cases

- Null/empty input (MUST): An empty grouped setter call yields an empty
  row cache; the list shows zero rows and the selected-item query returns
  none. An item's icon and a section's title are both optional and handled
  per **render-item-without-icon-when-nil** and
  **omit-header-for-untitled-section**; an item's id/title are
  non-optional, so the type system rules out a missing value for them.
- Boundary values (MUST): With no sections, no title, no footer, and no
  header accessory, computing the preferred width returns exactly the
  fixed chrome padding (64pt) - the minimum value this computation can
  produce. Source imposes no maximum on section or item count; any array
  size is handled uniformly through the same row model.
- Duplicate item ids (SHOULD): Selecting by id resolves via a first-match
  lookup; if two items across sections share an id, only the row for the
  first match in list order is ever selected by this operation - source
  performs no uniqueness validation. Callers SHOULD supply unique ids
  across all sections passed to one grouped-setter call.
- Concurrent access: Not applicable - the component confines all reads
  and writes of its section list, row cache, and selection-suppression
  counter to a single execution context (see Platform Notes for the exact
  confinement mechanism); source provides no path for two threads to
  mutate this component's state simultaneously.
- Error states: Not applicable - this component contains no throwing
  function, no result type, and no network or file-system call; the
  flat/grouped setters and selecting an item by id are synchronous,
  non-failing operations with no failure mode to represent beyond the
  silent no-ops already described above (missing id, already-selected
  id).
- Offline/disconnected: Not applicable - the component performs no
  networking anywhere in source; it only renders caller-supplied
  in-memory data.
- Header row reached via selected-item query (MUST): The selected-item
  query's guard returns none defensively if the current selection were
  ever a group header row; in practice this cannot occur because the
  selection-gating check already refuses to select header rows, but the
  accessor does not rely on that invariant holding elsewhere in the
  delegate chain.
- Nested selection-suppression scopes (MUST): The selection-suppression
  counter is an integer nesting counter, not a boolean, specifically so
  that a suppression scope nested inside another still leaves suppression
  active until the outer scope also exits; no call site in this component
  nests scopes today, but the suppression mechanism supports it without
  change if a future call site does.

## Configuration

| Option | Type | Default | Description |
|--------|------|---------|-------------|
| Sections (set via the grouped or flat setter) | A list of sections (each with an optional title and items) | Empty | Full sectioned row model; the grouped setter groups rows with headers per non-empty section title, the flat setter wraps items in one untitled section. |
| Selection callback | A callback receiving the newly selected item, or none | none | Invoked with the newly selected item, or none, on a user-driven selection change; never invoked for a programmatic change made through selecting by id or a theme-triggered reload. |
| Title | An optional string | none | Text shown in the optional header above the list, set via the title setter; empty or unset hides the header unless a header accessory view is set. |
| Footer view | An optional view | none | Client view pinned below the list via the footer setter, spanning the sidebar width; unset collapses the footer to zero height. |
| Item menu provider | A function from an item to an optional menu | none | Builds the context menu for a secondary-clicked item row; none shows no menu. |
| Header menu provider | A function from a section title to an optional menu | none | Builds the context menu for a secondary-clicked section header row; none shows no menu. |
| Double-click callback | A callback receiving the double-clicked item | none | Invoked with an item row's item when the row is double-clicked; never for a header row. |
| Header accessory view | An optional view | none | Client view shown directly beneath the title and above the list via the accessory setter, spanning the header's width; unset collapses to nothing. |
| Drag-payload provider | A function from an item to an optional string | none | Gives the string an item row is dragged with; none, or an unset provider, makes the row not draggable. Header rows never drag. |
| Drop validator | A function from a payload string and a target item to a yes/no answer | none | Decides whether a dragged payload may be dropped onto an item row; unset, nothing can be dropped. |
| Drop callback | A callback receiving the dropped payload string and the target item | none | Invoked once for each drop the validator accepted. |
| Section accessibility identifier | An optional string, per section | none | The accessibility identifier set on the section's group header row label; none leaves the header without one. |
| Item id | A string, per item | required | The caller's key, matched by selecting an item by id and by restoring the selection after a grouped-setter call. |
| Item title | A string, per item | required | The row's label text and the source of its accessibility identifier. |
| Item icon | An optional image, per item | none | Drawn at 16x16pt before the label; none leaves the image view empty. |
| Item disabled | A yes/no flag, per item | no | Mutes the row's label, icon and subtitle; does not affect selection. |
| Item badge | An optional string, per item | none | Short trailing text after the label; none or empty shows no badge. |
| Item emphasized | A yes/no flag, per item | no | Draws the label in the bold variant of the body font. |
| Item subtitle | An optional string, per item | none | A second line under the title; none or empty draws a single-line row. |

## Deep Linking

Not applicable: this is a reusable, embeddable sidebar component with no
URL scheme, route, or deep-link handler anywhere in source; a host decides
how and where to present it.

## Localization

| String Key | Default (en) | Context |
|-----------|-------------|---------|
| n/a | — | This component defines no user-facing string literal of its own. |

Not applicable beyond the row above: every displayed string - item titles,
section titles, and the list's own title - comes from caller-supplied
data, not from a string table owned by this component. The only string
literals in this component are internal identifiers used for the list's
own bookkeeping and accessibility, never shown on screen.

## Accessibility Options

- **Reduce Motion**: Not applicable - source defines no animation or
  transition anywhere in this component; every state change (selection,
  resection, theme repaint) is an instantaneous property assignment or a
  synchronous reload.
- **Increase Contrast**: Not applicable to this component specifically -
  it never assigns a raw color literal; every color it uses is read from
  the active theme palette. Whether the active palette itself adjusts
  under Increase Contrast is that theme system's responsibility, not
  something this component decides or can override.
- **Differentiate Without Color**: Not implemented. A disabled item is
  distinguished from an enabled one only by color - the tertiary text
  color versus the primary text color/accent color (see
  **mute-disabled-item-appearance**) - with no accompanying non-color
  cue: no icon change, no strikethrough, and no opacity reduction, since
  full opacity is explicitly set for every row.

## Feature Flags

Not applicable: no feature-flag or config-gating lookup appears anywhere
in this component; the sidebar always renders whatever it is given.

## Analytics

Not applicable: this component contains no analytics or telemetry call.
The selection callback is the only observable callback, and it is
entirely consumer-supplied - this component neither logs nor reports on
its own selection changes.

## Privacy

- **Data collected**: None by the component itself - it only renders
  caller-supplied item/section values for display.
- **Storage**: In-memory only, for the component's lifetime; nothing is
  written to disk or a settings store by this component. The one exception
  is a drag: dragging an item row writes the string the caller's
  drag-payload provider returned to the system drag pasteboard, under the
  component's item pasteboard type. The payload is entirely caller-chosen;
  with no provider set nothing is written.
- **Transmission**: No networking call appears anywhere in source. A
  dragged payload sits on the system drag pasteboard, which is shared
  across processes rather than private to this component; the component
  sets drag operations only for drops within the same application and
  leaves the operations for other applications at the platform default.
- **Retention**: None beyond the component's lifetime; state is discarded
  when the component is deallocated.

## Logging

Not applicable: source contains no logging call anywhere in this
component.

## Platform Notes

- **SwiftUI**: Use a `List(selection: $selectedID)` built from the same
  `TopicListSection`/`TopicListItem` model, with `Section(header: Text(title))`
  wherever a section's title is non-nil (mirroring
  **header-row-for-titled-section** / **omit-header-for-untitled-section**),
  and a plain, unsectioned `ForEach` when it is nil. Render a disabled row's
  label and `Label` icon with `.foregroundStyle(.tertiary)` while still
  leaving the row tappable/selectable (mirroring
  **disabled-item-selectability** - do not use SwiftUI's `.disabled()`
  modifier, since that would also block selection, unlike the source
  behavior). Compose the optional title/accessory/footer as sibling views
  above and below the `List` in a `VStack`, collapsing each with
  `if let` rather than SwiftUI's `.hidden()` (which still reserves layout
  space), mirroring the zero-height collapse behavior of `isHidden` on a
  `NSStackView` arranged subview. Read the row's rendered text width with
  `(text as NSString).size(withAttributes:)` if a content-driven sidebar
  width equivalent to **preferred-width** is needed. Draw a badge as a
  trailing `Text` in `.secondary` style after the title (**item-badge**),
  an emphasized title with `.bold()` (**item-emphasis**), and a subtitle as
  a second `Text` in `.caption` font and `.secondary` style under the title
  in a `VStack`, with `.lineLimit(1)` and `.truncationMode(.tail)`
  (**item-subtitle**). Attach `.contextMenu` to each item row and to each
  section header (**row-context-menu**), a double-tap gesture or
  `.onTapGesture(count: 2)` to item rows only (**item-double-click**), and
  `.draggable` with the caller's payload string to item rows the provider
  gives one, plus `.dropDestination(for: String.self)` on item rows that
  asks the validator before calling the drop callback
  (**item-drag-payload**, **item-drop-validation**, **item-drop-delivery**).
- **Compose**: Build the outline as a `LazyColumn` with `stickyHeader` items
  for each section whose title is non-nil, and plain items otherwise. Style
  a disabled item's `Text`/`Icon` with `MaterialTheme.colorScheme.onSurfaceVariant`
  (or `LocalContentColor.current.copy(alpha = …)`) while leaving its
  `Modifier.clickable` active, mirroring **disabled-item-selectability**
  (Compose's built-in `enabled = false` on `clickable` would, like SwiftUI's
  `.disabled()`, block the click entirely - do not use it here; `contentColorFor`
  is also the wrong tool, since it returns the content color paired with a
  given background, not a muted tone). Wrap the whole sidebar
  column in a `Surface` whose `color` is read from the active
  `MaterialTheme.colorScheme` so it repaints on theme change, mirroring
  **repaint-on-theme-change**. Compose an optional title/accessory header
  and footer as sibling composables that emit nothing (`if (condition) { … }`)
  when unset, rather than an `AnimatedVisibility` that would animate a
  collapse this component never animates. Put a badge in a trailing
  `Text` with `onSurfaceVariant` color, an emphasized title in
  `FontWeight.Bold`, and a subtitle in a second `Text` styled
  `MaterialTheme.typography.labelSmall` with `maxLines = 1` and
  `overflow = TextOverflow.Ellipsis`. Use `Modifier.combinedClickable`
  with `onLongClick` (or a `DropdownMenu` opened from a secondary-click
  pointer event) for the item and header menus and `onDoubleClick` for
  item rows only, and `Modifier.dragAndDropSource` /
  `Modifier.dragAndDropTarget` on item rows for the drag payload, the drop
  validator and the drop callback.
- **React/Web**: Render the sidebar as a `<nav>` containing a single
  `<ul role="listbox">` for the whole list, mirroring **flat-row-hierarchy**'s
  single-outline model - never one `listbox` per section, which would split
  keyboard navigation and single selection across sections. Wrap each titled
  section's rows in an `<li role="group" aria-labelledby="section-id">`
  containing an `<h3 id="section-id">` for the title followed by that
  section's `<li role="option" aria-selected>` rows; an untitled section's
  rows sit directly in the listbox with no wrapping `group`. Style a disabled item with a muted text/icon color
  class while still attaching its `onClick`/keyboard handlers, mirroring
  **disabled-item-selectability** (do not set the native `disabled`
  attribute, which - like SwiftUI's `.disabled()` - would remove it from the
  tab order and block activation). Give each item's element an `id` or
  `data-testid` derived from a slugified title, mirroring
  **item-accessibility-id-from-title**, and drive CSS custom properties
  (`--surface-bg`, `--text-primary`, etc.) from the active theme so a theme
  switch repaints them, mirroring **repaint-on-theme-change**. Collapse an
  unset header/footer with `display: none` (which removes layout space, like
  AppKit's `isHidden` on a stack view's arranged subview) rather than
  `visibility: hidden`. Render a badge as a trailing `<span>` in the
  secondary text color, an emphasized title with `font-weight: bold`, and
  a subtitle as a second line in the caption size with
  `text-overflow: ellipsis`. Handle `contextmenu` on item and header rows
  (calling `preventDefault()` and showing the provider's menu, or none),
  `dblclick` on item rows only, and HTML5 drag and drop: `draggable="true"`
  with `dataTransfer.setData` on item rows the provider gives a payload,
  and `dragover`/`drop` handlers on item rows that call `preventDefault()`
  only when the validator accepts.
- **AppKit/UIKit** (source platform): Implemented as
  `TopicListViewController`, a `@MainActor`, `open` `NSViewController` that builds its entire view
  hierarchy by hand in `loadView()` - a single-column `NSOutlineView`
  (`ColumnFillingOutlineView`) inside an `NSScrollView`, stacked with an
  optional title/accessory header and an optional client footer in a
  vertical `NSStackView`. It is its own `NSOutlineViewDataSource`/
  `NSOutlineViewDelegate`, with row appearance and theming driven by
  `SemanticPalette` via `ThemePaletteObserver` and `ThemedTableRowView`
  (both defined in the vendored `AgenticDeveloperHubSDKUI` framework this
  target re-exports). There is no UIKit code path in source; a UIKit port
  would replace `NSOutlineView`/`NSScrollView` with a `UITableView` (a flat
  list needs no `UICollectionView` compositional layout), use
  `tableView(_:titleForHeaderInSection:)` for group headers, and would need
  to grow the AppKit `.default` row height - well under 44pt - to at least a
  44pt touch target, since UIKit has no keyboard-first,
  `NSOutlineView`-style default row navigation to fall back on for
  pointer-free selection. Drag and drop: the item pasteboard type is
  `TopicListViewController.itemPasteboardType`
  (`com.agenticdeveloperhub.topic-list.item`), a string. The outline
  registers it in `loadView` and allows `.generic` and `.copy` for local
  drags. A drop is retargeted only by the validator's answer:
  `validateDrop` takes `NSOutlineViewDropOnItemIndex` drops alone and
  returns `.generic`. The providers are `dragPayloadProvider`,
  `dropValidator` and `onDrop`; the list knows nothing of what a payload
  means. The row menu is the outline's own `menu`, refilled from the
  item-menu or header-menu provider for the clicked row each time it
  opens, and a double-click arrives through the outline's `doubleAction`.
- **WinUI 3**: Build the sidebar as a
  `NavigationView` in `Left`/`LeftCompact` display mode, or - if
  `NavigationView`'s chrome (back button, pane toggle) is unwanted - a plain
  `ListView` bound to a flattened collection of `TopicListSection`/
  `TopicListItem` view models, grouped with `CollectionViewSource.IsSourceGrouped
  = true` and a `GroupStyle` whose `HeaderTemplate` renders the section
  title only when it is non-empty (mirroring
  **header-row-for-titled-section**/**omit-header-for-untitled-section** -
  WinUI's `CollectionViewSource` grouping is the direct analog of the
  component's interleaving of header rows and item rows into one flat
  list). Bind each
  `ListViewItem`'s `IsEnabled` to nothing (leave it `true`) and instead bind
  its `Foreground`/icon `Fill` to a converter that returns a muted
  `SolidColorBrush` when the item's `IsDisabled` is set, mirroring
  **disabled-item-selectability** - WinUI's `IsEnabled = false`
  would, like SwiftUI's `.disabled()` and Compose's `enabled = false`,
  also block selection, which source does not do. Use
  `ListView.SelectionMode="Single"` with `SelectedItem`/`SelectionChanged`
  as the analog of the selection callback, and select an item by identity
  (`ListView.SelectedItem = viewModels.First(vm => vm.Id == id)`) as the
  analog of **select-item-by-id**, no-oping when no match is found
  (mirroring **missing-id-selection**). Give the optional title a
  `TextBlock` and the optional accessory/footer `ContentPresenter`s bound to
  nullable view-model properties, collapsing each to `Visibility.Collapsed`
  (which, like AppKit's `isHidden` on a stack panel child, removes it from
  layout - not `Opacity="0"`) when unset, mirroring
  **hide-header-when-title-and-accessory-empty**/**hide-footer-when-unset**.
  Re-theme the `NavigationView`/`ListView`'s brushes from
  `Application.Current.Resources` `ThemeResource`s (or re-apply them in an
  `ActualThemeChanged` handler) so a theme switch repaints the sidebar,
  mirroring **repaint-on-theme-change**. Set `AutomationProperties.AutomationId`
  on each `ListViewItem` to the slugified title (mirroring
  **item-accessibility-id-from-title**) while `AutomationProperties.Name`
  carries the plain title as the item's accessible name, since WinUI's UI
  Automation tree, like AppKit's, exposes the item's own element rather than
  a synthesized row wrapper as the natural place to attach an identifier and
  a name. Template a badge as a trailing `TextBlock` with the secondary text
  brush, an emphasized title with `FontWeight="Bold"`, and a subtitle as a
  second `TextBlock` in the caption style with
  `TextTrimming="CharacterEllipsis"`. Attach a `ContextFlyout` to item rows
  and to the group header template, handle `DoubleTapped` on item rows
  only, and set `CanDragItems="True"` with a `DragItemsStarting` handler
  that writes the provider's payload (cancelling for an item it declines),
  plus `AllowDrop` with `DragOver`/`Drop` handlers on item rows that ask the
  validator before calling the drop callback.

## Reference Implementations

| Platform | Location | Conformance |
|----------|----------|-------------|
| apple | `packages/apple/AgenticDeveloperHubSDK/macOS/UI/ViewControllers/TopicListViewController.swift` | confirmed (1.5.0) |

## Design Decisions

- **Decision**: (AppKit) Cache `TopicListNode` instances in `rootNodesCache`
  across accesses, rebuilding them only inside `setSections(_:)`, instead
  of recomputing `rootNodes` fresh on every access.
  **Rationale**: Per the property's doc comment, `NSOutlineView` identifies
  items by reference; rebuilding on every access (the prior behavior) made
  `outlineView.row(forItem:)` always return -1, which silently broke
  `selectItem(withId:)`.
  **Approved**: pending
- **Decision**: Let `shouldSelectItem` and `TopicListItemLabel.accessibilityPerformPress()`
  gate selection only on node kind (`.item` vs. `.header`), never on
  `TopicListItem.isDisabled`.
  **Rationale**: Source draws no such distinction - a "coming soon" placeholder
  item stays reachable and selectable by mouse, keyboard, and assistive
  technology alike; only its rendered appearance is muted. A consumer that
  wants a disabled item to be truly inert must check `isDisabled` itself
  inside its `onSelect` handler.
  **Approved**: pending
- **Decision**: (AppKit) Track suppression of `onSelect` with an integer
  nesting counter (`selectionSuppressionDepth`), not a boolean flag.
  **Rationale**: Per the property's doc comment, a single suppression scope must
  absorb both the notification `reloadData()` posts when it drops the
  selection and the one the following re-selection posts - AppKit delivers
  both synchronously within the scope - so the counter, not a one-shot
  flag, is what keeps a single scope correct.
  **Approved**: pending
- **Decision**: (AppKit) Override `layout()` on `ColumnFillingOutlineView` to
  call `sizeLastColumnToFit()` after `super.layout()`, rather than setting
  the column's `width` directly.
  **Rationale**: Per the class's doc comment, setting `column.width` directly
  from `layout()` re-enters `NSTableView.tile`/`setFrameSize` and throws;
  `sizeLastColumnToFit()` after `super.layout()` is the safe primitive.
  **Approved**: pending
- **Decision**: (AppKit) Set `outlineView.style = .automatic` rather than the
  more visually apt `.sourceList`.
  **Rationale**: Per the source comment, `.sourceList` forces an internal
  `NSVisualEffectView` dark material regardless of `NSApp.appearance`;
  `.automatic` lets the outline's background follow this component's own
  theme instead.
  **Approved**: pending
- **Decision**: (AppKit) Pin `contentStack`'s top anchor to the root view's
  `safeAreaLayoutGuide.topAnchor` instead of its plain `topAnchor`.
  **Rationale**: Per the source comment, in a window whose content runs the
  full height (so the sidebar's fill reaches up behind the window buttons)
  the titlebar overlaps this view, and the list must begin below it;
  everywhere else that inset is zero and nothing moves.
  **Approved**: pending
- **Decision**: (AppKit) Put the accessibility identifier and `AXPress`
  handling on the item's `NSTextField` label (`TopicListItemLabel`), not
  on `NSTableCellView` or `NSTableRowView`.
  **Rationale**: Per the source comment, AppKit synthesizes a table's `AXRow`
  and `AXCell` elements itself; an identifier or action attached to
  `NSTableRowView`/`NSTableCellView` never reaches the accessibility tree,
  so the label is the row's one real element in it.
  **Approved**: pending
- **Decision**: Derive an item row's accessibility identifier from its `title`
  (slugified), not from its `id`.
  **Rationale**: Per the source comment, `id` is the caller's private key - in
  the settings window it is a panel's index in an array - so it names
  whichever row a given index currently holds and renames itself whenever a
  row is inserted above it. The title is what the row is called on screen,
  which is what someone driving the list actually knows about it.
  **Approved**: pending
- **Decision**: (AppKit) Offer a drop only onto an item row
  (`NSOutlineViewDropOnItemIndex`), never between rows or onto a section
  header, and answer an accepted proposal with `.generic`.
  **Rationale**: Per the `dropValidator` doc comment, only a drop onto an
  item row is ever offered; the list attaches no meaning to a payload and
  has no row reordering, so whether a drop is allowed and what it does are
  the validator's and the drop callback's, and `.generic` names no copy or
  move the list would itself perform.
  **Approved**: pending
- **Decision**: (AppKit) Declare the class and its setters `open`, so a
  consumer may subclass it, while every behavior a caller needs is reachable
  through closures, providers and setters on an instance.
  **Rationale**: The settings panel list subclasses it to map its own panel
  model onto sections and translate row selection back to a panel, and is
  itself `open` so client apps can customize row presentation or add
  secondary actions; other consumers (the Git refs sidebar) hold an
  instance and configure it through those seams.
  **Approved**: pending

## Compliance

| Check | Status | Category |
|-------|--------|----------|
| should-separate-ui-logic-and-data ([adc.principle.separation-of-concerns](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/1357be12-5a58-4143-a570-849c114770c5)) | passed | Best Practices |
| must-unit-test-business-logic ([adc.guideline.implementing.testing.testing](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/42220186-4305-45cd-8e7d-a8d1172b6fbd)) | partial | Best Practices |
| must-support-keyboard-and-switch-control ([adc.guideline.implementing.accessibility.accessibility](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/3d970d6a-2d71-48f3-9f84-69c1d823d6e8)) | partial | Accessibility |
| must-fully-support-screen-readers ([adc.guideline.implementing.accessibility.accessibility](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/3d970d6a-2d71-48f3-9f84-69c1d823d6e8)) | partial | Accessibility |
| should-use-dynamic-type-throughout ([adc.guideline.implementing.accessibility.dynamic-type](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/9dae85c5-85ff-4dd1-9bc4-5e923452dba8)) | partial | Accessibility |
| must-meet-wcag-aa-contrast ([adc.guideline.implementing.accessibility.accessibility](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/3d970d6a-2d71-48f3-9f84-69c1d823d6e8)) | partial | Accessibility |
| must-support-platform-theming ([adc.guideline.implementing.ui.theming](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/5cc9773e-78de-493e-891c-2a819baf9b60)) | passed | Platform Compliance |
| should-store-in-platform-resource-files ([adc.guideline.implementing.internationalization.localization](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/57cbdb9d-4cf7-4a39-bdd8-99d28be983ca)) | passed | Internationalization |

must-support-keyboard-and-switch-control is partial: `NSOutlineView`'s default arrow-key row
navigation is never disabled or overridden, and `shouldSelectItem` gates
keyboard-driven selection the same way it gates a click; every item row's
accessible name is also its own title text, with a stable, title-derived
accessibility identifier alongside it. But drag and drop, the row context
menu and the double-click callback have no keyboard path (see **Keyboard
and assistive-technology paths** under Accessibility). must-fully-support-screen-readers is partial:
labels and an `AXPress` path exist, but no announcement is posted when
`setSections(_:)` changes the visible row set, and a disabled item is
distinguished from an enabled one by color alone with no secondary cue (see
**Announce state changes** under Accessibility and **Differentiate Without
Color** under Accessibility Options).
should-use-dynamic-type-throughout is partial because `CellMetrics.itemFont`/`headerFont`/
`titleFont` all read live palette fonts (`palette.font(.body)` etc.) rather
than a fixed point size, but this file cannot confirm whether
`SemanticPalette.font(_:)` itself scales with the system's text-size
setting. must-meet-wcag-aa-contrast is partial because every color comes from
`SemanticPalette` tokens whose actual contrast values are not stated in this
file's source. must-support-platform-theming passes because the root view, `contentStack`,
`headerView`, `footerContainer`, title label, and outline/scroll backgrounds
all repaint from `SemanticPalette` on every `ThemePaletteObserver` change
(see **repaint-on-theme-change**). should-store-in-platform-resource-files passes because
this file defines no user-facing string literal of its own - every
displayed string is caller-supplied data. `touch-target-size` is not listed:
AppKit's `.default` row-size style yields a row height well under 44×44pt,
but that check governs touch surfaces and this is a pointer/keyboard-driven
macOS list - not a defect, and not an applicable check for this control (the
44×44pt/48×48dp threshold does apply to the touch-platform translations
described in Platform Notes).

should-separate-ui-logic-and-data is passed: `TopicListViewController` renders sections and rows from `TopicListItemProtocol` values handed to it and reports selection outward, with no domain knowledge of what a topic is or what selecting it does. must-unit-test-business-logic is partial. `TopicListViewControllerTests.swift` covers preferred-width measurement, badges and emphasis (030, 031), selection applied before the view loads, the item and header context menus and the double-click callback (032-035), and drag payloads, drop validation and delivery, and the outline's pasteboard registration (036-038). `TopicListSubtitleTests.swift` covers the subtitle's drawing, its tertiary color on a disabled item, the single-line row without one, the taller subtitled row, a reused cell dropping its subtitle, and the subtitle's share of the preferred width (039-041). `TopicListSelectionTests.swift` covers the turned-off focus ring and the outlined selection row. Disabled rows' label and icon colors, selection gating, the accessibility press, user-driven selection callbacks, selection restore across a grouped-setter call on a loaded list or across a theme change, theme repaint, and the section accessibility identifier (042) have no tests in these files.

## Change History

| Version | Date | Author | Summary |
|---------|------|--------|---------|
| 1.0.0 | 2026-09-23 | Mike Fullerton | Initial creation |
| 1.1.0 | 2026-09-23 | Mike Fullerton | Lint pass: rewrote requirements and test vectors to remove private AppKit identifiers (`rootNodesCache`, `TopicListNode`, `buildRootNodes(from:)`, `sizeLastColumnToFit()`, `ColumnFillingOutlineView`) in favor of observable behavior, keeping the mechanism under Platform Notes/Design Decisions; renamed five action-phrased requirements to subject-only names (`disabled-item-selectability`, `ax-press-selection`, `preferred-width`, `missing-id-selection`, `user-selection-callback`) and updated every citation; gave the Border and Minimum-tap-target Appearance/Accessibility entries concrete, source-grounded values instead of vague claims; stated the exact `preferred-width` formula and made its test vector assert equality; split the ax-press test vector into a positive and a gated-false case and made the scroller/outline-style vectors deterministic; fixed a false Design-Decisions cross-reference in the duplicate-item-ids edge case; corrected the WinUI `AutomationId`/`Name` mapping, removed an editorializing WinUI aside, fixed the Compose disabled-item color guidance, and restructured the React/Web notes to one listbox with grouped sections; dropped the redundant `macos` tag; rewrote the Compliance table to cite only real catalog checks (dropping fabricated ones and the inapplicable `touch-target-size` row, adding `dynamic-type-support` and `platform-theming`). |
| 1.1.1 | 2026-09-24 | Mike Fullerton | Phase 6 lint: re-audited open-question markers against the marker rules; kept markers are one-line named bullets. |
| 1.1.2 | 2026-09-25 | Mike Fullerton | Moved into the library cookbook; added Reference Implementations. |
| 1.2.0 | 2026-09-27 | Mike Fullerton | Platform-neutral description; platform specifics in Platform Notes; moved to ui/navigation/. |
| 1.2.1 | 2026-10-04 | Mike Fullerton | Added Compliance rows for separation-of-concerns and unit-test-coverage |
| 1.2.2 | 2026-10-04 | Mike Fullerton | UI-thread confinement restated as the shared confines-to-ui-thread requirement, with a test vector; the @MainActor mechanism is in Platform Notes. |
| 1.3.0 | 2026-11-13 | Mike Fullerton | Items can carry a trailing badge and be emphasized (bold); the preferred width measures both. Item and section header context menus from client providers, and a double-click callback for item rows (vectors 032-035). |
| 1.4.0 | 2026-11-15 | Mike Fullerton | Drag and drop: items drag a client payload of the item pasteboard type, drops onto an item row are validated and delivered to the client (vectors 036-038). |
| 1.4.1 | 2026-11-16 | Mike Fullerton | Sections carry an optional accessibility identifier |
| 1.5.0 | 2026-11-19 | Mike Fullerton | Item subtitle drawn under the title in the caption font and secondary color |
| 1.6.0 | 2026-12-08 | Mike Fullerton | The list's own accessibility identifier follows a scoped item prefix (topic-list.<scope>), so two lists in one window never share one (vector 043) |
| 1.6.1 | 2027-01-01 | Mike Fullerton | Compliance cites guideline rules in place of the retired compliance checks |
