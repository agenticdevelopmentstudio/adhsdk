---
id: 89a912f3-f0a0-4896-ba06-a386407ecb15
title: "Divider"
type: ingredient
version: 1.1.3
status: review
language: en
created: 2026-09-22
modified: 2027-01-01
author: Mike Fullerton
copyright: 2026 Mike Fullerton
license: MIT
summary: "A semantic horizontal line that visually separates content sections."
platforms:
  - typescript
  - web
tags:
  - divider
  - separator
  - layout
depends-on: []
related: []
references: []
approved-by: ""
approved-date: ""
---

# Divider

## Overview

A divider is a horizontal line element that provides visual separation between distinct sections of content. It renders as a semantic `<hr>` element on the web and MAY accept an optional CSS class for custom styling or visual variants.

## Behavioral Requirements

- **hr-element**: The component MUST render as an HTML `<hr>` element.
- **base-class**: The component MUST apply the class `{{app_prefix}}-divider` to the rendered element.
- **extra-class-name**: The component SHOULD accept an optional `className` prop that is appended to the base class.
- **implicit-separator-role**: The component MUST NOT set an explicit `role` attribute; it relies on the implicit `separator` role of `<hr>`.
- **filter-empty-classes**: The component MUST drop falsy `className` values before joining the class names.

## Appearance

- **Border**: A single horizontal line rendered via `border-top: 1px solid`, using the `--{{app_prefix}}-border-subtle` color token; the other border sides are reset with `border: 0`.
- **Height**: A 1px/1pt hairline — the element carries no intrinsic height beyond the `border-top` line.
- **Margin**: 0.5rem vertical margin (top and bottom), 0 horizontal; the line spans the full width of its container.
- **Background**: None (the line is drawn via `border-top`, not a filled background).
- **Corner radius**: Not applicable; element is a line.
- **Shadow**: None.
- **Min/Max size**: No constraints enforced by the component; the line always spans the full width of its container.

## States

| State | Appearance change |
|-------|------------------|
| Default | Horizontal line with styling from the `{{app_prefix}}-divider` class |

Not applicable: Divider is a static, non-interactive element with no pressed, disabled, focused, or loading states.

## Accessibility

- **Role**: `separator` — the implicit ARIA role of the HTML `<hr>` element; the component adds no explicit `role` attribute.
- **Label requirements**: Not applicable; the `<hr>` element is a semantic separator and requires no additional label or aria-label.
- **Keyboard interaction**: Not applicable; divider is not interactive.
- **Screen reader**: The semantic `<hr>` element is exposed to assistive technology with the `separator` role and is announced as a separator or thematic break.
- **Native platforms**: SwiftUI's `Divider()` and Compose's `HorizontalDivider()` render as non-interactive, decorative elements and are excluded from the accessibility tree by the platform framework's default; AppKit's `NSBox(.separator)` and a UIKit hairline view behave the same way. This matches the non-interactive separator semantics on the web.

## Conformance Test Vectors

| ID | Requirements | Input | Expected |
|----|-------------|-------|----------|
| divider-001 | hr-element | No props | Rendered element is `<hr>` |
| divider-002 | base-class | No props | Element has class `{{app_prefix}}-divider` |
| divider-003 | extra-class-name | `className="custom-style"` | Element has classes `{{app_prefix}}-divider custom-style` |
| divider-004 | filter-empty-classes | `className={undefined}` or `className=""` | Element has only `{{app_prefix}}-divider`, no empty values in class list |
| divider-005 | filter-empty-classes | `className="   "` (whitespace only) | The parsed class token list is exactly `{{app_prefix}}-divider` (see the Whitespace-only edge case) |
| divider-006 | implicit-separator-role | No props | Rendered element exposes the implicit ARIA role `separator` |

## Edge Cases

- **Null or undefined className**: Component MUST filter out falsy values; the rendered element receives only `{{app_prefix}}-divider`.
- **Empty string className**: Component MUST filter out empty strings; the rendered element receives only `{{app_prefix}}-divider`.
- **Whitespace-only className**: A string containing only whitespace (e.g. `"   "`) is truthy, so filtering does not remove it. The raw attribute text is not specified; conformance is judged on the parsed class token list, which contributes no additional token and stays `{{app_prefix}}-divider` only.
- **Multiple class names in className prop**: Every token in the string is added to the class list as the caller provided it (whitespace handling follows the Whitespace-only case above).
- **No props provided**: Component MUST render with only the `{{app_prefix}}-divider` class.

## Configuration

| Option | Type | Default | Description |
|--------|------|---------|-------------|
| className | string | undefined | Optional class appended to the base `{{app_prefix}}-divider` class. |

This is Divider's single configuration option.

## Deep Linking

Not applicable: Divider is a layout component with no associated deep linking behavior.

## Localization

Not applicable: Divider is a presentational element with no user-facing text.

## Accessibility Options

| Option | Behavior |
|--------|----------|
| Reduce Motion | Not applicable; divider has no motion or animation. |
| Increase Contrast | The divider's line color comes from a themable separator-color token rather than a fixed value (see **Appearance**), not from the component itself; on native platforms this SHOULD map to a system separator color (e.g. `NSColor.separatorColor`, `UIColor.separator`, `DividerStrokeColorDefaultBrush`) that already adapts automatically when Increase Contrast is enabled. |
| Differentiate Without Color | Not applicable; divider is rendered as a line, not dependent on color alone. |

## Feature Flags

Not applicable: Divider has no feature flags.

## Analytics

Not applicable: Divider is a non-interactive presentational element; no user events to track.

## Privacy

Not applicable: Divider neither collects nor transmits data.

## Logging

Not applicable: Divider requires no diagnostic logging.

## Platform Notes

- **React/Web**: Render as `<hr className={cls} />` where `cls` combines `{{app_prefix}}-divider` with any additional classes via `[base, className].filter(Boolean).join(' ')`; the border, height, and margin come from the `{{app_prefix}}-divider` CSS class.
- **SwiftUI**: Render using the native `Divider()` view, which draws a 1pt separator line in the system separator color and adapts automatically to Dark Mode and Increase Contrast. Use `.frame(height:)` only when a non-default thickness is required.
- **Compose**: Render using the Material 3 `HorizontalDivider()` composable (the older `Divider()` composable is deprecated in Material 3), which draws a horizontal separator line using the current `Material` color scheme's divider/outline color. Apply padding or modifier chains for custom spacing.
- **AppKit / UIKit**: On AppKit, render an `NSBox` with `boxType = .separator`, which draws the native hairline separator in the system separator color. On UIKit, render a hairline `UIView` with `backgroundColor = .separator`, sized to 1pt height via a `heightAnchor` constraint and constrained to span the container horizontally.
- **WinUI 3**: Render a `Rectangle` (or `Border`) with `Height="1"` and `Fill="{ThemeResource DividerStrokeColorDefaultBrush}"`, stretched to span the content width via `HorizontalAlignment="Stretch"` (or `Grid.ColumnSpan` when placed in a multi-column `Grid`); apply vertical spacing via the element's `Margin`.

## Reference Implementations

| Platform | Location | Conformance |
|----------|----------|-------------|
| web | `packages/web/packages/controls/src/user-settings/components/Divider.tsx` | confirmed (1.1.2) |

## Design Decisions

**Decision**: Render a semantic `<hr>` element and delegate all visual styling to CSS classes, rather than a styled `<div>`.
**Rationale**: The `<hr>` element is recognized as a separator by assistive technologies, and delegating styling to the `{{app_prefix}}-divider` class plus an optional `className` prop keeps the component minimal while allowing flexible styling.
**Approved**: pending

## Compliance

| Check | Status | Category |
|-------|--------|----------|
| should-follow-wai-aria-authoring-practices ([adc.guideline.implementing.accessibility.accessibility](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/3d970d6a-2d71-48f3-9f84-69c1d823d6e8)) | passed | Accessibility |
| should-separate-ui-logic-and-data ([adc.principle.separation-of-concerns](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/1357be12-5a58-4143-a570-849c114770c5)) | passed | Best Practices |
| must-unit-test-business-logic ([adc.guideline.implementing.testing.testing](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/42220186-4305-45cd-8e7d-a8d1172b6fbd)) | passed | Best Practices |

The `passed` status of should-follow-wai-aria-authoring-practices rests on the component rendering a bare `<hr>` element with no added ARIA overrides, which the browser maps to the correct implicit `separator` role. `should-separate-ui-logic-and-data` passes because `Divider.tsx` renders a bare `<hr>` with no logic of any kind; `must-unit-test-business-logic` passes because `Divider.test.tsx` covers all six conformance vectors (divider-001 to divider-006) against `Divider.tsx`.

## Change History

| Version | Date | Author | Summary |
|---------|------|--------|---------|
| 1.1.3 | 2027-01-01 | Mike Fullerton | Compliance cites guideline rules in place of the retired compliance checks |
| 1.1.2 | 2026-11-14 | Mike Fullerton | Named the border token and the border reset, added the implicit-separator-role requirement, tightened filter-empty-classes, asserted only the parsed class list for whitespace, stated the whitespace behavior once, listed className as the configuration option, and removed the Files path from the Platform Note. |
| 1.1.1 | 2026-09-25 | Mike Fullerton | Added best-practices compliance rows (separation-of-concerns: passed, unit-test-coverage: failed). |
| 1.1.0 | 2026-09-22 | Mike Fullerton | Lint pass: renamed requirements to subject-only names, templated the hardcoded class prefix, corrected the AppKit/UIKit, Compose, and WinUI 3 platform notes to real native APIs, grounded Appearance in the source CSS, fixed the Accessibility role and Increase Contrast guidance, replaced the duplicate test vector and added a role vector, clarified whitespace handling in Edge Cases, reformatted Design Decisions, and added a Compliance table |
| 1.0.0 | 2026-09-22 | Mike Fullerton | Initial creation |
