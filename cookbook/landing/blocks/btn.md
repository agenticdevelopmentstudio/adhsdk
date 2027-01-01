---
id: 1675b18e-34d5-4d8e-987f-92697539a5e6
title: "Btn"
type: ingredient
version: 1.1.3
status: review
language: en
created: 2026-09-22
modified: 2027-01-01
author: Mike Fullerton
copyright: 2026 Mike Fullerton
license: MIT
summary: "A pill-shaped call-to-action link component with primary and ghost variants."
platforms:
  - typescript
  - web
tags:
  - button
  - link
  - cta
  - landing
depends-on: []
related:
  - d1036253-b5c6-4ce5-a285-b91bae4b9f2f
references: []
approved-by: ""
approved-date: ""
---

# Btn

## Overview

A pill-shaped call-to-action link component. The `primary` variant (default) is filled with the accent color token (`--lp-accent`), emphasizing the primary user action. The `ghost` variant is outlined only, for secondary actions.

## Behavioral Requirements

- **renders-anchor**: Component MUST render as an HTML anchor (`<a>`) element.
- **supports-href**: Component MUST accept an `href` prop of type `string` and pass it to the anchor element's `href` attribute.
- **supports-children**: Component MUST render the `children` prop as the link text content.
- **supports-variant-prop**: Component MUST accept a `variant` prop with values `'primary'` or `'ghost'`.
- **default-variant**: Component MUST default the `variant` prop to `'primary'` when not specified.
- **applies-btn-class**: Component MUST apply the CSS class `lp-btn` to the anchor element.
- **applies-variant-class**: Component MUST apply the CSS class `lp-btn--{variant}` corresponding to the selected variant.
- **no-extra-props**: Component MUST NOT accept or forward any props beyond `href`, `variant`, and `children`.

## Appearance

Appearance is defined and applied entirely via external CSS classes (`lp-btn`, `lp-btn--{variant}`), not by component props or inline styles. The component does not define color values, spacing, typography, or border properties directly. Visual styling including corner radius, padding, font size, and visual differences between the primary (filled with `--lp-accent`) and ghost (outlined) variants are controlled by the stylesheet that defines these classes: `packages/web/packages/landing/src/css/blocks.css`. The pill shape comes from a `99px` `border-radius` on `.lp-btn`, and the primary fill from `--lp-accent` on `.lp-btn.lp-btn--primary`.

## States

The component does not manage application-level states (loading, disabled, error). Link elements have inherent browser and CSS states—unvisited, visited, hover, focus, and active (pressed)—which are styled via CSS rules targeting the anchor element or its variant class selectors. The component passes these states through without modification.

## Accessibility

Component renders as a semantic HTML link element (`<a>`), which is inherently keyboard-accessible (Tab to focus, Enter to activate) and screen-reader-accessible. Link text is provided by the `children` prop; no additional `aria-label` or `aria-labelledby` attribute is applied by the component. If the link text is ambiguous, missing, or not descriptive, the parent code is responsible for providing accessible text via `children`.

## Conformance Test Vectors

| ID | Requirements | Input | Expected |
|----|-------------|-------|----------|
| btn-001 | renders-anchor | `<Btn href="/path">Click</Btn>` | DOM element is an `<a>` tag |
| btn-002 | supports-href | `href="/signup"` | Rendered `<a>` has `href="/signup"` |
| btn-003 | supports-children | `children="Sign up now"` | Anchor text content is exactly "Sign up now" |
| btn-004 | supports-variant-prop, applies-variant-class | `variant="ghost"` | Anchor `className` is exactly `"lp-btn lp-btn--ghost"` |
| btn-005 | default-variant, applies-variant-class | No `variant` prop | Anchor `className` is exactly `"lp-btn lp-btn--primary"` |
| btn-006 | applies-btn-class | Any valid props | Anchor `className` includes `lp-btn` |
| btn-007 | supports-variant-prop, applies-variant-class | `variant="primary"` (explicit) | Anchor `className` is exactly `"lp-btn lp-btn--primary"` |
| btn-008 | applies-variant-class | `variant` forced past its type to an unsupported string (e.g. `variant={'invalid' as any}`) | Describes current behavior, not a requirement: anchor `className` is `"lp-btn lp-btn--invalid"` and no fallback to `primary` occurs. A conforming port is free to reject or fall back, because this is a usage error |
| btn-009 | no-extra-props | An unrelated prop forced past the type (e.g. `target="_blank"` cast onto the props object) | Rendered `<a>` has no `target` attribute; only `class` and `href` are present |
| btn-010 | supports-children | `children=""` | Anchor renders with no visible text content; the anchor element is still present and navigable |
| btn-011 | supports-href | `href` forced past its type to `undefined` | Anchor's `href` attribute is absent; the link is present but non-functional |

## Edge Cases

- **Empty or missing children**: If `children` is `null`, `undefined`, or an empty string, the link renders with no visible text. This is not an error condition; the anchor is still navigable but semantically incomplete. Parent code is responsible for ensuring meaningful link text.
- **Missing href prop**: `href` is a required prop per TypeScript. If called without `href`, the type system prevents the call. At runtime, if `href` is `undefined`, the anchor's `href` attribute is omitted, resulting in a non-functional link. This is a usage error.
- **Invalid variant value**: `variant` is constrained to `'primary' | 'ghost'` by TypeScript. Passing any other string value triggers a type error. At runtime, an invalid variant string produces a class name like `lp-btn--invalid`, which may not match any CSS rules and the link may lack expected styling. This is a usage error.
- **External links and icon-only content**: Because the component forwards only `href`, `variant` and `children`, it cannot set `rel`, `target` or `aria-*`. A caller that needs a new-tab link, a `rel="noopener"` external link or an icon-only button with an accessible name must use a dedicated variant or a wrapper component, not extra props on `Btn`.
## Configuration

| Option | Type | Default | Description |
|--------|------|---------|-------------|
| `href` | `string` | (required) | Target URL or path for the anchor link |
| `variant` | `'primary' \| 'ghost'` | `'primary'` | Visual variant: `'primary'` for filled (accent background), `'ghost'` for outlined |
| `children` | `ReactNode` | (required by the type, but `null`, `undefined` and `""` are accepted) | Link text or content rendered inside the anchor |

## Deep Linking

Not applicable: This component is a link renderer. Deep linking is handled by the browser following the `href` prop; the component does not implement routing or deep linking behavior itself.

## Localization

Not applicable: The component renders the `children` prop directly and does not define or manage localization strings. Parent code is responsible for providing localized text via `children`.

## Accessibility Options

Not applicable: The component is a standard semantic link element and does not respond to or require platform-level accessibility display options (reduce motion, increase contrast, differentiate without color). CSS stylesheets may define such responses via media queries.

## Feature Flags

Not applicable: The source code does not define or reference any feature flags.

## Analytics

Not applicable: The component does not emit analytics events or collect metrics. Event tracking is the responsibility of parent code using click handlers or navigation listeners.

## Privacy

Not applicable: The component does not collect, store, transmit, or process any user data or sensitive information.

## Logging

Not applicable: The component does not emit logs or diagnostic messages.

## Platform Notes

- **React/Web** (`packages/web/packages/landing/src/blocks/Btn.tsx`): Functional component that computes `className` as `['lp-btn', \`lp-btn--${variant}\`].join(' ')`. The rendered `className` attribute is always exactly `lp-btn lp-btn--{variant}` (e.g. `lp-btn lp-btn--primary`, `lp-btn lp-btn--ghost`), built this one way — the component does not accept a `className` prop of its own. Styling is external to the component.

- **SwiftUI**: Use `Link(destination:)` with the link text as its label content. Apply `.buttonStyle(.borderedProminent)` and `.tint(.accentColor)` for the primary (filled, accent) variant, and `.buttonStyle(.bordered)` for the ghost (outlined) variant. Add `.buttonBorderShape(.capsule)` for the pill shape.

- **Compose**: Use `Button` for the primary (filled) variant and `OutlinedButton` for the ghost (outlined) variant, calling `LocalUriHandler.current.openUri(href)` from `onClick` to navigate. Place the link text in the composable's `content` lambda.

- **AppKit / UIKit**: AppKit — use `NSButton` with `isBordered = false` and `wantsLayer = true`; for primary set `layer?.backgroundColor` to the accent color, for ghost set `layer?.borderColor` and `layer?.borderWidth = 1` with a clear background, and for the pill shape set `layer?.cornerRadius` to half the button height. UIKit — use `UIButton` configured with `UIButton.Configuration.filled()` for primary and `UIButton.Configuration.bordered()` for ghost, setting `configuration.baseBackgroundColor` / `.baseForegroundColor` to the accent color and `configuration.cornerStyle = .capsule` for the pill shape; wire navigation through the button's action/target.

- **WinUI 3**: Use `HyperlinkButton` with `NavigateUri` set from the `href` equivalent and `Content` set to the link text. For primary, set `Background` to the accent brush (`HyperlinkButton` does not take `AccentButtonStyle`, which targets `Button`, so define a custom `Style` with `TargetType="HyperlinkButton"`); for ghost, leave `Background` transparent and set `BorderBrush`/`BorderThickness` to render the outline. Apply a `ControlTemplate` if the pill corner radius requires more than the default style provides.

## Reference Implementations

| Platform | Location | Conformance |
|----------|----------|-------------|
| web | `packages/web/packages/landing/src/blocks/Btn.tsx` | confirmed (1.1.2) |

## Design Decisions

- **Decision**: Render a native `<a>` (anchor) element rather than a `<button>` with JavaScript navigation.
  **Rationale**: Preserves built-in browser affordances (context menus, link preview, history, keyboard shortcuts like Ctrl/Cmd+click, ability to copy or open in new tab) and maintains semantic correctness for screen readers and SEO.
  **Approved**: pending

- **Decision**: Manage appearance entirely via CSS classes (`lp-btn`, `lp-btn--{variant}`), never via component props or inline styles.
  **Rationale**: Decouples the component from color tokens, theme values, and spacing constants, keeping the component API minimal and letting styling live in centralized stylesheets that can be updated without changing component code.
  **Approved**: pending

- **Decision**: Require both `href` and `children` props, enforced by TypeScript.
  **Rationale**: Ensures every call site supplies a destination and content, catching missing-argument mistakes at compile time. This does not guarantee the content is meaningful or non-empty — `children` accepts `null`, `undefined`, or an empty string at runtime (see **supports-children** and Edge Cases); callers remain responsible for providing descriptive link text.
  **Approved**: pending

- **Decision**: Constrain the `variant` prop to the literal union `'primary' | 'ghost'` via TypeScript.
  **Rationale**: Prevents arbitrary class names and signals the available options clearly to consumers at the type level.
  **Approved**: pending

- **Decision**: Accept exactly three named props (`href`, `variant`, `children`), with no prop spreading or rest capture onto the anchor.
  **Rationale**: Keeps the rendered DOM fully predictable and prevents unvetted attributes (`onClick`, `target`, `rel`, `aria-*`, `className`) from leaking onto the anchor; consumers needing additional anchor behavior should get a dedicated variant or wrapper rather than an open prop surface.
  **Approved**: pending

## Compliance

| Check | Status | Category |
|-------|--------|----------|
| must-fully-support-screen-readers ([adc.guideline.implementing.accessibility.accessibility](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/3d970d6a-2d71-48f3-9f84-69c1d823d6e8)) | passed | Accessibility |
| must-support-keyboard-and-switch-control ([adc.guideline.implementing.accessibility.accessibility](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/3d970d6a-2d71-48f3-9f84-69c1d823d6e8)) | partial | Accessibility |
| should-follow-wai-aria-authoring-practices ([adc.guideline.implementing.accessibility.accessibility](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/3d970d6a-2d71-48f3-9f84-69c1d823d6e8)) | passed | Accessibility |
| must-meet-wcag-aa-contrast ([adc.guideline.implementing.accessibility.accessibility](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/3d970d6a-2d71-48f3-9f84-69c1d823d6e8)) | partial | Accessibility |
| should-use-dynamic-type-throughout ([adc.guideline.implementing.accessibility.dynamic-type](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/9dae85c5-85ff-4dd1-9bc4-5e923452dba8)) | partial | Accessibility |
| should-store-in-platform-resource-files ([adc.guideline.implementing.internationalization.localization](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/57cbdb9d-4cf7-4a39-bdd8-99d28be983ca)) | passed | Internationalization |
| must-make-user-facing-strings-localizable ([adc.guideline.implementing.internationalization.localization](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/57cbdb9d-4cf7-4a39-bdd8-99d28be983ca)) | passed | Internationalization |
| should-separate-ui-logic-and-data ([adc.principle.separation-of-concerns](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/1357be12-5a58-4143-a570-849c114770c5)) | passed | Best Practices |
| must-unit-test-business-logic ([adc.guideline.implementing.testing.testing](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/42220186-4305-45cd-8e7d-a8d1172b6fbd)) | passed | Best Practices |

These statuses rest on the source rendering a plain, unmodified `<a>` element whose only attributes are `href` and `className`, with link text supplied verbatim from `children` (never a hardcoded string); color, contrast, and type sizing are delegated entirely to the external `lp-btn`/`lp-btn--{variant}` stylesheet (see Appearance and States), which is outside this ingredient's source and cannot be verified here. Keyboard navigation is partial for the same reason: the native `<a>` is focusable, but a visible focus indicator depends on that stylesheet. Best-practices statuses rest on `Btn` being pure presentation over its `href`/`variant`/`children` props with no embedded logic (should-separate-ui-logic-and-data: passed), and on `blocks-btn.test.tsx` covering every vector btn-001 to btn-011 with a passing test (must-unit-test-business-logic: passed).

## Change History

| Version | Date | Author | Summary |
|---------|------|--------|---------|
| 1.1.3 | 2027-01-01 | Mike Fullerton | Compliance cites guideline rules in place of the retired compliance checks |
| 1.1.2 | 2026-11-14 | Mike Fullerton | Applied btn lint findings: named the stylesheet, downgraded keyboard-navigable and unit-test-coverage to partial, marked btn-008 as non-required current behavior, added platform shape APIs, an external-link edge case, and a related link. |
| 1.1.1 | 2026-09-25 | Mike Fullerton | Added best-practices compliance rows (separation-of-concerns: passed, unit-test-coverage: passed). |
| 1.1.0 | 2026-09-22 | Mike Fullerton | Lint pass: renamed all requirements to subject-only kebab-case and updated every citation; added a no-extra-props requirement with vector and design decision; corrected Platform Notes APIs for SwiftUI, Compose, UIKit/AppKit, and WinUI 3; made test vectors assert exact className strings and added explicit-primary, invalid-variant, empty-children, and missing-href vectors; reformatted Design Decisions into Decision/Rationale/Approved form and weakened the required-props claim to match Edge Cases; replaced the prose Compliance section with a checks table; added tags. |
| 1.0.0 | 2026-09-22 | Mike Fullerton | Initial creation |
