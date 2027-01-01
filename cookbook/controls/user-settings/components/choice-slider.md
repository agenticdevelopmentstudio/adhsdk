---
id: 6f7c9bb6-b6fe-479a-9dbc-3ff174f7fed2
title: "Choice Slider"
type: ingredient
version: 1.3.4
status: review
language: en
created: 2026-09-22
modified: 2027-01-01
author: Mike Fullerton
copyright: 2026 Mike Fullerton
license: MIT
summary: "A slider control that selects from a discrete set of labeled choices."
platforms:
  - typescript
  - web
tags:
  - form-input
  - selection-control
depends-on: []
related: []
references: []
approved-by: ""
approved-date: ""
---

# Choice Slider

## Overview

A choice slider is a slider control that lets users select one value from a discrete set of labeled options. It's useful when presenting 3–7 mutually exclusive choices where the options have a natural order and occupy limited space. Unlike a dropdown or radio buttons, the slider makes all choices immediately visible and suggests progression or spectrum. The component combines a discrete range/slider control with a label, caption showing the current selection, and optional hint text.

## Behavioral Requirements

- **accept-choice-array**: Component MUST accept an ordered collection of `Choice<T>` objects, each with a `value` property (string or number) and a `label` property (presentable content, e.g. text or a small view).
- **maintain-value-in-range**: When the `value` prop is passed, the component MUST find the matching choice by value and position the control at its index. If no match is found, it MUST default to the first choice (index 0), and a development build SHOULD warn that `value` matches no choice. The reference implementation does not warn yet.
- **fire-change-callback**: When the user changes the selection, the component MUST call the `onChange` callback with the `value` property of the newly selected choice, not the index.
- **display-current-label**: The component MUST display the `label` of the currently selected choice.
- **render-discrete-control**: The component MUST render a native discrete range/slider control with exactly `choices.length` selectable positions (one per choice), so only one choice can be selected at a time.
- **respect-disabled-state**: When the `disabled` prop is true, the control MUST be disabled, preventing user interaction.
- **render-label**: If a `label` prop is provided, the component MUST render it and MUST associate it with the control (e.g. a native label-for-control association) so assistive technology can read it as the control's accessible name.
- **render-hint**: If a `hint` prop is provided, the component MUST render it as additional descriptive text below the control.
- **custom-styling**: The component MAY accept a platform-appropriate styling hook (e.g. a `className` on web) and apply it to the root container alongside the component's required base style classes.
- **custom-id**: If an identifier (e.g. an `id` prop on web) is provided, the component MUST use it for the control. Otherwise, it MUST generate a unique identifier internally.
- **aria-valuetext**: The control MUST expose the selected choice's label to assistive technology as its value text, so a screen reader announces the label and not the index. The reference implementation does not do this; it is non-conforming.
- **accessible-name**: The control MUST have an accessible name even when `label` is omitted. The reference implementation sets none in that case; it is non-conforming.
## Appearance

- **Container**: A grouping element that wraps the label, slider, caption and hint. On web it carries the classes `aws-field` and `aws-field--choice-slider` (see the React/Web Platform Note).
- **Label**: When present, shown above the slider and using the platform's default label text color and size.
- **Slider**: The discrete slider control, wrapped together with the caption. Its look is the platform's native slider.
- **Caption**: Displays the selected choice's label, next to or below the slider. Its layout is set by the platform's styling, not by this recipe.
- **Hint**: Shown below the slider when present, as a paragraph of descriptive text.
## States

| State | Appearance change |
|-------|------------------|
| Default | The slider is interactive; the caption displays the current choice label. |
| Disabled | The slider is disabled and ignores pointer and keyboard input, drawn in the platform's disabled style. |
| Focused | The slider has keyboard focus and shows the platform's default focus indicator. |
## Accessibility

- **Role**: The control MUST have the platform's slider role (on web, the implicit ARIA role `slider` of the range input).
- **Labeling**: If a `label` prop is provided, it MUST be associated with the control (on web, `<label htmlFor={fieldId}>`, where `fieldId` is the `id` prop or the `useId()` fallback). When `label` is omitted, the control MUST still have an accessible name (see **accessible-name**).
- **Keyboard support**: The control MUST support arrow key navigation (left/right to decrease/increase value) per the platform's slider behavior. No additional keyboard handling is required.
- **Screen reader announcement**: The control MUST expose the selected choice's label as its value text (see **aria-valuetext**), so assistive technology announces the label and not the choice index.
- **Touch target size**: The slider thumb's hit area MUST be at least 24×24 CSS px (WCAG 2.5.8 Target Size Minimum). An implementation MUST keep the platform's native thumb, MUST tint it using the `--aws-accent` token, and SHOULD enlarge the hit area with padding if the platform's native default falls short.
- **Known gaps**: The reference implementation (`ChoiceSlider.tsx`, `styles.css`) does not meet three of the items above. It sets no `aria-label`, `aria-labelledby` or `title` when `label` is omitted, so the slider has no accessible name. It sets no `aria-valuetext`, so assistive technology announces the index (`0` through `choices.length - 1`); the caption is a sibling of the input and is not related to it by `aria-describedby` or `aria-labelledby`. It declares no thumb size, so the thumb is the browser's native size, which varies and may be under 24×24 CSS px. These are the reasons for the `partial` compliance rows.
## Conformance Test Vectors

| ID | Requirements | Input | Expected |
|----|-------------|-------|----------|
| choice-slider-001 | accept-choice-array, display-current-label | choices = [{value: "a", label: "Option A"}, {value: "b", label: "Option B"}], value = "a" | Component renders without error; caption displays "Option A" |
| choice-slider-002 | maintain-value-in-range | value = "b", choices = [{value: "a", label: "A"}, {value: "b", label: "B"}, {value: "c", label: "C"}] | Slider positioned at index 1; caption displays "B" |
| choice-slider-003 | maintain-value-in-range | value = "unknown", choices = [{value: "a", label: "A"}, {value: "b", label: "B"}] | Slider positioned at index 0; caption displays "A" (first choice is default) |
| choice-slider-004 | fire-change-callback | Slider moved from index 0 to index 1, choices = [{value: "opt-1", ...}, {value: "opt-2", ...}] | onChange called once with argument "opt-2" |
| choice-slider-005 | display-current-label | value = "c", choices = [{value: "a", label: "Label A"}, {value: "b", label: "Label B"}, {value: "c", label: "Label C"}] | Caption element displays text "Label C" |
| choice-slider-006 | render-discrete-control | choices.length = 5 | Range input has min="0", max="4", step="1" |
| choice-slider-007 | respect-disabled-state | disabled = true | Range input element has disabled attribute; user cannot interact with slider |
| choice-slider-008 | render-label | label = "Select preference" | Label element rendered with htmlFor pointing to range input id |
| choice-slider-009 | render-hint | hint = "Choose your preferred option" | Hint text rendered in paragraph with class aws-field__hint |
| choice-slider-010 | custom-id | id = "my-slider" | Range input has id="my-slider" |
| choice-slider-011 | render-discrete-control, edge case: Empty choices array | choices = [] | Range input renders inert with min="0", max="0"; caption is empty; onChange is never invoked |
| choice-slider-012 | maintain-value-in-range, edge case: Single choice | choices = [{value: "only", label: "Only Option"}], value = "only" | Range input has min="0", max="0" (slider cannot move); caption displays "Only Option" |
| choice-slider-013 | fire-change-callback; Keyboard support (Accessibility) | choices = [{value: "a", label: "A"}, {value: "b", label: "B"}, {value: "c", label: "C"}], value = "a", input focused, ArrowRight pressed once | Slider moves to index 1; onChange called once with argument "b" |
| choice-slider-014 | maintain-value-in-range, edge case: Number vs. string values | choices = [{value: 1, label: "One"}, {value: 2, label: "Two"}], value = "1" (string) | Strict-equality match fails against both entries; slider positioned at index 0; caption displays "One" |
| choice-slider-015 | fire-change-callback, edge case: onChange called during render | choices = [{value: "a", label: "A"}, {value: "b", label: "B"}], component re-rendered with a new `value` prop and no user interaction | onChange is not invoked |
| choice-slider-016 | accessible-name | `label` omitted, `choices` non-empty | The slider has a non-empty accessible name. The reference implementation fails this vector. |
| choice-slider-017 | aria-valuetext | choices = [{value: "a", label: "Small"}, {value: "b", label: "Large"}], value = "b" | The slider's exposed value text is "Large", not "1". The reference implementation fails this vector. |
| choice-slider-018 | Touch target size (Accessibility) | Any non-empty `choices` | The slider thumb's hit area is at least 24×24 CSS px. The reference implementation fails this vector in browsers whose native thumb is smaller. |
| choice-slider-019 | maintain-value-in-range | `value` matches no choice in a development build | The first choice is selected and a warning is emitted. The reference implementation selects the first choice but emits no warning. |
## Edge Cases

- **Empty choices array**: `choices: Choice<T>[]` accepts an empty array. The component MUST render an inert slider (`min="0"`, `max="0"`) with an empty caption, MUST NOT throw, and MUST NOT invoke `onChange`. The reference implementation clamps `max` with `Math.max(0, choices.length - 1)`, so it meets this.
- **Single choice**: If `choices.length === 1`, the slider has `max="0"`, preventing any slider movement. The single choice is always selected and displayed. A single choice MUST render as an inert slider.
- **Null or undefined value prop**: When `value` is undefined, `findIndex` returns -1, and `Math.max(0, -1)` yields 0, so the first choice is selected. The component MUST select the first choice in this case.
- **Null or undefined label or hint**: If `label` is falsy, the label element MUST NOT be rendered. If `hint` is falsy, the hint paragraph MUST NOT be rendered.
- **Number vs. string values**: The component compares `c.value === value` without type conversion. If choices contain numeric values but `value` is a string (or vice versa), the comparison fails and the first choice is selected. The component MUST NOT coerce types.
- **onChange called during render**: The `onChange` callback is only called in response to the `input` event on the range element. It MUST NOT be called during render or on prop changes.
## Configuration

| Option | Type | Default | Description |
|--------|------|---------|-------------|
| `label` | ReactNode | undefined | Optional label text or element displayed above the slider. |
| `hint` | ReactNode | undefined | Optional hint text or element displayed below the slider. |
| `value` | `T` (`T extends string \| number`) | (required) | The currently selected choice value. SHOULD match one of the choice values; if no match is found, the component falls back to the first choice rather than erroring (see **maintain-value-in-range**). |
| `onChange` | `(value: T) => void` | (required) | Callback invoked with the selected choice's value when the slider moves. |
| `choices` | `Choice<T>[]` | (required) | Array of selectable options. Each choice has a `value` and `label`. |
| `disabled` | boolean | false | When true, slider interaction is disabled. |
| `className` | string | undefined | Optional additional CSS class(es) to apply to the root container. |
| `id` | string | (auto-generated) | Optional custom ID for the range input. If omitted, a unique ID is generated via `useId()`. |

## Deep Linking

Not applicable: Component is a form field, not a routable page.

## Localization

Not applicable: Component does not manage translatable strings. The `label`, `hint`, and choice `label` properties are provided by the consumer; localization is the consumer's responsibility.

## Accessibility Options

The component responds to accessibility display options through browser defaults and CSS framework styling:

- **Reduce Motion**: The browser's range input may use default animations for thumb movement. The source component adds no custom animation; browser and CSS framework Reduce Motion handling applies to the range input and caption.
- **Increase Contrast**: The browser's range input appearance and the CSS framework (via `aws-slider__input` and `aws-slider__caption` classes) respond to platform contrast settings. The component does not apply specific contrast overrides beyond framework defaults.
- **Differentiate Without Color**: Selection is conveyed via the slider thumb position and the visible caption label text, not color alone. The caption provides text-based indication independent of visual position.

## Feature Flags

Not applicable: Component is a library ingredient, not a feature behind a flag.

## Analytics

Not applicable: Component does not emit analytics events. Event tracking is the consumer's responsibility via the `onChange` callback.

## Privacy

Not applicable: Component does not collect, store, or transmit user data.

## Logging

Not applicable: Component does not perform logging. Debugging is handled via the platform's standard developer tooling (e.g. React DevTools on web).

## Platform Notes

- **SwiftUI**: Implement using `Slider(value:in:step:)` with `value` bound to a `Double` that is rounded to `Int` on read (`in: 0...Double(max(0, choices.count - 1))`, `step: 1`; when `choices.count <= 1` render the slider inert with `.disabled(true)`, since a zero-width range is invalid). Track the rounded index in state and derive the current choice from it. Render the current choice's label in a `Text` view, and lay out label + control + caption + hint in a `VStack` (or `LabeledContent` for the label association). Disabled state via `.disabled(isDisabled)` modifier. Set `.accessibilityValue` to the current choice's label so VoiceOver announces the label (see **aria-valuetext**).

- **Compose**: Use `Slider` composable with `value`, `onValueChange`, `valueRange = 0f..maxOf(0, choices.size - 1).toFloat()`, and `steps = maxOf(0, choices.size - 2)` to enforce discrete steps; when `choices.size <= 1` the range is degenerate (`0f..0f`), so render the slider disabled/inert rather than passing a negative `steps` value. Convert the `value` to `Int` to index into the choices array. Render the current choice label in a `Text` composable. Apply `enabled` parameter to the slider for the disabled state. Use `Modifier.padding()` and `Modifier.fillMaxWidth()` for spacing and layout.

- **React/Web**: Implement as in the source using an HTML `<input type="range">` element with `min="0"`, `max={Math.max(0, choices.length - 1)}`, and `step="1"`, wrapped in a container. Bind `value={currentIndex}` and call `onChange` with `choices[newIndex].value` on the input's `input`/`onChange` event. Associate an optional `label` with the input via `<label htmlFor={fieldId}>`, where `fieldId` is the `id` prop or a `useId()` fallback. Accept `label` and `hint` as `ReactNode` for flexibility. Set `aria-valuetext` to the current choice's label, and give the input an accessible name (for example `aria-label`) when `label` is omitted. Style using CSS classes (`aws-field`, `aws-field--choice-slider`, `aws-slider`, `aws-slider__input`, `aws-slider__caption`, `aws-field__hint`).

- **AppKit / UIKit**: On macOS, use `NSSlider` with `minValue = 0`, `maxValue = max(0, choices.count - 1)`, `numberOfTickMarks = choices.count`, and `allowsTickMarkValuesOnly = true` to enforce discrete steps (`NSSlider` has no `isIntegral` property, so tick-mark snapping alone provides the discreteness). Add an `NSTextField` to display the current choice label. On iOS, `UISlider` does not support discrete steps natively; round `value` to the nearest integer in the `.valueChanged` action and call `setValue(_:animated:)` to snap the thumb back to that rounded position. When `choices.count <= 1`, disable the slider on both platforms (`isEnabled = false`). For iOS, a segmented control (`UISegmentedControl`) may be more appropriate if screen space permits.

- **WinUI 3**: Use `Slider` control with `Minimum = 0`, `Maximum = Math.Max(0, choices.Count - 1)`, `StepFrequency = 1`, and `SnapsTo = SnapsTo.StepValues` to enforce discrete stepping (`SnapPointsType.MandatoryWithinRange` belongs to `ScrollViewer`, not `Slider`). Bind the slider's `Value` to an index variable. Use a `TextBlock` to display the current choice's label. Apply `IsEnabled` binding for the disabled state, and set `IsEnabled = false` when `choices.Count <= 1`. Use `StackPanel` for layout (label, slider, caption, hint). Localization of the `label`/`hint`/choice labels is the consumer's responsibility, consistent with the Localization section — do not resource them with `x:Uid`/RESX inside this control.

## Reference Implementations

| Platform | Location | Conformance |
|----------|----------|-------------|
| web | `packages/web/packages/controls/src/user-settings/components/ChoiceSlider.tsx` | confirmed (1.3.3) |

## Design Decisions

- **Decision**: The control's positioning is index-based (0 to `choices.length - 1`) while the `onChange` callback exposes the selected choice's `value`, not its index.
  **Rationale**: This decouples choice order from choice identity, so callers can reorder choices without breaking `onChange` handling, at the cost of an index → value translation that is not explicit in the prop types.
  **Approved**: pending

- **Decision**: When `value` does not match any choice, the component selects the first choice (index 0) rather than throwing or rendering nothing; no dev-time warning is logged today.
  **Rationale**: This fail-safe avoids undefined rendering for an invalid `value`, at the cost of silently masking a caller error. To limit that cost, a development build SHOULD warn when `value` matches no choice (see **maintain-value-in-range**); the reference implementation does not yet. See **maintain-value-in-range** and the Configuration section's `value` entry, which record this as the single, non-contradictory contract.
  **Approved**: pending

- **Decision**: `value` is matched against `choice.value` using strict equality (`===`); no type coercion is performed between string and number values.
  **Rationale**: Preserves type safety and predictable matching, at the cost of surprising a caller who mixes numeric and string choice values across renders.
  **Approved**: pending

- **Decision**: When `disabled` is true, only the range control receives the `disabled` attribute; the label and hint continue to render as normal, non-disabled elements.
  **Rationale**: Matches standard HTML form behavior, where disabling an input does not implicitly disable its associated label. Consumers should not expect clicking the label to focus the now-disabled control.
  **Approved**: pending
## Compliance

| Check | Status | Category |
|-------|--------|----------|
| must-fully-support-screen-readers ([adc.guideline.implementing.accessibility.accessibility](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/3d970d6a-2d71-48f3-9f84-69c1d823d6e8)) | partial | Accessibility |
| must-support-keyboard-and-switch-control ([adc.guideline.implementing.accessibility.accessibility](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/3d970d6a-2d71-48f3-9f84-69c1d823d6e8)) | passed | Accessibility |
| should-follow-wai-aria-authoring-practices ([adc.guideline.implementing.accessibility.accessibility](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/3d970d6a-2d71-48f3-9f84-69c1d823d6e8)) | passed | Accessibility |
| must-size-targets-for-accurate-input ([adc.guideline.implementing.ui.touch-click-targets](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/73b254b4-c611-434a-a9f4-67c8a7155576)) | partial | Accessibility |
| must-meet-wcag-aa-contrast ([adc.guideline.implementing.accessibility.accessibility](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/3d970d6a-2d71-48f3-9f84-69c1d823d6e8)) | partial | Accessibility |
| should-use-dynamic-type-throughout ([adc.guideline.implementing.accessibility.dynamic-type](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/9dae85c5-85ff-4dd1-9bc4-5e923452dba8)) | passed | Accessibility |
| must-make-user-facing-strings-localizable ([adc.guideline.implementing.internationalization.localization](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/57cbdb9d-4cf7-4a39-bdd8-99d28be983ca)) | passed | Internationalization |
| must-tolerate-text-expansion ([adc.guideline.implementing.internationalization.localization](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/57cbdb9d-4cf7-4a39-bdd8-99d28be983ca)) | partial | Internationalization |
| must-support-full-unicode ([adc.guideline.implementing.internationalization.localization](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/57cbdb9d-4cf7-4a39-bdd8-99d28be983ca)) | passed | Internationalization |
| should-separate-ui-logic-and-data ([adc.principle.separation-of-concerns](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/1357be12-5a58-4143-a570-849c114770c5)) | passed | Best Practices |
| must-unit-test-business-logic ([adc.guideline.implementing.testing.testing](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/42220186-4305-45cd-8e7d-a8d1172b6fbd)) | passed | Best Practices |

Statuses rest on `ChoiceSlider.tsx` and `styles.css`:

- **must-support-keyboard-and-switch-control**, **should-follow-wai-aria-authoring-practices** and **should-use-dynamic-type-throughout** pass: the native `<input type="range">` gives keyboard operability, an implicit `slider` role and a native `<label>` association, and the `rem` font sizes in `styles.css` scale with the browser's root font size.
- **must-fully-support-screen-readers** is `partial`: no `aria-valuetext` (see **aria-valuetext**) and no fallback accessible name when `label` is omitted (see **accessible-name**).
- **must-size-targets-for-accurate-input** is `partial`: the thumb size is unset, so the native size applies (see the Accessibility section's "Known gaps").
- **must-meet-wcag-aa-contrast** is `partial`: the colors come from the theme-driven `--aws-accent`, `--aws-border` and `--aws-text-muted` tokens, and the source cannot guarantee contrast from its CSS alone.
- **must-tolerate-text-expansion** is `partial`: the flex layout has no explicit overflow handling verified for very long translated labels.
- **must-make-user-facing-strings-localizable** and **must-support-full-unicode** pass: label, hint and choice labels pass through as opaque `ReactNode` or string content.
- **should-separate-ui-logic-and-data** passes: the only business logic, mapping the range input's index to a `choices` entry and clamping an out-of-range `value` to the first choice, is one self-contained block with no presentation or data-layer coupling.
- **must-unit-test-business-logic** passes: `components.test.tsx`'s `ChoiceSlider` suite drives the range input and checks both the emitted value and the displayed caption.
## Change History

| Version | Date | Author | Summary |
|---------|------|--------|---------|
| 1.3.4 | 2027-01-01 | Mike Fullerton | Compliance cites guideline rules in place of the retired compliance checks |
| 1.3.3 | 2026-11-14 | Mike Fullerton | Added aria-valuetext, accessible-name and dev-warning requirements with Known gaps and vectors, typed value and onChange as T, raised render-hint and custom-id to MUST, restated edge cases as rules, made Appearance and States platform-neutral, added clamp and inert rules to every platform note, and split the compliance prose into bullets. |
| 1.3.2 | 2026-09-25 | Mike Fullerton | Wrapped Choice<T>[] in code span; added best-practices compliance rows. |
| 1.3.1 | 2026-09-24 | Mike Fullerton | Phase 6 lint: re-audited open-question markers against the marker rules; kept markers are one-line named bullets. |
| 1.3.0 | 2026-09-22 | Mike Fullerton | Lint pass: behavioral requirements restated platform-neutral and renamed to subject-only kebab-case, with render-label promoted to MUST; value-match contract contradiction between Configuration and requirements resolved to the documented fallback; Design Decisions reformatted to Decision/Rationale/Approved; Compliance table added; Edge Cases narration replaced with observable behavior and new test vectors added for empty/single choice, keyboard input, type mismatch, and prop-only updates; Platform Notes API errors fixed for SwiftUI, Compose, AppKit, UIKit, and WinUI 3; status set to draft pending the two open accessibility gaps |
| 1.2.0 | 2026-09-22 | Claude Opus 5 | Thumb sizing and empty-choices behavior restated as fact from `styles.css` and the source (tooling: Claude Opus 5); two accessibility gaps retained |
| 1.1.0 | 2026-09-22 | Claude Haiku 4.5 | Revision pass Phase 1: gap triage across Accessibility and Edge Cases (tooling: Claude Haiku 4.5) |
| 1.0.0 | 2026-09-22 | (cookbook update) | Initial creation |
