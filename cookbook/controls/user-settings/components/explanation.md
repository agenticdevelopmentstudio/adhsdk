---
id: eeb45f5b-e482-4bea-8827-74f80a1fd21b
title: "Explanation"
type: ingredient
version: 1.1.3
status: review
language: en
created: 2026-09-22
modified: 2027-01-01
author: Mike Fullerton
copyright: 2026 Mike Fullerton
license: MIT
summary: "A semantic paragraph wrapper that applies a default style class and accepts optional additional CSS classes."
platforms:
  - typescript
  - web
tags:
  - text
  - typography
  - container
depends-on: []
related:
  - 432e8d4b-43c3-49fd-b481-036a759e7c55
  - c9bdfe9a-6c8f-44c4-957e-757ecfa2e658
  - 0c199036-81c3-47c3-9e79-e4b8187ca69a
  - c2f89e6b-6e86-449b-9955-5bb0da929de3
references: []
approved-by: ""
approved-date: ""
---

# Explanation

## Overview

The Explanation component renders explanatory or descriptive text within a semantic paragraph element. It provides a consistent, styled wrapper for text content by applying a default CSS class (`aws-explanation`) and allows consumers to add supplementary styles via an optional `className` prop. This component is used to present contextual information, help text, or clarifying descriptions in user interfaces.

## Behavioral Requirements

- **render-paragraph**: Component MUST render a `<p>` HTML element.
- **apply-default-class**: Component MUST apply the class name `aws-explanation` to the rendered element.
- **render-children**: Component MUST render all provided `children` content inside the paragraph element.
- **accepts-optional-classname**: Component MUST accept an optional `className` prop.
- **combine-classnames**: Component MUST combine the default class name with the optional `className` prop, separated by a space, if `className` is provided.
- **filter-falsy-classnames**: Component MUST filter out falsy or empty class name values before rendering to prevent invalid class attributes.

## Appearance

Visual styling is determined entirely by CSS classes applied to the element. The component applies:

- **Default class**: `aws-explanation`, defined by the `.aws-explanation` rule in the user-settings stylesheet (`packages/web/packages/controls/src/user-settings/styles.css`) and shared with the sibling Panel, Group, Field, Header, Divider, Stack, and Hint components through the `:where(...)` selector at the top of that file.
- **Custom classes**: Additional classes from the `className` prop are applied alongside the default

Appearance properties, from `.aws-explanation` in `styles.css`: margin `0`, color `var(--aws-text-muted)` (the theme is the source of truth for its value), font size `0.8rem`, line-height `1.5`. Font family is not set on `.aws-explanation` itself — it inherits `var(--aws-font-sans)` (`system-ui, sans-serif`) from the ancestor `.aws-panel`.

## States

Not applicable: Explanation is a non-interactive presentational component and does not have interactive states such as pressed, focused, or disabled.

## Accessibility

- **Semantic element**: Component MUST use the `<p>` element to maintain semantic meaning for screen readers and document structure.
- **Content accessibility**: Text content rendered as children inherits the color and typography defined by the `.aws-explanation` rule in `styles.css`, which sets its text color from the `--aws-text-muted` design token. See **Compliance** for the contrast measurement.
- **ARIA attributes**: None required; the `<p>` element needs no role, label or other ARIA attribute.

## Conformance Test Vectors

| ID | Requirements | Input | Expected |
|----|-------------|-------|----------|
| explanation-001 | render-paragraph | `<Explanation>Hello</Explanation>` | Renders as `<p class="aws-explanation">Hello</p>` |
| explanation-002 | apply-default-class | Any props | Rendered element contains class `aws-explanation` |
| explanation-003 | render-children | `<Explanation>Text content</Explanation>` | Text content appears inside the paragraph |
| explanation-004 | accepts-optional-classname | `<Explanation className="custom-class">Text</Explanation>` | Rendered element has both `aws-explanation` and `custom-class`, with `aws-explanation` first in the class list |
| explanation-005 | combine-classnames | `<Explanation className="extra">Content</Explanation>` | Rendered class attribute is `"aws-explanation extra"` |
| explanation-006 | filter-falsy-classnames | `<Explanation className="">Text</Explanation>` | Rendered class attribute is `"aws-explanation"` (empty string filtered out) |
| explanation-007 | render-children | `<Explanation><span>Rich</span> content</Explanation>` | React children (including JSX elements) render correctly inside paragraph |
| explanation-008 | render-paragraph | `<Explanation />` (children omitted) | Renders as `<p class="aws-explanation"></p>` |
| explanation-009 | render-paragraph | `<Explanation>{''}</Explanation>` (empty-string children) | Renders as `<p class="aws-explanation"></p>` |
| explanation-010 | filter-falsy-classnames | `<Explanation className={undefined}>Text</Explanation>` | Rendered class attribute is `"aws-explanation"` |
| explanation-011 | filter-falsy-classnames | `<Explanation className="   ">Text</Explanation>` | Rendered class attribute is `"aws-explanation    "` (whitespace-only string is truthy, so it passes through unchanged) |
| explanation-012 | combine-classnames | `<Explanation className="class1 class2">Text</Explanation>` | Rendered class attribute is `"aws-explanation class1 class2"` (internal whitespace between classes is preserved) |
| explanation-013 | render-paragraph | `<Explanation>{null}</Explanation>` | Renders as `<p class="aws-explanation"></p>` |
| explanation-014 | render-paragraph | `<Explanation>{[]}</Explanation>` | Renders as `<p class="aws-explanation"></p>` |
## Edge Cases

- **Null or undefined children**: Component MUST render an empty paragraph element with class `aws-explanation` when children is null or undefined.
- **Empty children**: Component MUST render an empty paragraph element with class `aws-explanation` when children is an empty string or empty array.
- **Undefined className**: Component MUST treat undefined `className` as absent and render only the default class name.
- **Empty string className**: Component MUST filter out empty string `className` values and render only the default class name.
- **Whitespace-only className**: `filter-falsy-classnames` only removes values that are falsy (`""`, `undefined`, `null`, `false`); a whitespace-only string such as `"   "` is truthy, so it is NOT filtered or trimmed. It passes through untrimmed, and the resulting class attribute contains the default class followed by that whitespace (see explanation-011).
- **Multiple classes in className**: Component MUST preserve spacing between multiple classes provided in the `className` prop (e.g., `"class1 class2"` renders as `"aws-explanation class1 class2"`); internal whitespace within the provided string is not modified (see explanation-012).

## Configuration

Not applicable: Explanation has no configuration options beyond React props (`children` and `className`).

## Deep Linking

Not applicable: Explanation is a text presentation component and does not participate in deep linking or URL routing.

## Localization

Not applicable: Explanation does not contain hard-coded strings. All text content is provided by consumers via `children`.

## Accessibility Options

Not applicable: Explanation has no motion or other platform-accessibility-option-specific behavior. It delegates accessible rendering to the semantic `<p>` element and relies on the shared `aws-explanation` CSS class for typography and color.

## Feature Flags

Not applicable: Explanation has no feature flags. It is always available and has no conditional behavior.

## Analytics

Not applicable: Explanation is a presentational component and does not emit analytics events on its own.

## Privacy

Not applicable: Explanation does not collect, store, or transmit any user data. It renders content provided by consumers without side effects.

## Logging

Not applicable: Explanation does not perform logging or error tracking.

## Platform Notes

- **React/Web**: Source implementation uses JSX with TypeScript. Export the `Explanation` function component with `ExplanationProps` interface defining `children?: ReactNode` and `className?: string`. Combine classes using array filter-and-join pattern to handle falsy values. Class defined by the `.aws-explanation` rule in `styles.css`.
- **SwiftUI**: Implement using a `Text` view sized around 13pt (0.8rem ≈ 12.8px) with `.foregroundStyle(.secondary)` mapping the `--aws-text-muted` token, and line spacing tuned to approximate the 1.5 line-height. Accept content via a `String`/`Text` parameter or `@ViewBuilder`; do not hardcode a font family so the view inherits the ambient font.
- **Compose**: Implement using a `Text` composable with a style around `fontSize = 13.sp`, `lineHeight = 19.5.sp` (1.5x), and `color = MaterialTheme.colorScheme.onSurfaceVariant` mapping `--aws-text-muted`. Accept content as a `String` or `@Composable` lambda and an optional `Modifier` for caller-supplied styling.
- **AppKit / UIKit**: Configure a stock `UILabel` (UIKit) or `NSTextField` (AppKit) through a factory or style-helper function rather than subclassing it: set `numberOfLines = 0`, a ~13pt font, and the platform's secondary/muted label color (mapping `--aws-text-muted`). Pass optional style overrides as parameters to the factory instead of through inheritance.
- **WinUI 3**: Implement using a `TextBlock` whose `Style` is layered with an explicit `BasedOn`, e.g. an `ExplanationTextBlockStyle` resource (its own key, so it does not hide the built-in `CaptionTextBlockStyle`) with `BasedOn="{StaticResource BodyTextBlockStyle}"` setting `FontSize="13"` and `Foreground="{ThemeResource TextFillColorSecondaryBrush}"` (mapping `--aws-text-muted`). Accept an optional `Style` property override that layers further on top of that base style, and bind content from a backing property.

## Reference Implementations

| Platform | Location | Conformance |
|----------|----------|-------------|
| web | `packages/web/packages/controls/src/user-settings/components/Explanation.tsx` | confirmed (1.1.2) |

## Design Decisions

- **Decision**: Combine class names using an array filter-and-join pattern (`[defaultClass, className].filter(Boolean).join(' ')`).
  **Rationale**: Prevents invalid or malformed `class` attributes (e.g., without the filter a falsy `className` yields `"aws-explanation "` or `"aws-explanation undefined"`) while keeping the implementation simple and readable.
  **Approved**: pending

- **Decision**: Use a `<p>` element as the component's root, rather than a `<div>` or `<span>`.
  **Rationale**: Preserves semantic meaning in the document outline and ensures screen reader compatibility; `<div>` or `<span>` would lose that semantic information.
  **Approved**: pending

- **Decision**: The `aws-explanation` class is fixed and not configurable per instance.
  **Rationale**: The `.aws-explanation` rule is defined once in the user-settings stylesheet (`styles.css`) and shared with sibling components (Panel, Group, Field, Header, Divider, Stack, Hint) through the `:where(...)` rule, keeping visual consistency across the settings panel; per-instance overrides would fragment that consistency.
  **Approved**: pending

## Compliance

| Check | Status | Category |
|-------|--------|----------|
| should-follow-wai-aria-authoring-practices ([adc.guideline.implementing.accessibility.accessibility](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/3d970d6a-2d71-48f3-9f84-69c1d823d6e8)) | passed | Accessibility |
| must-meet-wcag-aa-contrast ([adc.guideline.implementing.accessibility.accessibility](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/3d970d6a-2d71-48f3-9f84-69c1d823d6e8)) | passed | Accessibility |
| must-make-user-facing-strings-localizable ([adc.guideline.implementing.internationalization.localization](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/57cbdb9d-4cf7-4a39-bdd8-99d28be983ca)) | passed | Internationalization |
| should-separate-ui-logic-and-data ([adc.principle.separation-of-concerns](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/1357be12-5a58-4143-a570-849c114770c5)) | passed | Best Practices |
| must-unit-test-business-logic ([adc.guideline.implementing.testing.testing](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/42220186-4305-45cd-8e7d-a8d1172b6fbd)) | passed | Best Practices |

`should-follow-wai-aria-authoring-practices` and `must-make-user-facing-strings-localizable` rest on `Explanation.tsx` rendering a `<p>` element whose only content is the caller-supplied `children` prop, with no literal user-facing strings in the source. `must-meet-wcag-aa-contrast` is `passed` for the default theme: the `--aws-text-muted` fallback `#8a8a9a` measures about 5.75:1 against the `.aws-panel` background fallback `#0c0c0f`, above the 4.5:1 WCAG 2.1 AA minimum for normal text; a consumer theme that overrides either token must be re-measured. `should-separate-ui-logic-and-data` is `passed` because the component is pure presentation over `children` with no logic beyond a class-name join; `must-unit-test-business-logic` is `passed` because `Explanation.test.tsx` covers all fourteen conformance vectors (explanation-001 to explanation-014).

## Change History

| Version | Date | Author | Summary |
|---------|------|--------|---------|
| 1.0.0 | 2026-09-22 | Mike Fullerton | Initial creation |
| 1.1.0 | 2026-09-22 | Mike Fullerton | Lint pass: removed unsupported AWS Amplify attribution; downgraded contrast-ratio compliance to partial and added internationalization check; removed false prefers-reduced-motion claim; replaced AppKit/UIKit subclassing guidance with a composition-based factory pattern; renamed must-* requirements to subject-only kebab-case everywhere they are cited; added related sibling recipes; corrected the self-contradictory whitespace-className edge case and retitled multiple-classes edge case; removed the unsupported false/null className edge case; added test vectors for null/undefined/empty children and undefined/whitespace-only className; added concrete appearance values (color token, font size, line-height) to Appearance and mapped each Platform Notes bullet onto them; reformatted Design Decisions into Decision/Rationale/Approved form |
| 1.1.1 | 2026-09-25 | Mike Fullerton | Removed five source line-number citations (styles.css:180 etc.), replaced with the .aws-explanation rule name. Added best-practices compliance rows (separation-of-concerns: passed, unit-test-coverage: failed). |
| 1.1.2 | 2026-11-14 | Mike Fullerton | Measured contrast (about 5.75:1 on default tokens) and marked it passed, made className acceptance a MUST, added null and empty-array vectors, fixed the class-order vector, renamed the WinUI style key, named only the muted-text token, corrected the filter rationale and the ARIA bullet, and removed the source path from the Platform Note. |
| 1.1.3 | 2027-01-01 | Mike Fullerton | Compliance cites guideline rules in place of the retired compliance checks |
