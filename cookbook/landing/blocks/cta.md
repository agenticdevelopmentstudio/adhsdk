---
id: f98e53f7-ac16-48b0-afa5-544d05bf3f70
title: "Call-to-Action Group"
type: ingredient
version: 1.1.3
status: review
language: en
created: 2026-09-22
modified: 2027-01-01
author: Mike Fullerton
copyright: 2026 Mike Fullerton
license: MIT
summary: "Container for call-to-action button groups, typically positioned below hero or closer section taglines."
platforms:
  - typescript
  - web
tags:
  - container
  - layout
  - cta
  - landing
depends-on: []
related:
  - fae23662-e69b-4472-9c7d-049feadf1211
  - 688cd8dc-2927-4a8a-9931-807fe283ed01
references: []
approved-by: ""
approved-date: ""
---

# Call-to-Action Group

## Overview

The Cta component is a layout container for grouping call-to-action buttons. It wraps button or link children in a semantic div element and applies consistent spacing and alignment through CSS class styling. Typically positioned below a Hero or Closer component's tagline to group primary and secondary actions.

## Behavioral Requirements

- **renders-children**: Component MUST render all ReactNode children, in order.
- **container-class**: Component MUST apply the `lp-cta` CSS class to its container div.
- **children-untouched**: Component MUST NOT modify or filter props passed to children; all children render with their original props intact.
- **wrapping-centered-row**: Component MUST lay its children out as a horizontal row that wraps onto additional rows when they exceed the available width and centers the children on each row; it MUST NOT switch to a vertical axis at any width (see Appearance, **Layout**, for the exact values).
## Appearance

- **Container element**: `div` with class `lp-cta`
- **Layout**: Horizontal flex row (`display: flex`); children wrap onto additional rows via `flex-wrap: wrap` when they exceed the available width; `justify-content: center` centers the children on each row; `gap: 0.75rem` (~12px, assuming a 16px root) separates children. The axis never switches to vertical — there is no breakpoint that stacks children.
- **Background**: Transparent (no background declared on `.lp-cta`)
- **Padding**: None (`.lp-cta` declares no padding or margin)
- **Border**: None (container only)
- **Shadow**: None (container only)

## States

Not applicable: This component is a static container with no interactive or visual states.

## Accessibility

- **Role**: Generic container (implicit `div` role)
- **Semantics**: The `lp-cta` class does not alter semantic meaning; children determine accessibility tree structure
- **Keyboard navigation**: Not applicable; container is not interactive; keyboard navigation depends on child elements (buttons, links)
- **Screen reader**: Children are exposed directly in the accessibility tree with their own labels and roles
- **Grouping semantics**: `Cta` adds no `role="group"` or `aria-label` of its own — see Design Decisions.

## Conformance Test Vectors

| ID | Requirements | Input | Expected |
|----|-------------|-------|----------|
| cta-001 | renders-children | Children: `<button>Sign Up</button>` | Output contains `<button>Sign Up</button>` |
| cta-002 | renders-children | Children: multiple buttons, links | All children rendered in order |
| cta-003 | renders-children | Children: null, undefined, or none provided | Renders `<div class="lp-cta"></div>` with no visible width or height, since `.lp-cta` has no padding or margin and `gap` produces no space with zero or one child |
| cta-004 | container-class | Any children | The rendered element's `class` attribute is exactly `lp-cta` |
| cta-005 | children-untouched | Button child with `onClick` handler | Child onClick handler fires on click |
| cta-007 | children-untouched | Button child with `aria-label`, `data-testid`, and `className` props | All three props reach the rendered child unchanged: `aria-label` and `data-testid` are present, and the child's own `className` is retained |
| cta-008 | wrapping-centered-row | Any children, with the package stylesheet applied | Computed style of the container has `display: flex`, `flex-wrap: wrap`, `justify-content: center` and a row `flex-direction` (`row`, the default), and children that exceed the container width wrap onto a second row |
## Edge Cases

- **Empty children**: Component renders an empty `<div className="lp-cta"></div>` without error. The empty container has no visible size, because the container declares no padding or margin (see Appearance, **Layout**). See **renders-children** and test vector cta-003.
- **Null or undefined children**: Renders the same empty container (React renders nothing for null/undefined); see test vector cta-003.
- **Multiple children**: All children are rendered in document order within the container.
- **Fragment children**: React.Fragment children are unwrapped; their children render in the container.
- **Text node children**: Plain text or string children render as text nodes within the container.
- **Deeply nested children**: Component does not traverse or modify nested component trees.

## Configuration

Not applicable: Component accepts only the standard `children` prop; no configuration options exist.

## Deep Linking

Not applicable: This component is a layout container without route or navigation semantics.

## Localization

Not applicable: The component renders no user-facing text and requires no localization.

## Accessibility Options

Not applicable: The component does not respond to platform accessibility display options; accessibility behavior is determined by child elements.

## Feature Flags

Not applicable: No feature flag controls this component's behavior.

## Analytics

Not applicable: The component is a container without user interaction. Child elements (buttons, links) trigger their own analytics events.

## Privacy

Not applicable: This component collects and stores no data.

## Logging

Not applicable: No diagnostic logging is implemented for this container component.

## Platform Notes

- **React/Web**: `packages/web/packages/landing/src/blocks/Cta.tsx` — a simple functional component accepting `children: ReactNode` prop; styling applied via `className="lp-cta"`. The layout values are given once, in Appearance (**Layout**).
- **SwiftUI**: Implement as a horizontal flow: children laid out left-to-right with ~12pt spacing (matching `gap: 0.75rem`), wrapping onto a new row and centering each row's children when they exceed the available width. A plain `HStack` does not wrap; use a `Layout`-conforming flow container (iOS 16+ / macOS 13+) instead, and never fall back to a `VStack` for narrow widths.
- **Compose**: Implement using `androidx.compose.foundation.layout.FlowRow` with `horizontalArrangement = Arrangement.spacedBy(12.dp, Alignment.CenterHorizontally)` (or equivalent) to reproduce `gap: 0.75rem` and `justify-content: center`; children wrap onto additional rows automatically. Do not use a plain `Row` or `Column`.
- **AppKit / UIKit**: Always use a flow container, never a plain `NSStackView` / `UIStackView`, which does not wrap. For example, use a small custom flow view, or `UICollectionView` with a compositional flow layout, keeping ~12pt spacing and centered alignment so children wrap onto additional rows.
- **WinUI 3**: Implement as an `ItemsRepeater` with a horizontal `Microsoft.UI.Xaml.Controls.FlowLayout`, setting `MinItemSpacing` / `MinRowSpacing` to match `gap: 0.75rem` (~12px) and `HorizontalAlignment="Center"`, so buttons wrap onto additional rows instead of clipping. A plain `StackPanel` does not wrap and must not be used.

## Reference Implementations

| Platform | Location | Conformance |
|----------|----------|-------------|
| web | `packages/web/packages/landing/src/blocks/Cta.tsx` | confirmed (1.1.2) |

## Design Decisions

**Decision**: Use a generic `div` rather than a `<nav>` or `<section>` element for the container.
**Rationale**: Preserves flexibility for the parent component (Hero, Closer) to determine the semantic context in which the CTA group appears, rather than imposing landmark semantics that may not fit every placement.
**Approved**: pending

**Decision**: The container does not accept a `className` prop and always renders exactly `className="lp-cta"`; consumers cannot merge in their own classes.
**Rationale**: `Cta` (`packages/web/packages/landing/src/blocks/Cta.tsx`) only accepts a `children` prop; there is no `className` merging in the source, matching the component's minimal, styling-owned-by-the-block design.
**Approved**: pending

**Decision**: Grouping semantics for the CTA row (for example `role="group"` with `aria-label`) are left to the parent (`Hero`, `Closer`), not applied by `Cta` itself.
**Rationale**: `Cta` renders a plain `div` with no `role` or `aria-*` attributes; the parent knows the label appropriate to its own tagline and is best positioned to add grouping semantics if one is needed.
**Approved**: pending

## Compliance

| Check | Status | Category |
|-------|--------|----------|
| should-follow-wai-aria-authoring-practices ([adc.guideline.implementing.accessibility.accessibility](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/3d970d6a-2d71-48f3-9f84-69c1d823d6e8)) | passed | Accessibility |
| should-separate-ui-logic-and-data ([adc.principle.separation-of-concerns](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/1357be12-5a58-4143-a570-849c114770c5)) | passed | Best Practices |
| must-unit-test-business-logic ([adc.guideline.implementing.testing.testing](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/42220186-4305-45cd-8e7d-a8d1172b6fbd)) | partial | Best Practices |

The status rests on the source rendering a plain `div` with a single static class (`lp-cta`) and no ARIA roles, states, or properties of its own — nothing for `Cta` to get wrong, and nothing that conflicts with the roles its children (buttons, links) supply. `should-separate-ui-logic-and-data` passes because `Cta.tsx` is pure presentation over its `children` prop with no business logic; `must-unit-test-business-logic` is partial because `Cta.test.tsx` covers cta-001 to cta-005 and cta-007 and the computed-style half of cta-008, but the half of cta-008 where children wider than the container wrap onto a second row is skipped: jsdom does no layout.

## Change History

| Version | Date | Author | Summary |
|---------|------|--------|---------|
| 1.0.0 | 2026-09-22 | Claude Haiku 4.5 | Initial creation from web source (generated by Claude Haiku 4.5) |
| 1.1.0 | 2026-09-22 | Mike Fullerton | Lint pass: state concrete `.lp-cta` layout values (flex, wrap, gap, center) across Appearance and Platform Notes; fix AppKit/UIKit to compose stack views instead of subclassing; fix WinUI 3 to a wrapping `FlowLayout`; pick Compose's `FlowRow` and SwiftUI's `Layout` protocol for wrapping fidelity; rename requirements to subject-only kebab-case everywhere they're cited; reformat Design Decisions to the three-line form and add two new decisions (className restriction, grouping semantics); replace Compliance with a real linked check; add Hero/Closer to `related`; broaden tags; retitle to "Call-to-Action Group"; add test vectors for empty children and prop passthrough |
| 1.1.1 | 2026-09-25 | Mike Fullerton | Added best-practices compliance rows (separation-of-concerns: passed, unit-test-coverage: partial). |
| 1.1.2 | 2026-11-14 | Mike Fullerton | Lint pass: added the wrapping-centered-row requirement and a computed-style vector, trimmed renders-children, stated the layout values only in Appearance, required a flow container on AppKit and UIKit, expressed cta-004 as the class attribute, and merged cta-003 and cta-006. |
| 1.1.3 | 2027-01-01 | Mike Fullerton | Compliance cites guideline rules in place of the retired compliance checks |
