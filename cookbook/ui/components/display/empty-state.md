---
id: e86eb195-1ec2-4b12-8a24-79f8c03f65ce
title: "Empty State"
type: ingredient
version: 1.2.1
status: review
language: en
created: 2026-09-22
modified: 2027-01-01
author: Mike Fullerton
copyright: 2026 Mike Fullerton
license: MIT
summary: "A standardized placeholder component displaying centered content with an optional icon, title, description, and action."
platforms:
  - typescript
  - web
tags:
  - placeholder
  - empty-state
  - ui-component
depends-on: []
related: []
references: []
approved-by: ""
approved-date: ""
---

# Empty State

## Overview

The Empty State component renders a standardized "nothing here yet" placeholder — a centered container with a dashed border that displays a title, optional description, optional icon, and optional action. It provides a consistent treatment across panes and views where content is absent, replacing ad-hoc border-dashed boxes with a single blessed component.

## Behavioral Requirements

- **title**: Component MUST render the required `title` prop in a centered layout, and MUST declare `title` as a required, non-optional prop, rejecting a missing value at the type level rather than leaving the runtime behavior undefined.
- **dashed-border**: Component MUST display a dashed border around the container.
- **optional-icon**: Component MUST render the `icon` prop when provided, positioned above the title, and MUST NOT render the icon wrapper when `icon` is absent.
- **icon-size**: When `icon` is an SVG element, the icon wrapper MUST constrain it to 24×24px (6×6 units). Other node types (such as an `<img>`) are not sized by the wrapper.
- **optional-description**: Component MUST render the `description` prop when provided, positioned below the title, and MUST NOT render the description wrapper when `description` is absent.
- **optional-action**: Component MUST render the `action` prop when provided, positioned below the description, and MUST NOT render the action wrapper when `action` is absent.
- **classname**: Component MUST accept and apply a `className` prop for custom styling via class composition.
- **centered-content**: Component MUST center all content both horizontally and vertically within the container.
- **minimum-height**: Component MUST enforce a minimum height of 160 pixels.

### Waiting states: what the copy says

These rules govern the words a caller passes, not the component's drawing. A waiting state is an empty state shown because data has not arrived yet (a site with nothing pushed to it, a feature that is not turned on, a list nobody has added to).

- **say-what-is-missing**: An empty state for missing data MUST say what is missing in the reader's words, named for what the reader sees or will see ("Page text", "Links", "Attached file"), not for how it is stored.
- **say-how-to-supply-it**: When the reader can supply what is missing, the empty state MUST say how, in its `description` or `action`: the command to run (copyable), the place to go, or the button to press. When someone else supplies it, it MUST say who ("An admin turns Sites on in Ecosystems") and, where the reader can reach that place, link to it.
- **audience-aware-copy**: A waiting state MUST be written for its audience. A reader who cannot supply the data MUST NOT be shown instructions for supplying it: a visitor to a page with nothing published sees one line ("Nothing has been published here yet"), and a part with no data is not drawn.
- **no-internal-names**: An empty state MUST NOT print an internal type name, schema key, element type, enum value, id or code path (e.g. `heroText`, `site_data`, `LinkListElement`). Where a technical value is what the reader needs (a slug in a command), it appears inside the copyable command, not as the label.
- **empty-in-place**: Once some of a view's data has arrived, each part still empty MUST show its own waiting state in its place, not one banner for the whole view.
- **error-retry**: An empty state shown for a failed read MUST say what could not be loaded and offer "Try again"; one shown because the thing is gone MUST offer the way back (e.g. "Back to Sites").
## Appearance

- **Container**: Flex column layout, items centered on both axes, dashed border, rounded corners
- **Padding**: 24px
- **Border**: Dashed, 1px width, color token `apt-border`
- **Border dash pattern**: Web uses the browser's CSS `dashed` style; native ports draw 4 on, 4 off
- **Border radius**: 8px
- **Minimum height**: 160px
- **Gap between elements**: 8px
- **Icon size**: 24×24px
- **Icon color**: `apt-text-dim`
- **Title font**: 14px (0.875rem), color `apt-text-muted`
- **Description font**: 12px (0.75rem), color `apt-text-dim`, max width 65ch
- **Action margin**: 4px top

## States

Not applicable: Component is a static presentation container with no interactive states.

## Accessibility

- **Role**: The container is a plain `div` with no ARIA landmark or region role; it carries no implicit semantics of its own.
- **Content responsibility**: The `title`, `description`, and `action` are provided as ReactNode by the consumer; component does not wrap them with semantic markup.
- **Icon visual only**: The icon wrapper carries no `aria-hidden` or label. Hiding a decorative icon from screen readers (for example `aria-hidden="true"` on the SVG) is the consumer's job.

## Conformance Test Vectors

| ID | Requirements | Input | Expected |
|----|-------------|-------|----------|
| empty-state-001 | title | `title="No items"` | Title text "No items" appears centered in container |
| empty-state-002 | dashed-border | Default props | Container has visible dashed border |
| empty-state-003 | minimum-height | Default props | Container height is at least 160px |
| empty-state-004 | optional-icon, icon-size | `icon={<svg />}` | Icon is rendered above title and its wrapper constrains the SVG to 24×24px |
| empty-state-005 | optional-description | `description="Try adding an item"` | Description text appears below title |
| empty-state-006 | optional-action | `action={<Button>Create</Button>}` | Action button appears below description |
| empty-state-007 | classname | `className="bg-red-100"` | Custom class is applied to container |
| empty-state-008 | centered-content | `title="Centered"` rendered inside a container constrained to 320px width | Title text is centered horizontally and vertically within the 320px-wide container |
| empty-state-009 | optional-icon, optional-description, optional-action | `title`, no other props | Only title is rendered; description, action, and icon wrappers are absent |
| empty-state-010 | title | Omit the `title` prop entirely | TypeScript compiler rejects the call with a type error (`title` is a required, non-optional prop) |
| empty-state-011 | optional-icon, optional-description | `icon={0}`, `description={0}` | A stray "0" is rendered for each, because the slots are truthiness-checked; `""` renders no wrapper |
| empty-state-012 | say-what-is-missing, no-internal-names | A site with no data, viewed by its manager | The state names "Page text", "Links" and "Attached file"; no schema key or element type name appears |
| empty-state-013 | say-how-to-supply-it | The same, for a reader who can push data | The description holds a copyable command naming the ecosystem, slug and key |
| empty-state-014 | audience-aware-copy | The same site, viewed by a visitor | One line, "Nothing has been published here yet"; no command; parts with no data are not drawn |
| empty-state-015 | empty-in-place | Some parts have data, one does not | The empty part shows its own waiting state in its place; the others render normally |
| empty-state-016 | error-retry | A read fails; separately, the record is gone | "Try again" is offered; separately, the way back is offered |
## Edge Cases

- **Null or empty title**: `title` is a required, non-optional prop (see **title**); omitting it is a compile-time TypeScript error, so the component never receives a null or undefined title at runtime. A caller passing an empty string or empty fragment renders an empty but valid title area; layout is unaffected.
- **Very long title text**: Component renders title with `text-center` and no truncation constraint; the title wraps at whitespace within the container's width, and an unbroken string longer than the container can overflow because no `break-words` is applied.
- **Long description text**: Description has `max-w-prose` constraint; text wrapping is handled by the prose width, preventing excessive line length.
- **No icon provided**: Icon div is not rendered (conditional render); layout remains centered.
- **All optional props omitted**: Component renders only title and border container, maintaining 160px minimum height.
- **Falsy slot values**: `icon`, `description` and `action` are truthiness-checked, not null-checked. Passing `0` renders a stray "0" (React renders the number), and passing `""` renders nothing and no wrapper.
- **Block-level content**: The title and description are wrapped in `<p>` elements, so passing a block element (`<div>`, `<ul>`) as either produces invalid HTML nesting. Consumers SHOULD pass inline content.
## Configuration

| Option | Type | Default | Description |
|--------|------|---------|-------------|
| `title` | ReactNode | (required) | Primary text content displayed in the container |
| `description` | ReactNode | undefined | Optional secondary text displayed below title |
| `action` | ReactNode | undefined | Optional action element (e.g., button) displayed below description |
| `icon` | ReactNode | undefined | Optional icon element displayed above title |
| `className` | string | undefined | Optional CSS class(es) merged with base styles via class composition |

## Deep Linking

Not applicable: Component is a presentational element without route or deep-link semantics. Deep linking is managed by the parent route or view that contains the Empty State.

## Localization

Not applicable: Component does not manage string content; all text is provided by the consumer as props. Localization is the responsibility of the calling code.

## Accessibility Options

- **Reduce Motion**: Not applicable; component is static and has no animations.
- **Increase Contrast**: Component uses design tokens (`apt-border`, `apt-text-muted`, `apt-text-dim`) that are defined at the design system level; contrast adherence is delegated to the token definitions.
- **Differentiate Without Color**: Component relies on design tokens; differentiation without color is the responsibility of the design system and the consuming code providing meaningful text content.

## Feature Flags

Not applicable: Component has no conditional behavior requiring feature flags.

## Analytics

Not applicable: Component does not emit analytics events. Consuming recipes that want to track empty-state visibility or action clicks should emit their own `empty_state.viewed` and `empty_state.action_clicked` events; the component itself has no instrumentation.

## Privacy

- **Data collected**: None — component is a presentational wrapper with no data collection or transmission.
- **Storage**: Not applicable.
- **Transmission**: Not applicable.
- **Retention**: Not applicable.

## Logging

Not applicable: Component performs no operations requiring debug or error logging.

## Platform Notes

- **React/Web**: Implemented as a stateless functional component. Uses Tailwind CSS for styling via the `cn` utility (class-name composition): `rounded-lg border border-dashed border-apt-border p-6` for the container, `text-sm text-apt-text-muted` for the title, `max-w-prose text-xs text-apt-text-dim` for the description, `[&_svg]:size-6` for the icon, and `mt-1` for the action wrapper.
- **SwiftUI**: Map to a `VStack` with `alignment: .center`. A `Divider` cannot render a dashed stroke, so draw the border with `.overlay(RoundedRectangle(cornerRadius: 8).strokeBorder(style: StrokeStyle(lineWidth: 1, dash: [4, 4])))` and `.frame(minHeight: 160)`. Map `apt-border` to `Color(.separator)` (iOS) or `Color(nsColor: .separatorColor)` (macOS), `apt-text-muted` to `Color(.secondaryLabel)` or `Color(nsColor: .secondaryLabelColor)`, and `apt-text-dim` to `Color(.tertiaryLabel)` or `Color(nsColor: .tertiaryLabelColor)`. Padding: 24pt. Icon size: 24×24pt.
- **Compose**: Map to a `Column` with `verticalArrangement = Arrangement.Center` and `horizontalAlignment = Alignment.CenterHorizontally`. Draw the dashed border with `Modifier.drawBehind` calling `drawRoundRect(style = Stroke(width, pathEffect = PathEffect.dashPathEffect(floatArrayOf(4f, 4f))))` inside its `DrawScope`. Map `apt-border` to `MaterialTheme.colorScheme.outlineVariant`, `apt-text-muted` to `MaterialTheme.colorScheme.onSurfaceVariant`, and `apt-text-dim` to the same `onSurfaceVariant` at reduced alpha. Minimum height: 160dp, padding: 24dp. Icon size: 24×24dp.
- **AppKit / UIKit**: Map to `NSStackView` (macOS) or `UIStackView` (iOS) with vertical axis, center alignment, and center distribution. Render dashed border using `CAShapeLayer` with a dash pattern. Map `apt-border` to `.separator`, `apt-text-muted` to `.secondaryLabelColor` / `.secondaryLabel`, and `apt-text-dim` to `.tertiaryLabelColor` / `.tertiaryLabel`. Minimum height: 160pt, padding: 24pt. Icon size: 24×24pt.
- **WinUI 3**: A `Border` has no `StrokeDashArray`, so use a `Grid` that layers a `Rectangle` (with `StrokeDashArray="4,4"`, `RadiusX="8"`, `RadiusY="8"`) behind a `StackPanel` with `Orientation="Vertical"`, `HorizontalAlignment="Center"`, and `VerticalAlignment="Center"`. Map `apt-border` to `{ThemeResource ControlStrokeColorDefaultBrush}`, `apt-text-muted` to `{ThemeResource TextFillColorSecondaryBrush}`, and `apt-text-dim` to `{ThemeResource TextFillColorTertiaryBrush}`. Set `MinHeight="160"`, padding: 24. Icon size: 24×24.

## Reference Implementations

| Platform | Location | Conformance |
|----------|----------|-------------|
| web | `packages/web/packages/ui/src/components/empty-state.tsx` | confirmed (1.1.2) |

## Design Decisions

**Decision**: Use a dashed border as the visual marker for an empty or transitional state.
**Rationale**: This treatment replaces ad-hoc `border-dashed` utility classes scattered across the application, so every empty state signals absence of content the same way.
**Approved**: pending

**Decision**: Position the optional icon above the title rather than requiring it.
**Rationale**: Allows a visual cue (e.g., an empty folder icon) without forcing its inclusion, supporting everything from a minimal title-only state to a rich icon + title + description + action state.
**Approved**: pending

**Decision**: Fix the minimum height at 160px.
**Rationale**: Ensures the placeholder is substantial enough to be noticeable even when the title is brief; padding and gap values are tuned to this minimum.
**Approved**: pending

**Decision**: Accept `action` as an unconstrained `ReactNode` rather than a typed button/link.
**Rationale**: Lets consumers provide buttons, links, or other interactive elements appropriate to their context without the component dictating semantics.
**Approved**: pending

**Decision**: Delegate all color values to design tokens (`apt-border`, `apt-text-muted`, `apt-text-dim`) instead of hard-coded values.
**Rationale**: Keeps the component consistent with the design system and lets it follow theme switching automatically.
**Approved**: pending

**Decision**: Waiting states say what is missing in the reader's words and how to supply it, and never print an internal type name.
**Rationale**: Empty Sites pages printed schema keys and element types that meant nothing to their readers and gave no way forward; an empty state is often the first thing someone sees in a new feature, so it has to name the next step (the adh-sites-ui redesign, 2026-12-03).
**Approved**: yes
## Compliance

| Check | Status | Category |
|-------|--------|----------|
| must-meet-wcag-aa-contrast ([adc.guideline.implementing.accessibility.accessibility](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/3d970d6a-2d71-48f3-9f84-69c1d823d6e8)) | partial | Accessibility |
| should-use-dynamic-type-throughout ([adc.guideline.implementing.accessibility.dynamic-type](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/9dae85c5-85ff-4dd1-9bc4-5e923452dba8)) | passed | Accessibility |
| should-follow-wai-aria-authoring-practices ([adc.guideline.implementing.accessibility.accessibility](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/3d970d6a-2d71-48f3-9f84-69c1d823d6e8)) | partial | Accessibility |
| should-store-in-platform-resource-files ([adc.guideline.implementing.internationalization.localization](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/57cbdb9d-4cf7-4a39-bdd8-99d28be983ca)) | passed | Internationalization |
| must-make-user-facing-strings-localizable ([adc.guideline.implementing.internationalization.localization](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/57cbdb9d-4cf7-4a39-bdd8-99d28be983ca)) | passed | Internationalization |
| must-support-full-unicode ([adc.guideline.implementing.internationalization.localization](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/57cbdb9d-4cf7-4a39-bdd8-99d28be983ca)) | passed | Internationalization |
| must-tolerate-text-expansion ([adc.guideline.implementing.internationalization.localization](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/57cbdb9d-4cf7-4a39-bdd8-99d28be983ca)) | passed | Internationalization |
| must-support-rtl-languages ([adc.guideline.implementing.internationalization.rtl-support](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/4cb7c242-3ade-4d59-9c74-67c1d5f9c107)) | passed | Internationalization |
| should-separate-ui-logic-and-data ([adc.principle.separation-of-concerns](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/1357be12-5a58-4143-a570-849c114770c5)) | passed | Best Practices |
| must-unit-test-business-logic ([adc.guideline.implementing.testing.testing](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/42220186-4305-45cd-8e7d-a8d1172b6fbd)) | passed | Best Practices |

These statuses rest on the source's rem-based Tailwind font utilities (`text-sm`/`text-xs`) and design-token-delegated colors (`apt-border`, `apt-text-muted`, `apt-text-dim`) whose actual contrast the component cannot itself attest to, its plain `div`/`p` markup with no explicit ARIA roles beyond what a consumer supplies, and its title/description/action content being entirely consumer-supplied `ReactNode` rather than strings hardcoded in the component. `should-separate-ui-logic-and-data` is `passed` because the component is pure presentation over props with no business logic; `must-unit-test-business-logic` is `passed` because `packages/web/packages/ui/src/__tests__/emptyState.test.tsx` renders `EmptyState` directly and asserts its title/description/action/icon rendering.

## Change History

| Version | Date | Author | Summary |
|---------|------|--------|---------|
| 1.2.1 | 2027-01-01 | Mike Fullerton | Compliance cites guideline rules in place of the retired compliance checks |
| 1.2.0 | 2026-12-03 | Mike Fullerton | Waiting states: say what is missing in the reader's words and how to supply it, written for the audience, empty parts in place, Try again or the way back on errors; never an internal type name |
| 1.1.2 | 2026-11-14 | Mike Fullerton | Merged the title requirements, narrowed icon-size to SVG icons, documented falsy-slot, block-content and long-title behavior, made the icon-hiding responsibility explicit, and fixed Appearance, platform notes and compliance path. |
| 1.1.1 | 2026-09-25 | Mike Fullerton | Added best-practices compliance rows (separation-of-concerns: passed, unit-test-coverage: passed). |
| 1.1.0 | 2026-09-22 | Mike Fullerton | Lint pass: renamed requirements to subject-only names and reworded the optional-icon/description/action requirements as explicit MUST render-when-provided/MUST NOT render-when-absent; added non-optional-title and icon-size requirements with matching test vectors and gave vector 008 a concrete container width; rewrote Appearance in exact pixel/token values, leaving Tailwind class names in the React/Web platform note; marked Analytics not applicable and moved the event names to consumer guidance; reformatted Design Decisions into Decision/Rationale/Approved entries; relinked and re-scored the Compliance table against the compliance catalog; clarified the container's accessibility role as having no landmark; fixed the SwiftUI Divider and WinUI Border dashed-border APIs and named the native color mappings for `apt-border`/`apt-text-muted`/`apt-text-dim` across SwiftUI, Compose, AppKit/UIKit, and WinUI 3; renamed the Swift/iOS and Kotlin/Android platform-note labels to SwiftUI and Compose and removed the React-hooks-optional noise; unquoted the `modified` frontmatter field |
| 1.0.0 | 2026-09-22 | Mike Fullerton | Initial creation from web source |
