---
id: c9c48e65-6905-4035-b8e1-e053219599f1
title: "DocBreadcrumbs"
type: ingredient
version: 1.3.3
status: review
language: en
created: 2026-09-22
modified: 2027-01-01
author: Mike Fullerton
copyright: 2026 Mike Fullerton
license: MIT
summary: "Semantic breadcrumb trail for documentation navigation, with the home crumb first whenever it renders."
platforms:
  - typescript
  - web
tags:
  - navigation
  - breadcrumb
  - documentation
depends-on: []
related:
  - ef7191ff-63a9-442a-b6d0-f8452a0aa1d6
  - 0fe9833b-2a5c-47d5-a455-87e00d3797cf
references: []
approved-by: ""
approved-date: ""
---

# DocBreadcrumbs

## Overview

DocBreadcrumbs renders a semantic breadcrumb trail for document navigation. Whenever it renders, it includes a home crumb first and then the ancestor trail, with the current page (last crumb) rendered as plain text rather than a link. When the component is at the root (no ancestors), it renders nothing to avoid showing a redundant "Home" link pointing to the current page.

## Behavioral Requirements

- **render-navigation-element**: Component MUST render a `<nav>` element with `aria-label="Breadcrumb"`.
- **include-home-crumb**: Component MUST include a home crumb as the first item whenever it renders (see **render-nothing-at-root**), rendered as a link to `homeHref` (default `"/"`).
- **render-crumbs-list**: Component MUST render crumbs as an ordered list (`<ol>`) with each crumb as a list item (`<li>`).
- **render-current-as-text**: Component MUST render the last crumb (current page) as plain text, not a link.
- **render-ancestors-as-links**: Component MUST render all crumbs except the last as links to their `path` values.
- **separate-crumbs**: Component MUST visually separate crumbs with a "/" character.
- **render-nothing-at-root**: Component MUST return `null` when `crumbs` array is empty (no ancestors).
- **accept-custom-link-component**: Component MUST accept an optional `LinkComponent` prop and use it for all links instead of plain `<a>` elements.
- **accept-custom-home-label**: Component MUST accept an optional `homeLabel` prop to override the default "Home" label.
- **accept-custom-home-href**: Component MUST accept an optional `homeHref` prop to override the default "/" destination for the home crumb.
- **accept-crumbs-array**: Component MUST accept a required `crumbs` prop containing an array of objects with `label` (`ReactNode`) and `path` (string) properties, ordered root-first.
- **forward-html-attributes**: Component MUST accept and forward remaining HTMLAttributes to the `<nav>` element.

## Appearance

- **Font family**: monospace
- **Font size**: 0.75rem (12px)
- **Text color**: dim secondary color (`var(--color-text-dim)`)
- **Link hover color**: secondary color (`var(--color-text-secondary)`)
- **Separator color**: border color (`var(--color-border)`)
- **Margin**: 1rem (16px) below the component
- **Gap between items**: 0.25rem (4px)
- **Crumb layout**: horizontal flex with centered items

## States

| State | Appearance change |
|-------|------------------|
| Default | Text in dim color (`var(--color-text-dim)`) |
| Root | Component does not render (returns null) |
| Link hover | Link text changes to secondary color (`var(--color-text-secondary)`) |

## Accessibility

- **Role**: Navigation landmark (`<nav>` element)
- **Label**: ARIA label "Breadcrumb" identifies the navigation region
- **Semantic structure**: Uses `<ol>` (ordered list) and `<li>` (list items) for proper document outline
- **Current page indicator**: Last crumb is rendered as plain text (not a link) to indicate it is the current page
- **Link semantics**: All ancestor links use the `LinkComponent` to maintain proper link semantics
- **Keyboard navigation**: All links MUST be keyboard accessible: a native `<a>` element — the default `LinkComponent` — is tabbable and activatable with Enter with no extra work; a custom `LinkComponent` MUST preserve that same native behavior.

## Conformance Test Vectors

| ID | Requirements | Input | Expected |
|----|-------------|-------|----------|
| breadcrumb-001 | render-navigation-element | `crumbs={[{label:"Docs", path:"/docs"}]}` | Renders `<nav aria-label="Breadcrumb">` |
| breadcrumb-002 | include-home-crumb | `crumbs={[{label:"Docs", path:"/docs"}]}` | First item is a link to `/` with label "Home" |
| breadcrumb-003 | render-crumbs-list | `crumbs={[{label:"Docs", path:"/docs"}]}` | Uses `<ol>` and `<li>` elements |
| breadcrumb-004 | render-current-as-text | `crumbs={[{label:"Docs", path:"/docs"}, {label:"API", path:"/docs/api"}]}` | Last crumb "API" is plain text, not a link |
| breadcrumb-005 | render-ancestors-as-links | `crumbs={[{label:"Docs", path:"/docs"}, {label:"API", path:"/docs/api"}]}` | First crumb "Docs" is a link to "/docs" |
| breadcrumb-006 | separate-crumbs | `crumbs={[{label:"Docs", path:"/docs"}]}` | "/" character appears between home and first crumb |
| breadcrumb-007 | render-nothing-at-root | `crumbs=[]` | Component returns null (renders nothing) |
| breadcrumb-008 | accept-custom-link-component | `crumbs={[{label:"Docs", path:"/docs"}]} LinkComponent={CustomLink}` | Uses CustomLink instead of DefaultDocLink |
| breadcrumb-009 | accept-custom-home-label | `crumbs={[{label:"Docs", path:"/docs"}]} homeLabel="Dashboard"` | Home link displays "Dashboard" instead of "Home" |
| breadcrumb-010 | accept-custom-home-href | `crumbs={[{label:"Docs", path:"/docs"}]} homeHref="/app"` | Home link points to "/app" instead of "/" |
| breadcrumb-011 | accept-crumbs-array | `crumbs={[{label:"Docs", path:"/docs"}, {label:"Guides", path:"/docs/guides"}]}` | Both crumbs render in correct order |
| breadcrumb-012 | forward-html-attributes | `crumbs={[{label:"Docs", path:"/docs"}]} data-testid="breadcrumb"` | `<nav>` element has `data-testid="breadcrumb"` |

| breadcrumb-013 | render-current-as-text | `crumbs={[{label:"Docs", path:"/docs"}]}` | Single crumb "Docs" renders as plain text after the home link, not as a link |
| breadcrumb-014 | accept-crumbs-array | `crumbs={[{label:"", path:"/docs"}, {label:"API", path:"/docs/api"}]}` | First crumb renders an empty link between separators; no error |
| breadcrumb-015 | render-ancestors-as-links | `crumbs={[{label:"Docs", path:""}, {label:"API", path:"/docs/api"}]}` | First crumb link receives `to=""` unchanged |
## Edge Cases

- **Empty crumbs array**: When `crumbs.length === 0`, component returns null (no render). This avoids displaying a redundant "Home" link pointing to the current page. See **render-nothing-at-root**.
- **Single crumb**: When `crumbs` has exactly one element, it renders as: Home / [CrumbLabel] (where CrumbLabel is plain text).
- **Deeply nested breadcrumbs**: All crumbs except the last are rendered as links; the implementation does not enforce a maximum nesting depth.
- **Missing crumb properties**: Every crumb MUST supply both a `label` and a `path` — the `crumbs` prop type declares both fields as required and non-nullable, so a crumb that omits either, or supplies `null` for one, is a compile-time error at the call site and never reaches the component. The component performs no runtime check for this; the type already excludes the case.
- **Empty strings in crumbs**: If a crumb has an empty `label`, it renders as an empty text node between separators. If `path` is empty, the link's `to` prop is passed through unchanged as an empty string — the component performs no validation.
- **Null or undefined crumbs prop**: `crumbs` MUST be a required, non-nullable array; passing `null` or `undefined` is a compile-time error at the call site, not a case the component handles at runtime. The empty array is the one defined "nothing to show" input, and the component MUST treat it as such (see **render-nothing-at-root**), so an absent trail collapses to nothing rather than to a bare "Home" link.

## Configuration

| Option | Type | Default | Description |
|--------|------|---------|-------------|
| `crumbs` | `{ label: ReactNode; path: string }[]` | (required) | Array of breadcrumb objects, ordered root-first. Last crumb is the current page. |
| `homeLabel` | `ReactNode` | `"Home"` | Label displayed for the always-present first crumb. |
| `homeHref` | `string` | `"/"` | URL destination for the home crumb. |
| `LinkComponent` | `DocLinkComponent` | `DefaultDocLink` | Custom link component to replace the default. Receives `to: string` (the destination), an optional `children: ReactNode`, and any other anchor attribute except `href` (including `className`). The default, `DefaultDocLink`, renders a plain `<a href={to}>{children}</a>`. |

## Deep Linking

Not applicable: DocBreadcrumbs is a presentational component for documenting the navigation path. Deep linking is handled by the host application's router, not by this component.

## Localization

Not applicable: DocBreadcrumbs is passed localized `label` values in the `crumbs` array and `homeLabel` prop by the caller. The component itself contains no strings to translate.

## Accessibility Options

| Option | Behavior |
|--------|----------|
| Reduce Motion | Not applicable: component performs no animations. |
| Increase Contrast | Not supported: the component does not react to `prefers-contrast` or `forced-colors`; colors come from fixed theme tokens, and the token pairing is not verified against WCAG contrast ratios by this component. |
| Differentiate Without Color | Partial: an ancestor link and the current-page crumb are distinguished by semantics (link vs. plain text) and by hover-only color change; at rest, an unvisited link and the current crumb are not distinguished by anything but color. |

## Feature Flags

Not applicable: DocBreadcrumbs contains no feature-gated behavior. The host application MAY conditionally render or hide the entire breadcrumb navigation using its own feature flags.

## Analytics

Not applicable: DocBreadcrumbs is a passive presentation layer. The host application's `LinkComponent` implementation owns responsibility for tracking clicks on breadcrumb links.

## Privacy

Not applicable: DocBreadcrumbs renders no sensitive data. It displays only the navigation path provided by the host application.

## Logging

Not applicable: DocBreadcrumbs does not emit any log messages.

## Platform Notes

- **React/Web**: Source is React 19 function component with no hooks or state. Styled with Tailwind CSS classes (`font-mono`, `text-xs`, `mb-4`, `gap-1`) and CSS custom properties. Uses semantic HTML `<nav>`, `<ol>`, `<li>` elements and ARIA labels. Accepts `HTMLAttributes<HTMLElement>` for `<nav>` element and custom `LinkComponent` for routing integration.
- **SwiftUI**: SwiftUI has no native breadcrumb control, so build the trail from primitives: an `HStack` with the home link, then a `ForEach` over the ancestors rendering each as its own `Link` or `Button`, and the final element as `Text` (not a link). Hide the whole row when there are no ancestors. Keep each link a separate, individually focusable accessibility element — do not wrap the row in `.accessibilityElement(children: .combine)`, which would merge every crumb into one non-selectable element and make the individual links unreachable.
- **Compose**: Compose has no native breadcrumb control. Render ancestor crumbs as an annotated string with `LinkAnnotation.Clickable` per segment (the modern replacement for the deprecated `ClickableText`), or as separate `Text` composables with `Modifier.clickable`; render the current page as plain `Text`. Apply Material 3 color tokens for text dimming and hover/pressed states, and give each link its own `Role.Button`/`Role.Link` semantics rather than merging the row into one semantic node. Hide the view when there are no ancestors.
- **AppKit / UIKit**: Neither framework has a native breadcrumb control or the SwiftUI `.accessibilityElement(children: .combine)` modifier. Implement as a custom `NSView` or `UIView` subclass. Use `NSAttributedString` or `UILabel` for the static current-page text, and `NSButton`/a custom tap handler (AppKit) or a tappable `UILabel`/`UIButton` (UIKit) for ancestor links, each exposed as its own accessibility element (`NSAccessibilityElement` with `accessibilityLabel`/`accessibilityRole` on AppKit; `isAccessibilityElement` with `accessibilityTraits = .link` on UIKit) rather than one combined element. Hide the view when there are no ancestors. Apply platform system colors for text and link states.
- **WinUI 3**: Use the native `BreadcrumbBar` control (Windows App SDK / WinUI 3), bound to an `ItemsSource` built from the crumbs array, handling `ItemClicked` for ancestor crumbs. `BreadcrumbBar` raises `ItemClicked` for the last item too, so ignore clicks on the last index to keep the current page non-navigating (**render-current-as-text**), and collapse the control when `crumbs` is empty (**render-nothing-at-root**). Apply `ThemeResource` brushes (XAML has no CSS custom properties) for the text-dim and text-secondary equivalents. `BreadcrumbBar` provides keyboard focus and automation support natively, so no separate `AutomationProperties` wiring is needed beyond `AutomationProperties.Name` on the control itself.

## Reference Implementations

| Platform | Location | Conformance |
|----------|----------|-------------|
| web | `packages/web/packages/ui/src/blocks/doc-breadcrumbs.tsx` | confirmed (1.3.2) |

## Design Decisions

**Decision**: When at the root (empty crumbs), the component returns null rather than showing a single "Home" link.
**Rationale**: This avoids redundant navigation UI pointing to the current page and keeps the breadcrumb visually useful only when there is an ancestor trail to show.
**Approved**: pending

**Decision**: The last crumb is always rendered as plain text instead of a link.
**Rationale**: This follows web breadcrumb conventions (e.g., WAI-ARIA examples) and prevents users from "clicking" to reload the current page.
**Approved**: pending

**Decision**: The component deliberately does not derive breadcrumbs from the URL or page slug; crumbs are caller-supplied.
**Rationale**: Each site has its own URL structure and labeling convention (e.g., one site title-cases URL segments; another looks labels up in a manifest). Deriving them here would bake one site's URL convention into the toolkit. Responsibility for breadcrumb construction belongs to the host application.
**Approved**: pending

**Decision**: The component accepts a `LinkComponent` prop instead of hardcoding native `<a>` elements.
**Rationale**: This allows host applications to integrate their own router (Next.js Link, React Router, etc.) without the toolkit imposing a routing library dependency.
**Approved**: pending

**Decision**: Use `<nav>`, `<ol>`, and `<li>` elements with an ARIA label.
**Rationale**: Ensures breadcrumb navigation is properly announced and indexed by assistive technology and search engines.
**Approved**: pending

## Compliance

| Check | Status | Category |
|-------|--------|----------|
| should-follow-wai-aria-authoring-practices ([adc.guideline.implementing.accessibility.accessibility](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/3d970d6a-2d71-48f3-9f84-69c1d823d6e8)) | passed | Accessibility |
| must-fully-support-screen-readers ([adc.guideline.implementing.accessibility.accessibility](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/3d970d6a-2d71-48f3-9f84-69c1d823d6e8)) | passed | Accessibility |
| must-support-keyboard-and-switch-control ([adc.guideline.implementing.accessibility.accessibility](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/3d970d6a-2d71-48f3-9f84-69c1d823d6e8)) | partial | Accessibility |
| should-separate-ui-logic-and-data ([adc.principle.separation-of-concerns](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/1357be12-5a58-4143-a570-849c114770c5)) | passed | Best Practices |
| must-unit-test-business-logic ([adc.guideline.implementing.testing.testing](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/42220186-4305-45cd-8e7d-a8d1172b6fbd)) | passed | Best Practices |

Semantic structure and the landmark label come directly from the rendered `<nav aria-label="Breadcrumb">`, `<ol>`, and `<li>` markup. Keyboard operability is `partial`: the default `LinkComponent` renders a plain `<a href>`, which is natively keyboard-operable, but the component hands rendering to whichever `LinkComponent` the host injects and cannot guarantee that a custom one preserves the same behavior. `should-separate-ui-logic-and-data` passes because `DocBreadcrumbs` renders the caller-supplied `crumbs` array with no derivation logic of its own; `must-unit-test-business-logic` passes because `docBreadcrumbs.test.tsx` imports `DocBreadcrumbs` directly and exercises its behavior with meaningful assertions.

## Change History

| Version | Date | Author | Summary |
|---------|------|--------|---------|
| 1.3.3 | 2027-01-01 | Mike Fullerton | Compliance cites guideline rules in place of the retired compliance checks |
| 1.3.2 | 2026-11-14 | Mike Fullerton | Reworded the home-crumb claim to hold only when the component renders, marked Increase Contrast not supported, dropped the logging delegation sentence, replaced Tailwind sizes with units, corrected the React note to React 19 without hooks, added WinUI and native empty-crumbs guidance, linked related recipes, and added three test vectors. |
| 1.3.1 | 2026-09-25 | Mike Fullerton | Added best-practices compliance rows (separation-of-concerns: passed, unit-test-coverage: passed). |
| 1.3.0 | 2026-09-22 | Mike Fullerton | Lint pass: rename all requirements to subject-only kebab-case, correct the SwiftUI/Compose/AppKit-UIKit/WinUI 3 platform notes to real native APIs, define the `DocLinkComponent` contract and default `<a>` rendering, unify the crumb `label` type as `ReactNode` everywhere, resolve the separator and hover-state contradictions, add the missing `crumbs` prop to two test vectors, mark keyboard-navigable compliance `partial` and downgrade the two color-dependent accessibility options, reformat Design Decisions into Decision/Rationale/Approved rows, link Compliance rows to canonical check IDs, drop source-file citations from Edge Cases, and unquote frontmatter dates |
| 1.2.0 | 2026-09-22 | Mike Fullerton | State the crumb shape the props type requires, and the empty-array fallback, as Edge Cases requirements |
| 1.1.0 | 2026-09-22 | Mike Fullerton | Refine open questions on crumb property and type validation |
| 1.0.0 | 2026-09-22 | Mike Fullerton | Initial creation |
