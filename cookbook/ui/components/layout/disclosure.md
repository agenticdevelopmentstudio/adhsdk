---
id: c99e2822-f5a9-4e84-8740-9341880bb82a
title: "Disclosure"
type: ingredient
version: 1.3.3
status: review
language: en
created: 2026-06-26
modified: 2027-01-01
author: Mike Fullerton
copyright: 2026 Mike Fullerton
license: MIT
summary: "A self-contained collapsible section — a header row with a rotating chevron toggles its children; controlled or uncontrolled; optional header actions."
platforms:
  - typescript
  - web
tags:
  - disclosure
  - collapsible
  - expander
depends-on: []
related:
  - 16e99364-8af3-40cb-beaf-d5a66a2fa2c0
references:
  - https://www.w3.org/WAI/ARIA/apg/patterns/disclosure/
approved-by: ""
approved-date: ""
---

# Disclosure

## Overview

**Disclosure** is a self-contained collapsible section: a clickable header row
with a rotating chevron that shows or hides its children, themed with the family
`apt-*` tokens. It is uncontrolled by default (`defaultOpen`) but accepts
`open`/`onOpenChange` to be driven by a caller. The header can carry trailing
`actions` that do not toggle the section — useful for per-section buttons (e.g.
a section's own danger-zone action).

## Behavioral Requirements

- **toggle-on-header-click**: Clicking the header toggle MUST flip the visibility of the children.
- **support-uncontrolled**: With `defaultOpen` and no `open` prop, the component MUST manage its own open state.
- **support-controlled**: When `open` is provided, the component MUST reflect that prop and report intent via `onOpenChange`, without mutating internal state.
- **rotate-chevron**: The leading chevron MUST rotate 90° when open and return when closed.
- **actions-exempt-from-toggle**: Interacting with the header `actions` slot MUST NOT toggle the disclosure.
- **mount-children-only-when-open**: Children MUST be mounted only when open (and unmounted when closed), not merely visually hidden.
- **expose-expanded-state**: The toggle button MUST carry `aria-expanded` reflecting the current open state.
- **on-open-change-uncontrolled**: In uncontrolled mode the component MUST call `onOpenChange` with the next open value on every toggle, as well as managing its own state.
- **link-toggle-to-body**: The toggle button SHOULD carry `aria-controls` referencing the id of the body it shows and hides; the source sets it, from `React.useId()`, while the body is open (a closed disclosure has no body to reference).
- **title-in-heading**: For a section-style disclosure, the title SHOULD sit inside a heading element so it appears in the heading outline. Known gap: the source renders the title in a plain `span`.
- **respect-reduced-motion**: The chevron rotation MUST NOT animate when the user prefers reduced motion; the source applies `motion-reduce:transition-none` to the chevron.
- **keep-truncated-text-available**: A truncated title or subtitle MUST stay fully available to assistive technology and SHOULD stay fully available to sighted users (for example through a tooltip). Known gap: the full text is in the DOM, but sighted users cannot read the truncated part.
- **rtl-chevron**: In a right-to-left layout the collapsed chevron MUST point toward the inline-start edge, and the open chevron MUST point down, so the rotation stays logical; the source applies `rtl:rotate-180` to the collapsed chevron and `rotate-90` to the open one.
## Appearance

Token roles: a bordered, rounded container on the design system's surface background; a single-row header with small padding and a gap between the chevron, text and actions; a medium-weight primary title in the text color and a smaller subtitle in the muted text color, both truncating; a muted chevron; a divider line between header and open body; a gold focus ring at reduced opacity. On web these map to the Tailwind classes below.

Container: `rounded-lg border border-apt-border bg-apt-surface`. Header:
`flex items-center gap-2 px-3 py-2`; the toggle is a `<button>` showing a
`ChevronRight` that gains `rotate-90` when open (collapsed, it carries `rtl:rotate-180`, so it points inline-start-to-end under RTL), a `text-sm font-medium
text-apt-text` title and an optional `text-xs text-apt-text-muted` subtitle (both
truncate). `actions` are pinned to the right. The open body is separated by
`border-t border-apt-border px-3 py-3`. Focus ring `apt-gold/40`. No raw hex; no
`!important`. The chevron's rotation is animated with the `transition-transform`
class, and `motion-reduce:transition-none` drops the animation when the user prefers reduced motion.

## States

| State | Appearance change |
|---|---|
| collapsed | chevron points right; children unmounted |
| expanded | chevron rotated 90°; children shown under a top border |
| header focus | `focus-visible` ring on the toggle button |

## Accessibility

The pattern follows the [WAI-ARIA APG Disclosure pattern](https://www.w3.org/WAI/ARIA/apg/patterns/disclosure/). The header toggle is a real `<button>` carrying `aria-expanded` that reflects the
open state (**expose-expanded-state**), with a visible `focus-visible` ring. While the disclosure is open the button also carries `aria-controls` pointing at the body's `id` (**link-toggle-to-body**). As a
native `<button>`, the toggle is reachable via Tab and activatable via Enter or
Space without extra wiring (**toggle-on-header-click**). The `actions` slot sits
outside the toggle button, so its controls are independently reachable and do not
trigger the toggle.

## Conformance Test Vectors

| ID | Requirements | Input | Expected |
|---|---|---|---|
| T1 | toggle-on-header-click | click the header | children show, then hide |
| T2 | support-uncontrolled | `defaultOpen` only, no `onOpenChange`; click the header twice | children show after the first click and hide after the second |
| T3 | support-controlled | `open={false}` and an `onOpenChange` that ignores the call; click the header | callback fires once; children stay unmounted and `aria-expanded` stays `"false"` |
| T4 | rotate-chevron | open it | chevron gains `rotate-90` |
| T5 | actions-exempt-from-toggle | click a button in `actions` | disclosure state unchanged |
| T6 | mount-children-only-when-open | collapsed | children absent from the DOM |
| T7 | toggle-on-header-click | Enter/Space on the focused header | children show, then hide |
| T8 | expose-expanded-state | inspect the toggle button after opening and closing | `aria-expanded` matches the current open state |
| T9 | support-uncontrolled | `defaultOpen={true}` | children are mounted on first render and `aria-expanded` is `"true"` |
| T10 | support-controlled | `open={true}` with an `onOpenChange` that ignores the call | children are mounted and `aria-expanded` is `"true"` |
| T11 | on-open-change-uncontrolled | uncontrolled with an `onOpenChange` spy; click the header twice | spy is called with `true`, then `false`; children follow |
| T12 | link-toggle-to-body | open the disclosure | the toggle's `aria-controls` equals the body's `id` |
| T13 | rtl-chevron | render under `dir="rtl"`, collapsed | the chevron points left (it carries `rtl:rotate-180`); open, it points down (it carries `rotate-90`) |
| T14 | respect-reduced-motion | toggle the disclosure and inspect the chevron's classes (jsdom evaluates no media query) | the chevron carries `motion-reduce:transition-none`, so its transition is dropped under reduced motion |
## Edge Cases

- In controlled mode the component never writes internal state — the caller owns `open`.
- `actions` are rendered outside the toggle `<button>`, so a click there cannot bubble into a toggle.
- Title and subtitle both truncate to keep the header a single row.
- Because children unmount when collapsed (**mount-children-only-when-open**), any uncommitted state inside them — e.g. a half-filled form — is discarded when the section closes, and they start fresh when it reopens.

## Configuration
| Prop | Type | Default | Slot |
|---|---|---|---|
| `title` | `React.ReactNode` | required | Primary text in the toggle, truncated |
| `subtitle` | `React.ReactNode` | none | Secondary muted text under the title, truncated |
| `actions` | `React.ReactNode` | none | Trailing header controls, outside the toggle |
| `defaultOpen` | `boolean` | `false` | Initial state in uncontrolled mode |
| `open` | `boolean` | none | Controlled open state; when provided, the component never writes its own |
| `onOpenChange` | `(open: boolean) => void` | none | Called with the next value on every toggle |
| `className` | `string` | none | Extra classes on the container |
| `headerClassName` | `string` | none | Extra classes on the header row |
| `children` | `React.ReactNode` | required | Body, mounted only when open |

Export: `Disclosure`.
## Deep Linking

None: the source subscribes to no router and reads/writes no URL. Open/closed
state is either held internally (`internalOpen`) or fully controlled by the
host via `open`/`onOpenChange`.

## Localization

None applicable: the component contains no hardcoded user-facing strings.
`title`, `subtitle`, and `actions` are all supplied by the caller via props.

## Accessibility Options

| Option | Behavior |
|--------|----------|
| Reduce Motion | Not handled: the chevron's `transition-transform` runs unconditionally; the source has no `prefers-reduced-motion` check. |
| Increase Contrast | Depends on the `apt-*` design tokens (`apt-border`, `apt-surface`, `apt-text`, `apt-text-muted`); the component itself does no `prefers-contrast` handling. |
| Differentiate Without Color | The chevron's rotation (`rotate-90` when open) indicates state independent of color, and `aria-expanded` carries it for assistive technology. |

## Feature Flags

None: feature-gating a disclosure is not a concern of the component itself; a
consumer wraps it or omits it via its own app-level flag logic.

## Analytics

None: the source emits no analytics or telemetry. A consumer can attach one via
`onOpenChange`, which fires on every toggle in both controlled and uncontrolled mode (**on-open-change-uncontrolled**).

## Privacy

None: the component collects and transmits nothing; `children` is whatever the
caller passes in.

## Logging

None — a presentational primitive. Callers own any open/close telemetry.

## Platform Notes

- **SwiftUI**: `DisclosureGroup` already supplies its own chevron and an `isExpanded:` binding for controlled mode — use it directly, or build an equivalent with `@State` for toggle state and `.rotationEffect(.degrees(isOpen ? 90 : 0))` for the chevron.
- **Compose**: `var expanded by remember { mutableStateOf(false) }` for toggle state, a chevron `Icon` with `Modifier.rotate(if (expanded) 90f else 0f)`, and `if (expanded) { content() }` so the body unmounts when collapsed.
- **React/Web**: `packages/web/packages/ui/src/components/disclosure.tsx`. Uses lucide `ChevronRight` icon for the toggle chevron. Marked `"use client"` for Next.js server components. Respects Tailwind theme tokens (`apt-*` family). Header truncates rather than wrapping; verify responsive behavior via Playwright at 375 / 768 / 1440.
- **AppKit / UIKit**: AppKit — an `NSButton` with `bezelStyle = .disclosure`, adding or removing the content view on toggle. UIKit — a `UIButton` toggling by adding or removing the content view as an arranged subview of a `UIStackView`.
- **WinUI 3**: the stock `Expander` puts its chevron on the trailing edge and flips it 180°, keeps collapsed content in the visual tree, and its `Expanding`/`Collapsing` events don't carry controlled-mode intent — following it as-is breaks **rotate-chevron** and **mount-children-only-when-open**. Either re-template `Expander` (leading chevron, `RotateTransform` at 90°, content set to `null` when collapsed) or build a custom `ToggleButton` + `ContentPresenter` pair that sets `Content` to `null` on collapse.

## Reference Implementations

| Platform | Location | Conformance |
|----------|----------|-------------|
| web | `packages/web/packages/ui/src/components/disclosure.tsx` | confirmed (1.3.2) |

## Design Decisions

**Decision**: Support both controlled and uncontrolled open state, via an optional `open`/`onOpenChange` pair layered over an internal `useState`.
**Rationale**: Simple cases need no wiring; callers that must observe or drive the state can pass `open`/`onOpenChange` instead.
**Approved**: pending

**Decision**: Render `actions` outside the toggle `<button>`.
**Rationale**: Per-section buttons stay in the header without toggling the section, avoiding a surprise state change when a user clicks an action (principle of least astonishment).
**Approved**: pending

**Decision**: Unmount collapsed children instead of hiding them.
**Rationale**: Collapsed children leave the DOM so they hold no hidden tab stops; the trade-off is that any uncommitted state inside them resets each time the section closes (see Edge Cases).
**Approved**: pending

**Decision**: Implement the toggle as a hand-rolled `<button>` with conditional rendering rather than native `<details>`/`<summary>`.
**Rationale**: The component must support a fully controlled mode that reflects an external `open` prop without mutating internal state, and must unmount rather than hide its children when closed; native `<details>` ties its open state to the DOM `open` attribute and keeps collapsed content in the tree, which fights both requirements without extra imperative sync code.
**Approved**: pending

## Compliance

| Check | Status | Category |
|---|---|---|
| must-fully-support-screen-readers ([adc.guideline.implementing.accessibility.accessibility](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/3d970d6a-2d71-48f3-9f84-69c1d823d6e8)) | passed | Accessibility |
| must-support-keyboard-and-switch-control ([adc.guideline.implementing.accessibility.accessibility](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/3d970d6a-2d71-48f3-9f84-69c1d823d6e8)) | passed | Accessibility |
| should-use-dynamic-type-throughout ([adc.guideline.implementing.accessibility.dynamic-type](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/9dae85c5-85ff-4dd1-9bc4-5e923452dba8)) | partial | Accessibility |
| must-meet-wcag-aa-contrast ([adc.guideline.implementing.accessibility.accessibility](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/3d970d6a-2d71-48f3-9f84-69c1d823d6e8)) | partial | Accessibility |
| must-size-targets-for-accurate-input ([adc.guideline.implementing.ui.touch-click-targets](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/73b254b4-c611-434a-a9f4-67c8a7155576)) | partial | Accessibility |
| must-respect-reduced-motion ([adc.guideline.implementing.ui.animation-motion](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/9f13dbec-cecb-482b-824b-f7d3e341878a)) | passed | Accessibility |
| should-follow-wai-aria-authoring-practices ([adc.guideline.implementing.accessibility.accessibility](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/3d970d6a-2d71-48f3-9f84-69c1d823d6e8)) | partial | Accessibility |
| should-store-in-platform-resource-files ([adc.guideline.implementing.internationalization.localization](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/57cbdb9d-4cf7-4a39-bdd8-99d28be983ca)) | passed | Internationalization |
| must-make-user-facing-strings-localizable ([adc.guideline.implementing.internationalization.localization](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/57cbdb9d-4cf7-4a39-bdd8-99d28be983ca)) | passed | Internationalization |
| must-tolerate-text-expansion ([adc.guideline.implementing.internationalization.localization](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/57cbdb9d-4cf7-4a39-bdd8-99d28be983ca)) | failed | Internationalization |
| must-support-rtl-languages ([adc.guideline.implementing.internationalization.rtl-support](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/4cb7c242-3ade-4d59-9c74-67c1d5f9c107)) | passed | Internationalization |
| should-separate-ui-logic-and-data ([adc.principle.separation-of-concerns](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/1357be12-5a58-4143-a570-849c114770c5)) | passed | Best Practices |
| must-unit-test-business-logic ([adc.guideline.implementing.testing.testing](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/42220186-4305-45cd-8e7d-a8d1172b6fbd)) | passed | Best Practices |

Statuses rest on `packages/web/packages/ui/src/components/disclosure.tsx`. Passed: must-fully-support-screen-readers and must-support-keyboard-and-switch-control, because the toggle is a real `<button>` with `aria-expanded` and native keyboard semantics; must-respect-reduced-motion, because the chevron carries `motion-reduce:transition-none`; must-support-rtl-languages, because the collapsed chevron carries `rtl:rotate-180`. Partial: should-use-dynamic-type-throughout, because the `text-sm`/`text-xs` sizes scale but the header is a single truncating row; must-meet-wcag-aa-contrast, because the `apt-*` token values are not defined here; must-size-targets-for-accurate-input, because the toggle button's height comes from its text line only (the `py-2` padding is on the header row, not the button); should-follow-wai-aria-authoring-practices, because the title is not in a heading element (the toggle does carry `aria-controls` while open). Failed: must-tolerate-text-expansion, because `truncate` clips long titles and subtitles with no way for sighted users to read the rest. The passed internationalization checks rest on the consumer-supplied `title`/`subtitle`/`children` props. `should-separate-ui-logic-and-data` passes because a local `useState` with a toggle handler is the expected shape for a single-component primitive. `must-unit-test-business-logic` passes: `disclosure.test.tsx` covers T1-T14 with no skips (T14 asserts the reduced-motion utility class, since jsdom evaluates no media query). Before, it failed because the only name-matching test, `viewSourceDisclosure.test.tsx`, exercises a different component (`ViewSourceDisclosure`, [adhsdk.ingredient.ui.blocks.view-source-disclosure](cookbook:16e99364-8af3-40cb-beaf-d5a66a2fa2c0)), so no test exercises `disclosure.tsx`.
## Change History

| Version | Date | Author | Summary |
|---|---|---|---|
| 1.3.3 | 2027-01-01 | Mike Fullerton | Compliance cites guideline rules in place of the retired compliance checks |
| 1.3.2 | 2026-11-14 | Mike Fullerton | Added requirements and vectors for uncontrolled onOpenChange, reduced motion, RTL chevron, truncated-text availability, aria-controls and heading semantics, made T2/T3 concrete with new T9-T14, typed the props, added token roles and the APG reference, grounded each partial compliance row, and marked separation-of-concerns passed. |
| 1.3.1 | 2026-09-25 | Mike Fullerton | Added the Deep Linking, Localization, Accessibility Options, Feature Flags, Analytics and Privacy sections. Added best-practices compliance rows (separation-of-concerns: partial, unit-test-coverage: failed). |
| 1.3.0 | 2026-09-22 | Mike Fullerton | Lint pass: rename requirements to subject-only kebab-case and add expose-expanded-state; rewrite Compliance as linked catalog checks (Accessibility, Internationalization); fix SwiftUI/Compose/AppKit-UIKit/WinUI 3 platform notes; reformat Design Decisions and add native-controls and unmount-state-loss entries; add keyboard-toggle and aria-expanded test vectors and rephrase the controlled-mode vector; add child-state-loss edge case; document the chevron's transition and its reduced-motion gap in Appearance; drop the unobservable "no internal mutation" clause from the controlled-mode test vector; credit v1.1.0/v1.2.0 to the human author with AI assistance noted in each Summary |
| 1.2.0 | 2026-09-22 | Mike Fullerton | Revise Platform Notes: remove "Not applicable" phrasing from non-web bullets; sharpen guidance with concrete control names, properties, and XAML patterns (AI-assisted, Claude Haiku 4.5) |
| 1.1.0 | 2026-09-22 | Mike Fullerton | Expand Platform Notes to include all five required bullets with concrete platform-specific guidance; update status to review; fix domain URI (AI-assisted, Claude Haiku 4.5) |
| 1.0.0 | 2026-06-26 | Mike Fullerton | Initial draft |
