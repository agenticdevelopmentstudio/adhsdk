---
id: 00f63479-58b8-47e3-9ac7-7f1b944a5007
title: "Permission Toggles"
type: ingredient
version: 2.0.1
status: review
language: en
created: 2026-09-22
modified: 2027-01-01
author: Mike Fullerton
copyright: 2026 Mike Fullerton
license: MIT
summary: "Four-button toggle group for CRUD permissions, respecting parent capability ceilings."
platforms:
  - typescript
  - web
tags:
  - permissions
  - crud
  - toggle-group
depends-on: []
related: []
references:
  - https://developer.apple.com/design/human-interface-guidelines/accessibility
  - https://m3.material.io/foundations/accessible-design/accessibility-basics
approved-by: ""
approved-date: ""
---

# Permission Toggles

## Overview

A toggle button group for managing CRUD (Create, Read, Update, Delete) permissions. The component renders four independent toggle buttons, one for each permission type. When a parent permission context is provided, capabilities forbidden by the parent are rendered disabled and visually suppressed, preventing child permissions from exceeding parent permissions. The component emits permission changes via callback; a parent-blocked capability cannot be toggled (see **blocked-toggle-no-op**), and nothing it emits exceeds the parent, whatever `value` had (see **emits-within-parent**). The `Crud` type is an object with four boolean keys in the canonical order `create`, `read`, `update`, `delete`, which fixes the button order C, R, U, D.

## Behavioral Requirements

- **render-four-buttons**: The component MUST render exactly four toggle buttons, one for each CRUD capability (Create, Read, Update, Delete), but with `hideBlocked` (see **hide-blocked**).
- **hide-blocked**: With `hideBlocked`, a capability the `parent` disallows MUST NOT be rendered at all, for a screen that offers no more than the parent rather than showing what is out of reach.
- **enforce-parent-ceiling**: When a `parent` Crud value is provided, the component MUST prevent toggling any capability the parent disallows: the corresponding button MUST be rendered in a disabled state and MUST be visually suppressed (reduced opacity, `not-allowed` cursor), regardless of what `value` holds for that capability.
- **blocked-toggle-no-op**: Clicking a parent-blocked button MUST be a no-op: `onChange` MUST NOT be called for it and the capability MUST NOT be inverted.
- **emits-within-parent**: When a toggle emits, every capability other than the one toggled MUST pass through from `value` unchanged, save one that `parent` disallows, which MUST be off in what is emitted (`clampToParent`). Without a `parent` all of them pass through. What is shown and what is saved are then the same (see edge case "Value violates parent constraint before mount").
- **parent-optional**: When `parent` is omitted, every capability MUST be treated as unrestricted.
- **disabled-blocks-toggle**: When the `disabled` prop is true, toggling any button MUST have no effect and `onChange` MUST NOT be called.
- **toggle-on-click**: Clicking an enabled, unblocked button MUST invert the corresponding capability in the Crud value.
- **aria-pressed-reflects-on**: Each button MUST have an `aria-pressed` attribute that reflects the button's displayed `on` state (`value[key] && !blockedByParent`), not the raw `value[key]`. A capability blocked by the parent therefore reports `aria-pressed="false"` even when `value[key]` is `true`.
- **title-describes-action**: Each button MUST have a `title` attribute describing its action, built from the capability's raw key — `create`, `read`, `update`, or `delete` — never the single-letter label. When blocked by parent, the title MUST read "\<key\> is not permitted by the parent" (e.g. "create is not permitted by the parent"). When not blocked, the title MUST read "Enable \<key\>" or "Disable \<key\>" (e.g. "Enable create", "Disable read") based on current state.
- **group-role-and-label**: The container MUST have `role="group"` and an `aria-label` of `label`, by default "CRUD permissions", to announce the collection as a unified control group.
- **single-letter-labels**: Each button MUST display the single-letter label for its capability: C for Create, R for Read, U for Update, D for Delete.

## Appearance

- **Container**: Flex layout with horizontal direction, centered vertical alignment, 4px gap between buttons.
- **Button size**: 28×28px.
- **Border radius**: 6px.
- **Border width**: 1px.
- **Font**: weight 600 (semibold), size 12px.
- **Content alignment**: Label centered both horizontally and vertically within the button.
- **Transition**: Border, background, and text color animate on state change.

### Default (off) state colors:
- **Border**: `apt-border` token.
- **Background**: `apt-bg` token (full opacity).
- **Text**: `apt-text-muted` token.
- **Hover text**: `apt-text` token (brighter on hover).

### Enabled (on) state colors:
- **Border**: `apt-gold` token.
- **Background**: `apt-gold` token at 20% opacity.
- **Text**: `apt-gold-bright` token.

### Disabled or blocked state:
- **Cursor**: `not-allowed`.
- **Opacity**: 40% (0.4).
- **Hover text**: `apt-text-muted` (suppressed hover effect).

## States

| State | Appearance Change |
|-------|------------------|
| Off (default) | Muted text, neutral border and background. Hovering brightens text unless disabled. |
| On (enabled) | Gold border and semi-transparent gold background, bright gold text. |
| Disabled (global) | Reduced opacity (0.4), cursor-not-allowed. Hover effect suppressed. |
| Blocked by parent | Reduced opacity (0.4), cursor-not-allowed. Hover effect suppressed. Appears visually off regardless of value. |
| Focused | Receives focus via keyboard navigation. No special visual indicator in source; platform focus styles apply. |

## Accessibility

- **Role**: Each button is a standard `<button>` element. Container has `role="group"`.
- **Pressed state announcement**: Each button MUST use `aria-pressed` to announce whether the permission is enabled or disabled, per **aria-pressed-reflects-on** — the announced state follows the displayed `on` state, not the raw `value`.
- **Labels**: Each button has a visible single-letter label (C, R, U, D) and a `title` attribute providing context (see **title-describes-action**).
- **Keyboard navigation**: Buttons are focusable and activate on Space or Enter (native button behavior). A button that is disabled — globally or because the parent blocks it — uses the native `disabled` attribute, so it is also removed from the tab order; this is native `<button>` semantics, not a separate behavior of this component.
- **Group label**: The container's `aria-label="CRUD permissions"` announces the purpose of the group.
- **Disabled state announcement**: When a button is disabled (either globally or by parent), the native `disabled` attribute is what communicates unavailability to assistive technology — it marks the button as unavailable (it stays in the accessibility tree and is announced as unavailable) and removes it from the tab order. The reduced opacity and `not-allowed` cursor are visual-only cues for sighted users; they do not themselves communicate anything to assistive technology.
- **minimum-tap-target**: NEEDS REVIEW: Not implemented in source. Buttons are fixed at 28×28px with no mechanism to grow them; Apple HIG and Material Design 3 recommend touch targets of at least 44×44pt / 48×48dp respectively, and whether 28×28px is acceptable for this component or must grow to the platform minimum is undecided (see Design Decision "28×28px button size" for the tradeoff).
- **Color dependency**: On and off are distinguished by color alone (border, background and text color); the letter is the same in both states. Disabled or blocked buttons additionally differ in opacity and cursor, but an enabled on button and an enabled off button differ only by color.
- **Accessible name**: The accessible name of each button is its single letter (C, R, U, D); the `title` supplies only a description. Screen readers therefore announce, for example, "C, toggle button".
- **Focus indicator**: The source sets no custom focus style, so the browser's native focus ring applies to a focused button.

## Conformance Test Vectors

| ID | Requirements | Input | Expected |
|----|-------------|-------|----------|
| perm-001 | render-four-buttons | `value={create: false, read: false, update: false, delete: false}` | Four buttons rendered, labeled C, R, U, D. |
| perm-002 | toggle-on-click | `value={create: false, read: false, update: false, delete: false}`, user clicks C button | `onChange` called with `{create: true, read: false, update: false, delete: false}`. |
| perm-003 | aria-pressed-reflects-on | C button with `value.create === true`, no `parent` | Button has `aria-pressed="true"`. |
| perm-004 | aria-pressed-reflects-on | C button with `value.create === false`, no `parent` | Button has `aria-pressed="false"`. |
| perm-005 | title-describes-action | C button enabled, `value.create === false` | Title reads "Enable create". |
| perm-006 | title-describes-action | C button enabled, `value.create === true` | Title reads "Disable create". |
| perm-007 | enforce-parent-ceiling, blocked-toggle-no-op | `parent={create: false, read: true, update: true, delete: true}`, user clicks C button | Button is disabled. `onChange` not called. |
| perm-008 | emits-within-parent | `parent={create: false, read: true, update: true, delete: true}`, `value={create: true, read: true, update: true, delete: true}`, user clicks R button | `onChange` called with `{create: false, read: false, update: true, delete: true}`: `create`, which `parent` disallows, is off, and the clicked capability (`read`) is inverted. |
| perm-009 | enforce-parent-ceiling | `parent={create: false, read: true, update: true, delete: true}` | C button has the `disabled` attribute set (not focusable, not clickable) and renders in the blocked visual state. |
| perm-010 | title-describes-action | C button blocked by parent | Title reads "create is not permitted by the parent". |
| perm-011 | disabled-blocks-toggle | `disabled={true}`, user clicks any button | No button responds. `onChange` not called. |
| perm-012 | group-role-and-label | Component rendered | Container has `role="group"` and `aria-label="CRUD permissions"`. |
| perm-013 | single-letter-labels | Component rendered | Buttons display text content C, R, U, D. |
| perm-014 | aria-pressed-reflects-on | `parent={create: false, read: true, update: true, delete: true}`, `value.create === true` | C button has `aria-pressed="false"` — it reflects the displayed `on` state, not the raw `value.create`. |
| perm-015 | enforce-parent-ceiling | `parent={create: false, read: false, update: false, delete: false}` | All four buttons render disabled. No click produces an `onChange` call. |
| perm-016 | parent-optional | `parent` omitted (`undefined`), user clicks any button | Button is enabled; the capability toggles normally; `onChange` called with only that capability inverted. |
| perm-017 | disabled-blocks-toggle, enforce-parent-ceiling | `disabled={true}` and the C button is also blocked by parent | Button is disabled by both conditions; behavior is identical to either condition alone. `onChange` not called. |
| perm-018 | toggle-on-click | `value={create: false, read: false, update: false, delete: false}`, user clicks C three times in rapid succession | `onChange` called three times, once per click, each call reflecting the click-time value of `create`; no debouncing. |

## Edge Cases

- **Parent disallows all capabilities**: `parent={create: false, read: false, update: false, delete: false}`. All four buttons render disabled. User cannot enable any capability. `onChange` is never called. (perm-015)
- **Value violates parent constraint before mount**: `value={create: true, read: true, update: true, delete: true}` but `parent={create: false, read: true, update: true, delete: true}`. The component does not correct the value prop; it only prevents further violations via user interaction. The C button appears off due to the condition `on = value[key] && !blockedByParent`. The parent ceiling is enforced on what a toggle emits, not on render, so the first change drops what was above it: see **emits-within-parent**. (perm-008)
- **Parent is undefined**: When `parent` is not provided, all capabilities are treated as unrestricted. `blockedByParent` is false for all buttons. (perm-016)
- **Disabled and blocked simultaneously**: When `disabled={true}` and a capability is also `blockedByParent`, both conditions suppress the button. The behavior is identical to either condition alone. (perm-017)
- **Rapid clicks**: Clicking a button invokes `toggle()` synchronously, calling `onChange` immediately. Multiple rapid clicks generate multiple `onChange` calls without debouncing. (perm-018)
- **Unmount during transition**: The transition-colors CSS class applies to color changes. If the component unmounts, the transition is interrupted but causes no error.

## Configuration

| Option | Type | Default | Description |
|--------|------|---------|-------------|
| `value` | `Crud` (object with `create`, `read`, `update`, `delete` boolean keys, in that canonical order, which fixes the button order C, R, U, D) | Required | Current CRUD permission state. |
| `parent` | `Crud` (optional) | `undefined` | Parent/ceiling permissions. Capabilities forbidden by parent cannot be toggled on. |
| `disabled` | `boolean` | `false` | When true, all buttons are non-interactive. |
| `hideBlocked` | `boolean` | `false` | Leave out the capabilities `parent` forbids instead of rendering them disabled. |
| `label` | `string` | `"CRUD permissions"` | What the toggles are the permissions of, for a page with several. |
| `onChange` | `(next: Crud) => void` | Required | Callback invoked when user toggles a button. A parent-blocked capability cannot be toggled (see **blocked-toggle-no-op**); other capabilities in `value` are passed through, but for those `parent` disallows, which are off (see **emits-within-parent**). |

## Deep Linking

Not applicable: This component is a form control, not a navigable page or standalone feature.

## Localization

| String Key | Default (en) | Context |
|-----------|---------------|---------|
| `permissionToggles.group.label` | CRUD permissions | `aria-label` on the container `role="group"` that announces the whole control. |
| `permissionToggles.capability.create` | create | Localized capability name inserted into `{capability}` in the title strings. |
| `permissionToggles.capability.read` | read | Localized capability name inserted into `{capability}`. |
| `permissionToggles.capability.update` | update | Localized capability name inserted into `{capability}`. |
| `permissionToggles.capability.delete` | delete | Localized capability name inserted into `{capability}`. |
| `permissionToggles.title.enable` | Enable {capability} | Button `title` when the capability is off and not blocked; `{capability}` is the raw key (create/read/update/delete) in the source; a localized build SHOULD insert the capability name from the per-capability keys below. |
| `permissionToggles.title.disable` | Disable {capability} | Button `title` when the capability is on and not blocked. |
| `permissionToggles.title.blockedByParent` | {capability} is not permitted by the parent | Button `title` when the capability is blocked by `parent`. |

The single-letter labels (C, R, U, D) are standard CRUD abbreviations and are not translated. The `title` and `aria-label` strings above are hardcoded in English in the source and SHOULD be externalized to the keys above for a localized build.

## Accessibility Options

- **Reduce Motion**: The component applies a `transition-colors` animation when border, background, and text colors change. See Design Decision "Unconditional color transition". No `prefers-reduced-motion` handling exists in source; the transition runs unconditionally and is never suppressed for this preference.
- **Increase Contrast**: The default and enabled state colors (`apt-text-muted`, `apt-text`, `apt-gold`, `apt-gold-bright`) are defined by the design system's color tokens. If the design system provides high-contrast variants, the component inherits them via token substitution. The component itself does not implement contrast overrides.
- **Differentiate Without Color**: On vs. off is distinguished by color alone; the letter does not change. Only disabled or blocked buttons also differ by opacity and cursor. There is no non-color on-state cue (such as weight, fill or a check mark). An audit of the `apt-gold` vs. neutral color difference is recommended to confirm sufficient contrast and differentiation for users with color blindness.

## Feature Flags

Not implemented in source. The component has no built-in feature flag mechanism.

## Analytics

Not implemented in source. The component does not emit analytics events. Applications using the component SHOULD track `onChange` calls if analytics are needed.

## Privacy

- **Data collected**: None. The component does not collect, transmit, or log any data.
- **Storage**: None. The component does not persist any data.
- **Transmission**: None. No data leaves the component.
- **Retention**: Not applicable.

## Logging

Not implemented in source. The component does not emit console logs or structured logging.

## Platform Notes
- **SwiftUI**: Start with an `HStack` containing four `Toggle` elements with `.toggleStyle(.button)`, arranged horizontally with 4pt spacing, so pressed-state semantics come from the control itself. Bind each `Toggle` to a `Binding<Bool>` for its capability (for example `Binding(get:set:)` over the `Crud` value), since `.toggleStyle(.button)` needs a binding rather than a tap gesture. Parent constraint enforcement requires conditional logic to disable and visually suppress buttons. Use the `.disabled()` modifier and opacity control to suppress blocked capabilities.

- **Compose (Android/Kotlin)**: Start with a `Row` containing four `FilterChip` (or `IconToggleButton`) elements, both of which carry pressed/selected semantics natively. Use `Modifier.size(28.dp)` for button dimensions; note that Compose enforces a 48.dp minimum interactive size by default, so a 28.dp `FilterChip` or `IconToggleButton` either keeps that minimum (larger touch target, extra layout space) or opts out with `LocalMinimumInteractiveComponentSize`. Each button displays a single letter. Parent constraint enforcement requires state management and conditional `enabled` parameter. Use `alpha()` or `GraphicsLayer` to reduce opacity of blocked buttons. Accessibility via `semantics { contentDescription = ... }` and the chip's built-in `ToggleableRole`.

- **React/Web**: Source is a functional React component using TypeScript. Uses `cn()` utility for conditional Tailwind class application. Renders a `<div>` container with a `<button>` element for each CRUD capability. Event handling via `onClick` and native button `disabled` attribute. Styling via Tailwind CSS classes with design system color tokens (`apt-gold`, `apt-border`, `apt-bg`, `apt-text-muted`, `apt-text`, `apt-gold-bright`). No external component dependencies beyond the `cn()` utility and the `crud.ts` module that exports `CRUD_KEYS`, `CRUD_LETTER`, and types.

- **AppKit / UIKit**: Use `NSStackView` (macOS) or `UIStackView` (iOS) with `distribution = .fillEqually` and `spacing = 4`. Add four buttons that toggle: `NSButton` with `setButtonType(.pushOnPushOff)` on macOS, and `UIButton` with `changesSelectionAsPrimaryAction = true` on iOS (a plain `NSButton` or `UIButton` does not keep a toggled state). Size each button to 28×28pt. Parent constraint enforcement requires delegate or closure callbacks to validate state changes and disable buttons conditionally. Use `isEnabled` and `alphaValue` / `alpha` to reflect disabled/blocked state.

- **WinUI 3**: Start with a `StackPanel` with `Orientation="Horizontal"` and `Spacing="4"`. Add four `ToggleButton` elements, which carry `IsChecked`/pressed-state semantics natively. Set each button's `Width="28"` and `Height="28"`. Define a `ControlTemplate` or use `VisualStateManager` to apply styling for Off, On, Disabled, and BlockedByParent states. Parent constraint enforcement requires a `Command` or `Click` event handler to validate changes and set `IsEnabled="False"` for blocked buttons. Use `Foreground` and `BorderBrush` bindings to swap color tokens for on/off states.
## Reference Implementations

| Platform | Location | Conformance |
|----------|----------|-------------|
| web | `packages/web/packages/ui/src/components/permission-toggles.tsx` | confirmed (1.2.0) |

## Design Decisions

**Decision**: The component does not validate or correct the `value` prop against `parent` on mount. Enforcement occurs during user interaction, in the `toggle()` function, for the whole value it emits (see **emits-within-parent**).
**Rationale**: If `value` violates `parent` on initial render, the button will appear off (due to the `on = value[key] && !blockedByParent` calculation) but the component does not emit a corrected value. This design assumes the caller is responsible for providing a valid initial state; a stricter design would validate on mount and call `onChange` with a corrected value, but this design trusts the caller.
**Approved**: pending

**Decision**: The button size is fixed at 28×28px rather than the 44×44pt (Apple HIG) / 48×48dp (Material Design 3) recommended minimum touch target.
**Rationale**: The component prioritizes space efficiency and density in permission matrices or settings panels where multiple toggles are presented in a compact grid (e.g., a settings table). This is acceptable in that context but not suitable for standalone buttons or contexts where users have dexterity limitations. Implementations should confirm this size against their own accessibility audit and use case.
**Approved**: pending

**Decision**: Blocked capabilities are rendered disabled and visually suppressed (opacity: 0.4) rather than hidden.
**Rationale**: This lets sighted mouse users see what permissions exist and, through the `title` tooltip, why one cannot be enabled. The reason is not reachable by keyboard or touch users: a native `disabled` button leaves the tab order and `title` tooltips do not show on touch. Hiding blocked buttons would require less space but would sacrifice discoverability of the permission structure.
**Approved**: pending

**Decision**: The `onChange` callback is invoked synchronously during the click handler, with no debouncing, throttling, or asynchronous state updates.
**Rationale**: Rapid clicks generate rapid emissions by design; applications that need to batch or debounce permission changes should do so in their own state management, keeping this component simple and predictable.
**Approved**: pending

**Decision**: Capabilities are abbreviated to single-letter labels (C, R, U, D) rather than full words.
**Rationale**: This minimizes visual space and assumes the user understands CRUD as a standard concept in permission modeling. Full-text labels (Create, Read, Update, Delete) would require more space and, unlike the letters, would need translation.
**Approved**: pending

**Decision**: Unconditional color transition — the `transition-colors` class animates border, background, and text color on every state change, with no check of `prefers-reduced-motion` (or the platform equivalent).
**Rationale**: The transition is a color-only change with no motion or translation, which may already be acceptable under reduced-motion guidance; this has not been decided, and the source provides no mechanism to suppress the transition either way.
**Approved**: pending

## Compliance

| Check | Status | Category |
|-------|--------|----------|
| must-fully-support-screen-readers ([adc.guideline.implementing.accessibility.accessibility](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/3d970d6a-2d71-48f3-9f84-69c1d823d6e8)) | partial | Accessibility |
| must-support-keyboard-and-switch-control ([adc.guideline.implementing.accessibility.accessibility](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/3d970d6a-2d71-48f3-9f84-69c1d823d6e8)) | partial | Accessibility |
| must-meet-wcag-aa-contrast ([adc.guideline.implementing.accessibility.accessibility](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/3d970d6a-2d71-48f3-9f84-69c1d823d6e8)) | partial | Accessibility |
| must-size-targets-for-accurate-input ([adc.guideline.implementing.ui.touch-click-targets](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/73b254b4-c611-434a-a9f4-67c8a7155576)) | failed | Accessibility |
| must-respect-reduced-motion ([adc.guideline.implementing.ui.animation-motion](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/9f13dbec-cecb-482b-824b-f7d3e341878a)) | failed | Accessibility |
| should-follow-wai-aria-authoring-practices ([adc.guideline.implementing.accessibility.accessibility](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/3d970d6a-2d71-48f3-9f84-69c1d823d6e8)) | passed | Accessibility |
| should-store-in-platform-resource-files ([adc.guideline.implementing.internationalization.localization](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/57cbdb9d-4cf7-4a39-bdd8-99d28be983ca)) | failed | Internationalization |
| must-make-user-facing-strings-localizable ([adc.guideline.implementing.internationalization.localization](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/57cbdb9d-4cf7-4a39-bdd8-99d28be983ca)) | failed | Internationalization |
| should-separate-ui-logic-and-data ([adc.principle.separation-of-concerns](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/1357be12-5a58-4143-a570-849c114770c5)) | partial | Best Practices |
| must-unit-test-business-logic ([adc.guideline.implementing.testing.testing](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/42220186-4305-45cd-8e7d-a8d1172b6fbd)) | passed | Best Practices |

Statuses rest on the source's DOM output:

- should-follow-wai-aria-authoring-practices: passed. Native `<button>` elements, `role="group"` and `aria-pressed` give correct roles and states with no custom ARIA.
- must-support-keyboard-and-switch-control: partial. Buttons are focusable and activate on Space or Enter, but the source sets no custom focus style (the native focus ring applies) and no requirement guarantees a visible focus indicator.
- must-fully-support-screen-readers: partial. Accessible names are single letters.
- must-meet-wcag-aa-contrast: partial. Color-token contrast values are set by the design system, which this recipe cannot fully verify.
- must-size-targets-for-accurate-input: failed. The fixed 28×28px button size is below the 44×44pt minimum.
- must-respect-reduced-motion: failed. `transition-colors` is applied unconditionally with no `prefers-reduced-motion` check.
- should-store-in-platform-resource-files, must-make-user-facing-strings-localizable: failed. The `title` and `aria-label` strings are hardcoded English literals with no localization mechanism.
- should-separate-ui-logic-and-data: partial. The parent check (`if (parent && !parent[key]) return`) is computed inline inside the `toggle()` handler rather than in an extracted helper.
- must-unit-test-business-logic: passed. `permissionToggles.test.tsx` asserts on value reflection, toggle emission, parent-forbidden blocking and `disabled` behavior.
## Change History

| Version | Date | Author | Summary |
|---------|------|--------|---------|
| 2.0.1 | 2027-01-01 | Mike Fullerton | Compliance cites guideline rules in place of the retired compliance checks |
| 2.0.0 | 2026-12-31 | Mike Fullerton | A change emits nothing above the parent, whatever the value had (tenant isolation phase 27) |
| 1.2.0 | 2026-12-26 | Mike Fullerton | hideBlocked leaves out what the parent forbids; label names what the toggles are of |
| 1.1.3 | 2026-11-14 | Mike Fullerton | Renamed clamp-emitted-values to blocked-toggle-no-op with separate pass-through-other-keys and parent-optional requirements, corrected the disabled-state and color-dependency claims, added the Crud definition, capability name keys, HIG and M3 references, native toggle controls, platform note order and a line-per-check compliance note. |
| 1.1.2 | 2026-09-25 | Mike Fullerton | Added best-practices compliance rows (separation-of-concerns: partial, unit-test-coverage: passed). |
| 1.1.1 | 2026-09-24 | Mike Fullerton | Phase 6 lint: re-audited open-question markers against the marker rules; kept markers are one-line named bullets. |
| 1.1.0 | 2026-09-22 | Mike Fullerton | Lint pass: renamed requirements to subject-only kebab-case; corrected the title-text token to the raw capability key instead of the letter; made aria-pressed's relationship to the displayed `on` state explicit with a new test vector; corrected clamp-emitted-values to describe the actual (per-key, not whole-object) clamp scope and rewrote its test vector to check the onChange payload; merged the redundant blocked-capability-visual requirement into enforce-parent-ceiling and changed its test vector to assert observable state instead of a CSS opacity value; converted Compliance and Localization to the required table formats; reformatted Design Decisions into Decision/Rationale/Approved form and resolved the tap-target-size and reduced-motion gaps into it, keeping one review marker per gap in Accessibility Options; rewrote Appearance in px values and moved Tailwind class names into the React/Web platform note; named a single native toggle control per platform in Platform Notes; corrected the claim that opacity/cursor communicate unavailability to assistive technology; and added conformance test vectors for the previously untested edge cases. |
| 1.0.1 | 2026-09-22 | Mike Fullerton | Revision pass: clarify Reduce Motion gap, fold Compliance concerns into earlier sections |
| 1.0.0 | 2026-09-22 | Mike Fullerton | Initial creation |
