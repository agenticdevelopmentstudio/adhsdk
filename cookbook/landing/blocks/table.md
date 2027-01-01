---
id: b0ce8cbb-31ac-425a-889c-68e699d24578
title: "Table"
type: ingredient
version: 1.1.3
status: review
language: en
created: 2026-09-22
modified: 2027-01-01
author: Mike Fullerton
copyright: 2026 Mike Fullerton
license: MIT
summary: "A semantic table for displaying rows of data under labeled columns, with a required caption identifying the data and optional visual caption display."
platforms:
  - typescript
  - web
tags:
  - table
  - data-display
  - accessibility
depends-on: []
related:
  - d04eef56-2dbf-4148-964b-c095f242227f
references:
  - https://www.w3.org/WAI/tutorials/tables/
  - https://html.spec.whatwg.org/multipage/tables.html#the-caption-element
  - https://developer.mozilla.org/en-US/docs/Web/HTML/Element/th#attr-scope
approved-by: ""
approved-date: ""
---

# Table

## Overview

A data-presentation component that renders HTML semantic table structure with labeled columns, data rows, and a required caption. The caption is always provided but visually hidden by default to avoid redundancy with surrounding prose while remaining available to screen readers. Rows are validated at render time to ensure they match the column count, preventing silent misalignment of cells into wrong columns.

## Behavioral Requirements

- **caption-required**: Component MUST accept a required `caption` prop (ReactNode) that identifies the data population represented by the table rows.
- **row-width-validation**: Component MUST throw an error if any row has a length that does not match the `columns` array length, reporting the offending row index and cell counts.
- **caption-hidden-by-default**: Component MUST render the caption element and hide it from visual display by default (via `lp-sr-only` class), ensuring screen reader access to the caption.
- **visible-caption-option**: Component MUST accept an optional `showCaption` boolean prop that, when true, renders the caption visibly on the page (removing the `lp-sr-only` class).
- **column-headers-scoped**: Component MUST render a `<thead>` containing a single row of column headers, each wrapped in a `<th>` element with `scope="col"` attribute.
- **tbody-rows**: Component MUST render a `<tbody>` containing one row per entry in the `rows` prop, with each cell rendered as a `<td>` element.
- **columns-prop**: Component MUST accept a required `columns` array prop (ReactNode[]) that defines the header labels and establishes the table width.
- **rows-prop**: Component MUST accept a required `rows` array prop (ReactNode[][]) that defines the data cells, organized as rows.
- **scroll-container**: Component MUST wrap the table in a div element with class `lp-table-scroll` to enable horizontal scrolling on narrow viewports.
- **table-class**: Component MUST apply the `lp-table` class to the `<table>` element.

- **reports-first-mismatched-row**: When more than one row has the wrong width, Component MUST report the index of the first (lowest-index) bad row in the thrown error; it does not assume only one row can be invalid.
## Appearance

- **Container**: Div wrapper with class `lp-table-scroll` provides horizontal scroll context.
- **Table**: `<table>` element with class `lp-table`.
- **Headers**: `<th>` elements within `<thead>` render column labels (ReactNode content).
- **Cells**: `<td>` elements within `<tbody>` render row data (ReactNode content).
- **Caption**: `<caption>` element; visually hidden via `lp-sr-only` class unless `showCaption` is true.

Not applicable: Styling (font, color, spacing, shadows) is defined via CSS classes and is not specified by the component.

## States

Not applicable: This component is a static data container with no interactive or loading states. It either renders successfully or throws a validation error at render time.

## Accessibility

- **Semantic table structure**: Component uses native `<table>`, `<thead>`, `<tbody>`, `<th>`, `<td>`, and `<caption>` elements, providing structural semantics to assistive technology.
- **Column headers**: Each column header in `<th>` has `scope="col"` attribute, associating cells with their column.
- **Caption requirement**: The caption prop is required and always rendered, ensuring screen readers announce what data the table represents.
- **Caption visibility toggle**: The `showCaption` prop allows the caption to be displayed visually when the surrounding context does not already identify the table's purpose.
- **Screen reader only class**: The `lp-sr-only` class hides the caption from sighted users by default while preserving it for screen readers.

- **Scroll container**: The `lp-table-scroll` wrapper scrolls horizontally on narrow viewports, but the source does not make it focusable or name it, so keyboard users cannot scroll it. A host that needs keyboard access SHOULD give the wrapper `tabindex="0"`, `role="region"` and an accessible name taken from the caption; the component does not do this today (see the keyboard-navigable row in Compliance).
## Conformance Test Vectors

| ID | Requirements | Input | Expected |
|----|-------------|-------|----------|
| table-001 | caption-required, columns-prop, rows-prop | `caption="Run Results"`, `columns=["Date", "Status"]`, `rows=[["2026-09-22", "Pass"], ["2026-09-21", "Fail"]]` | Table renders with caption "Run Results" hidden from visual display and two rows of data |
| table-002 | column-headers-scoped | `columns=["Name", "Role"]` | `<thead>` contains `<tr>` with two `<th scope="col">` elements containing "Name" and "Role" respectively |
| table-003 | tbody-rows | `rows=[["Alice", "Engineer"], ["Bob", "Designer"]]` | `<tbody>` contains two `<tr>` elements, each with two `<td>` elements containing the correct data |
| table-004 | row-width-validation | `columns=["A", "B"]`, `rows=[["1", "2"], ["3"]]` (second row has 1 cell, columns has 2) | Component throws an `Error` whose message includes the row index `1`, the row's cell count `1`, and the column count `2` (the reference implementation's exact text is `Table: row 1 has 1 cells but there are 2 columns`) |
| table-005 | caption-hidden-by-default | `caption="Revenue"`, `showCaption` not provided or false | Caption element renders with `class="lp-sr-only"` |
| table-006 | visible-caption-option | `caption="Revenue"`, `showCaption={true}` | Caption element renders without `lp-sr-only` class and is visible on page |
| table-007 | scroll-container, table-class | Any valid input | Outermost div has `class="lp-table-scroll"`, inner table has `class="lp-table"` |
| table-008 | row-width-validation | `columns=["X", "Y", "Z"]`, `rows=[["1", "2", "3"]]` (row length matches) | No error is thrown; row renders correctly |
| table-009 | rows-prop | `columns=["Name", "Role"]`, `rows=[]` | `<tbody>` renders with zero `<tr>` elements; `<thead>` still renders two `<th scope="col">` headers; no error is thrown |
| table-010 | columns-prop, row-width-validation | `columns=[]`, `rows=[]` | `<thead>` renders a `<tr>` with zero `<th>` elements; `<tbody>` renders zero `<tr>` elements; no error is thrown |
| table-011 | tbody-rows | `columns=["A", "B"]`, `rows=[[null, "x"]]` | Both `<td>` elements render; the first is empty (`null` renders as no visible content), the second contains "x"; no error is thrown |
| table-012 | tbody-rows, columns-prop | `columns=["Name", <strong>Status</strong>]`, `rows=[["Alice", <span>Active</span>]]` | The header and cell render the ReactNode content as given (the `<strong>` and `<span>` elements appear in the DOM); no error is thrown |

| table-013 | reports-first-mismatched-row, row-width-validation | `columns=["A", "B"]`, `rows=[["1", "2"], ["3"], ["4", "5", "6"]]` | Throws an `Error` reporting row index `1` (the first bad row), not `2` |
| table-014 | row-width-validation, columns-prop | `columns=[]`, `rows=[["x"]]` | Throws an `Error` reporting row index `0`, `1` cell and `0` columns |
| table-015 | row-width-validation | `columns=["A"]`, `rows=[["1", "2"]]` (row is too long) | Throws an `Error` reporting row index `0`, `2` cells and `1` column |
## Edge Cases

- **Empty columns array**: Zero columns means every row must have zero cells. If `rows` is empty (or every row is `[]`), the table renders with no header cells and no error; if any row has cells (for example `columns=[]` with `rows=[["x"]]`), #requirements/row-width-validation throws (see #test-vectors/table-014). See Design Decisions.
- **Empty rows array**: If `rows` is an empty array, the table renders with headers but no body rows. MUST render without error.
- **Null or undefined cells**: If a cell value is `null`, `undefined`, or a falsy ReactNode, it renders as an empty cell. MUST render without error and display the cell visually empty.
- **ReactNode content in cells**: Cells accept ReactNode values (strings, numbers, React elements, fragments). MUST render without error regardless of ReactNode type.
- **Several mismatched rows**: See #requirements/reports-first-mismatched-row; only the lowest-index bad row is reported (see #test-vectors/table-013).

## Configuration

Not applicable: This component takes only required props (`caption`, `columns`, `rows`) and an optional boolean (`showCaption`). No additional configuration options are provided.

## Deep Linking

Not applicable: This component is a data presentation element used within a page and does not define its own deep linking behavior.

## Localization

Not applicable: The component itself does not emit any static strings; all text content (column headers, cell values, caption) is provided by the caller via props. Localization is the caller's responsibility.

## Accessibility Options

- **Reduce Motion**: Not applicable. This component does not animate; static layout requires no motion reduction.
- **Increase Contrast**: Not applicable. Text and background contrast is controlled by the CSS classes (`lp-table`, `lp-sr-only`) and is not a component responsibility.
- **Differentiate Without Color**: Not applicable. The component does not use color as the sole means of distinction; it relies on semantic HTML structure and cell content.

## Feature Flags

Not applicable: This component provides no feature flags or conditional behavior based on feature toggles.

## Analytics

Not applicable: This component is a static data container and does not emit events or analytics data.

## Privacy

Not applicable: The component does not collect, store, or transmit data. It renders data provided by the caller.

## Logging

Not applicable: The component does not log anything. A row-width mismatch (**row-width-validation**) throws synchronously, and the error propagates to the nearest error boundary (or aborts the render if none exists) rather than being written to a log.

## Platform Notes

- **SwiftUI**: Start with a SwiftUI `Table` (iOS 16.0+, macOS 12.0+) or a custom list-based layout using `List` and `HStack` to simulate columns. Render column headers via a custom header row view. Validate row width synchronously — during model initialization or with a `precondition`/`fatalError` before the view is built, not inside `.onAppear` or another later effect — so a misaligned row never renders, matching **row-width-validation**. Apply `.accessibilityLabel(_:)` to the table's container to expose the required caption to VoiceOver, and include each cell's column header in that cell's `accessibilityLabel` (`.accessibilityElement(children: .combine)` only merges a row into one element and does not link cells to headers), or rely on the column semantics SwiftUI `Table` already provides. When `showCaption` is true, also render the caption as a visible `Text` above the table.
- **Compose**: Use `LazyColumn` to render rows and `Row` for each row's cells, applying `Modifier.horizontalScroll(rememberScrollState())` to enable horizontal scrolling on narrow viewports. Define column widths using `Modifier.weight()` or fixed widths. Render column headers as a sticky header row at the top. Validate row width synchronously during data/model construction with a `require()` check before composition, not in a `LaunchedEffect`, so a misaligned row never composes, matching **row-width-validation**. Set `contentDescription` on the container to expose the required caption to TalkBack, and use `Modifier.semantics { }` on cells to associate them with columns. When `showCaption` is true, also render the caption as a visible `Text` above the table.
- **React/Web**: Uses native HTML `<table>`, `<thead>`, `<tbody>`, `<th>`, `<td>`, `<caption>` elements with CSS classes `lp-table`, `lp-table-scroll`, and `lp-sr-only` for styling and screen-reader-only visibility. Row width validation occurs at render time and throws an error if mismatched.
- **AppKit / UIKit**: AppKit's `NSTableView` offers native column-header support via `NSTableColumn` objects — implement `NSTableViewDataSource`/`NSTableViewDelegate` to provide column headers and row data, validating row widths in the data source's initializer and throwing or calling `precondition` on mismatch. UIKit's `UITableView` has no column-header concept, so use `UICollectionView` with a compositional layout (one section per row, a header supplementary view for column labels) instead. On both platforms, set an accessibility label on the table's container (`NSAccessibility.Element` / `UIAccessibilityElement`) to expose the required caption, and set `accessibilityLabel` on cells to associate them with their column header where needed. When `showCaption` is true, also render the caption in a visible label above the table.
- **WinUI 3**: Use the CommunityToolkit `DataGrid` (`CommunityToolkit.WinUI.UI.Controls.DataGrid`) or construct a custom table using `Grid` with `ColumnDefinition` elements for column headers and rows of `TextBlock` elements for cells. Bind column count to the grid's column definitions and validate row counts synchronously in the view model's constructor, throwing before the view binds, matching **row-width-validation**. Set `AutomationProperties.Name` on the table's container to expose the required caption to Narrator, and set `AutomationProperties.Name` on each column header to associate it with its cells. For narrow viewports, wrap the table in a `ScrollViewer` with `HorizontalScrollBarVisibility="Auto"`. When `showCaption` is true, also render the caption as a visible `TextBlock` above the table.
## Reference Implementations

| Platform | Location | Conformance |
|----------|----------|-------------|
| web | `packages/web/packages/landing/src/blocks/Table.tsx` | confirmed (1.1.2) |

## Design Decisions

**Decision**: The `caption` prop is required and always rendered; it is visually hidden via `lp-sr-only` unless the caller passes `showCaption={true}`, which defaults to `false`.
**Rationale**: The caption is the only element that identifies the data population the table represents — omitting it silently risks presenting a partial sample (e.g., three of ten runs) as complete, misleading readers. The default visual hiding preserves the caption's accessibility benefit while avoiding redundancy with surrounding prose that already states the table's purpose. A caller passes `showCaption={true}` only when the surrounding context does not already identify the table's purpose and the caption's text needs to be visible on the page.
**Approved**: pending

**Decision**: Row width validation (**row-width-validation**) occurs synchronously at render time and throws a synchronous error on mismatch, rather than returning a validation result.
**Rationale**: This fail-fast behavior prevents silent data misalignment — the kind of defect that reads as a typo in the content rather than as a bug — and makes the error obvious during development. A validation framework could instead return a validation result prop; this implementation prioritizes immediate visibility over graceful error recovery.
**Approved**: pending

**Decision**: The component uses semantic HTML (`<table>`, `<th scope="col">`, `<caption>`) to delegate accessibility responsibility to browser defaults rather than requiring custom ARIA roles.
**Rationale**: This approach reduces implementation burden and follows the practice of preferring native semantics over custom ARIA roles when a native element already provides the needed behavior, per the W3C WAI tables tutorial and the HTML `caption`/`th[scope]` specification listed in `references`.
**Approved**: pending

**Decision**: An empty `columns` array is allowed. It produces a table with no header cells, and is valid only when every row also has zero cells (an empty `rows` array satisfies this trivially); **row-width-validation** still throws if any row has a non-zero length in that case.
**Rationale**: Zero columns is a degenerate input but not inherently invalid — the same width check that guards against misaligned cells already rejects any row that doesn't match it, so no separate rule against empty `columns` is needed. Banning zero columns outright would reject legitimate callers, such as a table rendered before its columns are known, without preventing any misalignment the existing check doesn't already catch.
**Approved**: pending


**Decision**: Rows have no header cell: every cell in a row is a `<td>`, and there is no `rowHeader` option or `<th scope="row">`.
**Rationale**: The source renders every row cell as `<td>`, and the first column is data like any other. A table whose rows need their own headers is outside what this component models; adding the option later is additive, so excluding it now keeps room to change.
**Approved**: pending
## Compliance

| Check | Status | Category |
|-------|--------|----------|
| should-follow-wai-aria-authoring-practices ([adc.guideline.implementing.accessibility.accessibility](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/3d970d6a-2d71-48f3-9f84-69c1d823d6e8)) | passed | Accessibility |
| should-use-dynamic-type-throughout ([adc.guideline.implementing.accessibility.dynamic-type](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/9dae85c5-85ff-4dd1-9bc4-5e923452dba8)) | partial | Accessibility |
| must-meet-wcag-aa-contrast ([adc.guideline.implementing.accessibility.accessibility](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/3d970d6a-2d71-48f3-9f84-69c1d823d6e8)) | partial | Accessibility |
| must-make-user-facing-strings-localizable ([adc.guideline.implementing.internationalization.localization](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/57cbdb9d-4cf7-4a39-bdd8-99d28be983ca)) | passed | Internationalization |
| should-store-in-platform-resource-files ([adc.guideline.implementing.internationalization.localization](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/57cbdb9d-4cf7-4a39-bdd8-99d28be983ca)) | passed | Internationalization |
| should-separate-ui-logic-and-data ([adc.principle.separation-of-concerns](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/1357be12-5a58-4143-a570-849c114770c5)) | partial | Best Practices |
| must-unit-test-business-logic ([adc.guideline.implementing.testing.testing](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/42220186-4305-45cd-8e7d-a8d1172b6fbd)) | passed | Best Practices |
| must-support-keyboard-and-switch-control ([adc.guideline.implementing.accessibility.accessibility](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/3d970d6a-2d71-48f3-9f84-69c1d823d6e8)) | failed | Accessibility |

- should-follow-wai-aria-authoring-practices passed: the source uses native `<table>`/`<th scope="col">`/`<caption>` markup.
- must-make-user-facing-strings-localizable and should-store-in-platform-resource-files passed: every string comes from the caller via props.
- should-use-dynamic-type-throughout and must-meet-wcag-aa-contrast partial: font size and color come from the `lp-table`/`lp-sr-only` CSS classes in `blocks.css`, so they cannot be confirmed from the component source alone.
- should-separate-ui-logic-and-data partial: the row-width validation (`rows.find`/`throw`) runs inline in the render function rather than as a separate helper.
- must-support-keyboard-and-switch-control failed: the `lp-table-scroll` wrapper scrolls horizontally (`overflow-x: auto`) but the source sets no `tabindex`, `role` or accessible name on it, so a keyboard user cannot scroll a wide table (WCAG 2.1.1, axe `scrollable-region-focusable`).
- must-unit-test-business-logic passed: `packages/web/packages/landing/src/__tests__/table.test.tsx` has one passing test for each of table-001 to table-015, including the exact error text, which bad row is reported, and the empty and ReactNode cases.
## Change History

| Version | Date | Author | Summary |
|---------|------|--------|---------|
| 1.1.3 | 2027-01-01 | Mike Fullerton | Compliance cites guideline rules in place of the retired compliance checks |
| 1.1.2 | 2026-11-14 | Mike Fullerton | Downgraded unit-test-coverage to partial with per-check basis, promoted reports-first-mismatched-row to a behavioral requirement, restated the empty-columns edge case, added row-too-long, multiple-bad-row and zero-column vectors, recorded the unfocusable scroll container as a failed keyboard-navigable check, added a no-row-headers decision, corrected the SwiftUI accessibility note and reordered Platform Notes. |
| 1.1.1 | 2026-09-25 | Mike Fullerton | Added best-practices compliance rows (separation-of-concerns: partial, unit-test-coverage: passed). |
| 1.1.0 | 2026-09-22 | Mike Fullerton | Lint pass: rename requirements to subject-only kebab-case and update all citations, reformat Design Decisions into Decision/Rationale/Approved triples and add a decision for the empty-columns edge case, replace Compliance's "Not applicable" with an evaluated check table, add references for the semantic-HTML decision, fix the Logging section's log-vs-throw claim, clarify the showCaption default, rename and clarify the first-mismatched-row edge case, add test vectors table-009 through table-012, loosen the row-width error-message vector to assert index and counts rather than exact text, correct invented/wrong Platform Notes APIs and add caption handling per platform, make Compose/SwiftUI validation synchronous and explicit, add tags and a related link to data-table |
| 1.0.0 | 2026-09-22 | Mike Fullerton | Initial creation |
