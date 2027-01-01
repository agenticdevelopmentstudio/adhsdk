---
id: c1787e74-2485-4d7b-a219-feb4c07cf97c
title: "Text Edit View"
type: ingredient
version: 1.4.1
status: review
language: en
created: 2026-09-23
modified: 2027-01-01
author: Mike Fullerton
copyright: 2026 Mike Fullerton
license: MIT
summary: "A settings row pairing a label with a plain text field, synced to a string-valued view model and restyled on every theme change."
platforms:
  - swift
  - macos
tags:
  - settings
  - form-control
  - text-input
depends-on: []
related:
  - 2e0bf51e-905d-476d-9c0c-48465174ba59
references: []
approved-by: ""
approved-date: ""
---

# Text Edit View

## Overview

The Text Edit View is a settings row: a leading label paired with a trailing
plain text field, bound to a string-valued view model. It builds its text
field through an overridable construction point so a variant can substitute
a different control type while inheriting everything else — the row layout,
the theme-driven font/color styling, the edit-completion commit path, and
the view-model sync. The Secure Text Edit View (documented separately at
[adhsdk.ingredient.ui.settings.rows.secure-text-edit-view](cookbook:2e0bf51e-905d-476d-9c0c-48465174ba59)) is the
one variant that exists today: it overrides that construction point to
return a secure text-entry control, and the control-view, editable-fields,
stored-value-changed and reload hooks to add its revealed field and its copy
and reveal buttons. This ingredient documents the Text Edit View
itself: the behavior every row built from it — plain or secure — inherits.

## Behavioral Requirements

- **constructs-plain-text-field**: Component MUST construct its text field
  with the view model's current value as its initial content, via an
  overridable construction point whose default implementation returns a
  plain text field.
- **supports-text-field-substitution**: Component MUST expose that
  construction point as overridable, so a variant (such as a secure
  text-entry row) can substitute a different control type while reusing
  every other behavior unmodified.
- **arranges-row-layout**: Component MUST arrange the label, a flexible
  spacer and its control view in a single horizontal row (label, spacer,
  then control view), and MUST pin that row to the edges of the component. The control view is the text
  field unless a variant overrides the overridable control-view point to
  wrap the field with more controls (a secure row adds copy and reveal
  buttons beside it).
- **edits-through-every-field**: Component MUST wire, theme and refresh
  every field in its overridable editable-fields list (the text field alone
  by default), so a variant that edits through more than one field (a
  secure field and a plain revealed one) gets the same commit path, theme
  and refresh on each.
- **routes-changes-through-hooks**: Component MUST deliver the view model's
  change notification to an overridable stored-value-changed point (whose
  default sets the text field's value only, not any other editable field a
  variant adds, so a variant with more fields sets them in its override) and
  a refresh to an overridable reload point (whose default loads every
  editable field, discarding an edit in progress only when the refresh is
  forced), so a variant can react to a change of the setting from outside.
- **applies-placeholder-to-every-field**: Component MUST, when its
  placeholder is set, put that text on every editable field and style it in
  the theme's body-role font and placeholder-text color at that moment, and
  again on every later theme change.
- **expands-text-field-to-fill-row**: Component MUST size the text field so
  it — not the gap between it and the label — takes the width left over
  after the label (see Design Decisions for the specific mechanism and
  value). The component sets this sizing on the text field only; a variant
  whose control view wraps the field gives its wrapping views the same
  sizing itself.
- **wires-text-field-action**: Component MUST route the edit-completion
  signal of every editable field — the text field and any other field a
  variant adds — to its one commit path, so a committed edit reaches the view
  model's committed value (see Platform Notes for the specific mechanism).
- **titles-every-field-by-label**: Component MUST, during initialization,
  set the label as the accessible title of every editable field, so a
  screen reader announces each field by the row's title.
- **initializes-from-view-model**: Component MUST, during initialization,
  set the label's text to the view model's title and construct the text
  field with the view model's value as its initial value.
- **commits-value-on-change**: Component MUST write the field's current
  string value into the view model's committed value whenever the field's
  edit-completion signal fires and that value differs from the current
  committed value.
- **skips-redundant-commits**: Component MUST NOT write to the view model's
  committed value when the field's value equals the current committed
  value.
- **syncs-on-external-change**: Component MUST re-set the label's text to
  the view model's title whenever the view model's change notification
  fires, and pass the view model's value to the stored-value-changed point,
  whose default sets the text field's string value (see
  routes-changes-through-hooks for the other editable fields).
- **applies-theme-styling**: Component MUST set the text field's font to the
  theme's body-role font and its text color to the theme's primary-text
  color, both immediately upon construction and again on every subsequent
  theme change.
- **restyles-existing-placeholder**: Component MUST, whenever a theme
  change fires and the field's placeholder text is set at that moment,
  restyle the placeholder in the theme's body-role font and
  placeholder-text color.
- **exposes-constituent-views**: Component MUST expose its label and its
  text field as public, directly-accessible, immutable sub-components. The
  editable-fields list and the control view are variant hooks visible only
  within the component's own module, not part of its public surface.
- **claims-sole-onchange-observer**: Component MUST assign its own handler
  to the view model's change notification during initialization,
  superseding any handler already registered on that view model instance
  (see **overwritten external observer** in Edge Cases).
- **confines-to-ui-thread**: The component MUST be usable only on the UI thread.

## Appearance

- **Corner radius**: Not applicable — no custom layer or drawn shape is
  added; the text field keeps whatever corner rendering its default bezel
  style draws, which is the platform's own rendering, not this component's.
- **Padding**: The row is label, flexible spacer, then control view (the
  text field in the plain row), with 8pt of spacing for the label-to-spacer
  gap; the spacer-to-control-view gap is explicitly zeroed, so the spacer's
  own width is the only thing between the label and the control view. The
  text field carries the low horizontal hugging priority that makes it
  absorb the row's leftover width instead of the spacer (see
  expands-text-field-to-fill-row). The row is pinned to the component's own
  edges with no additional constant, so the component contributes 0pt of
  outer padding beyond that internal 8pt/0pt spacing.
- **Font**: The label resolves to the button role's default style: 13pt,
  medium weight, proportional. The text field's typed text uses the body
  role's default style: 13pt, regular weight, proportional. Both scale with
  the active theme's size scale and repaint automatically on a theme
  change.
- **Background**: Not customized — the text field keeps its own default
  editable-field chrome (bordered/bezeled, background drawn); the component
  sets no background/border override on the field, the row, or itself.
- **Foreground/Text**: The label and the text field's typed text both
  resolve to the same role — the active theme's foreground color unchanged
  — recomputed live on a theme change. Placeholder text, when present, uses
  the placeholder-text role instead (see Design Decisions for its contrast
  floor).
- **Border**: Not customized; whatever bezel/border the text field's default
  construction draws (the platform's own rendering) applies unmodified.
- **Shadow**: Not applicable — no shadow is drawn or configured anywhere.
- **Min/Max size**: Not applicable — no explicit min/max width or height
  constraint is set; sizing is governed entirely by the label's and the
  text field's own intrinsic content sizes, the row's 8pt/0pt spacing, the
  sizing behavior described above, and the row's edge pinning.

## States

| State | Appearance change |
|-------|------------------|
| Default | Label shows the view model's title; the text field's value equals the view model's value, rendered as plain typed characters. |
| Editing | Not styled by the component — no focus-ring customization is applied; the platform's own default focus indicator applies when the field becomes focused. |
| Committed | After the field's edit-completion signal fires (on Return and on the field losing focus, per the platform's own default semantics) and the new value differs from the committed value, the new value is written into the committed value. |
| Placeholder shown | Shown while an editable field is empty, once the caller sets the component's `placeholder` option (the view model carries no placeholder value of its own). Setting it puts the text on every editable field and styles it at once in the theme's placeholder-text color and body-role font; every later theme change restyles it per restyles-existing-placeholder. It is never styled by the construction-time theme apply, which runs before the option can be set (see Design Decisions). |
| Disabled | Not implemented: the enabled state is never read or set on the label or the text field. A caller may set the text field's enabled state directly through the exposed property, at which point the platform's native disabled dimming applies. |
| Pressed | Not applicable: a text field has no discrete pressed state distinct from becoming focused and placing the caret; no such state is drawn. |
| Loading | Not applicable: the component has no asynchronous operation and no loading indicator. |

## Accessibility

- **Role/trait**: Not customized — no explicit accessibility role is set;
  the text field carries the platform's own built-in text-field
  accessibility role.
- **Label requirements**: The component sets the label as the accessible
  title of every editable field (see titles-every-field-by-label), the way
  the sibling checkbox row links its switch to its label, so a screen
  reader announces each field by the row's title rather than as an unnamed
  text field. Because the link is made for every field in the
  editable-fields list, a variant's added fields (the secure row's revealed
  field) are titled by the label too.
- **Announce state changes**: Not applicable — the component has no loading
  state and never disables itself in source (see States); typed characters
  being entered or deleted are announced through the text field's own
  native accessibility value reporting, unmodified by this component.
- **Minimum tap target**: Not applicable — this is a pointer/trackpad-driven
  composition (no touch input path); the 44×44pt minimum is touch-interface
  guidance, not a pointer-interface requirement. No explicit control size is
  set on the text field, so it keeps the platform's regular system
  click-target metrics.
- **minimum-contrast-ratio**: The label and the field's typed text take the theme's primary-text role and a placeholder takes the placeholder-text role; the component checks neither, and the placeholder role's contrast floor is recorded in Design Decisions.

## Conformance Test Vectors

| ID | Requirements | Input | Expected |
|----|-------------|-------|----------|
| text-edit-view-001 | constructs-plain-text-field | Construct with any view model | The text field is constructed with the view model's value as its string value |
| text-edit-view-002 | supports-text-field-substitution | Define a variant overriding the control-construction extension point to return a secure text-entry control | The variant compiles and constructing it produces a text field of the overridden type, with the row layout, theming, and commit wiring unchanged |
| text-edit-view-003 | arranges-row-layout | Construct the plain row with any view model | The row's arranged views are the label, a flexible spacer and the text field (the plain row's control view), in that order, in a single row pinned to the component's edges; no other layout container appears |
| text-edit-view-004 | expands-text-field-to-fill-row | Inspect the text field's sizing behavior relative to the row's spacer after construction | The text field is configured to absorb the row's leftover width, not the spacer (see Design Decisions for the exact mechanism and value) |
| text-edit-view-005 | wires-text-field-action | Any initialized component | The text field's edit-completion signal is routed to the component itself; invoking it reaches the component's edit-commit handler, which can write to the committed value (see Platform Notes for the specific mechanism) |
| text-edit-view-006 | initializes-from-view-model | View model's title is "Server Name", value is "prod-1" | After construction, the label's text is "Server Name" and the text field's value is "prod-1" |
| text-edit-view-007 | commits-value-on-change | Committed value is "old"; set the text field's value to "new" and trigger its edit-completion signal | The committed value is "new" after the call |
| text-edit-view-008 | skips-redundant-commits | Committed value is "same"; set the text field's value to "same" and trigger its edit-completion signal, observing writes via a recording spy or observer registered on the committed value | The spy/observer records zero additional writes to the committed value after the call |
| text-edit-view-009 | syncs-on-external-change | After construction, externally change the view model's title and value, then trigger its change notification | The label's text and the text field's value both update to reflect the new view-model state |
| text-edit-view-010 | applies-theme-styling | Construct the component, then trigger a theme change | The text field's font equals the theme's body-role font and its text color equals the theme's primary-text color, both immediately after construction and again after the theme change |
| text-edit-view-011 | restyles-existing-placeholder | After construction, set the field's placeholder text to "Enter value", then trigger a theme change | The placeholder's color equals the theme's placeholder-text color and its font equals the theme's body-role font |
| text-edit-view-012 | exposes-constituent-views | Construct the component, then access its label and its text field from outside the component | Both properties are accessible and return the same instances built during construction |
| text-edit-view-013 | edits-through-every-field, wires-text-field-action | Define a variant whose editable-fields list returns two fields; construct it, then trigger each field's edit-completion signal with a new value, and trigger a refresh after changing the stored value | Each field's signal reaches the commit handler and writes its value to the committed value; each field takes the theme's body-role font and primary-text color; the refresh loads the new value into both fields |
| text-edit-view-014 | routes-changes-through-hooks | Stored value is "Acme"; make the text field first responder and set its value to "Refused name"; change the stored value, then trigger an unforced refresh | The text field still shows "Refused name" (the edit in progress is kept); without an edit in progress, the same refresh shows the new stored value |
| text-edit-view-015 | routes-changes-through-hooks | Stored value is "Acme"; make the text field first responder and set its value to "Refused name"; trigger a forced refresh (a revert) | The text field shows "Acme" and is no longer being edited |
| text-edit-view-016 | applies-placeholder-to-every-field | Construct a variant with two editable fields, then set the component's placeholder to "Enter value" | Both fields' placeholder text is "Enter value", styled in the theme's placeholder-text color and body-role font immediately, without a theme change |
| text-edit-view-017 | claims-sole-onchange-observer | Register an observer callback on the view model's change notification, then construct a component against that same view model | The view model's change notification now points at the component's own handler; invoking it no longer calls the previously registered callback |
| text-edit-view-018 | confines-to-ui-thread | Use the component from a thread other than the UI thread | The use is rejected, at build time or by a runtime check; the component's state is unchanged |
| text-edit-view-019 | titles-every-field-by-label | Construct the plain row, and a variant whose editable-fields list returns two fields | Each editable field's accessible title element is the component's label |

## Edge Cases

- Null/empty input: the view model is a required, non-optional construction
  parameter; there is no null case to handle for the component's one
  initializer parameter. An empty title or value produces an empty label or
  field with no crash.
- Boundary values: Not applicable — the bound value is a string with no
  minimum or maximum length enforced anywhere in the component; any length
  is accepted and displayed as-is.
- Concurrent access: Not applicable — the component is confined to
  construction and mutation from a single, serialized execution context
  (see Platform Notes).
- Error states: Not applicable — every operation (the field's commit path
  and the committed-value write) is a synchronous, non-throwing call; no
  error-producing path exists.
- Offline/disconnected: Not applicable — the component performs no
  networking of its own; it only reads from and writes to an in-process view
  model.
- Overwritten external observer: the view model's change notification is a
  single callback property. Construction unconditionally assigns the
  component's own handler to it, replacing whatever handler (if any) was
  previously registered on that view model (see **claims-sole-onchange-
  observer**). Constructing a second row (plain, secure, or any other
  observer) against the same view model silently drops the earlier handler.

## Configuration

| Option | Type | Default | Description |
|--------|------|---------|-------------|
| `viewModel` | View model | — (required) | Supplies the row's title and current string value; receives committed edits. The initializer also overwrites this view model's change-notification callback with the component's own sync handler (see Edge Cases). An explanation field the view model may carry is accepted but never read or displayed by this component. |
| `placeholder` | Optional string | none | Hint text shown in every editable field while it is empty, styled in the theme's placeholder-text color. |

## Deep Linking

Not applicable: the component is a row inside a settings panel, not a
navigable screen; no URL scheme, route, or deep-link handler applies.

## Localization

Not applicable: the component defines no user-facing string literal of its
own. The row's title comes entirely from the view model's title, a value
the caller provides, so there is nothing for this component to localize
itself.

## Accessibility Options

| Option | Behavior |
|--------|----------|
| Reduce Motion | Not applicable: the component performs no animation or transition; every state change is an instantaneous property assignment (the label's text, the field's value, the field's font/color). |
| Increase Contrast | Not applicable to this component directly: it sets no literal color; text/label color comes from the theme's primary-text/placeholder-text roles, whose actual resolved contrast (including the placeholder role's contrast floor — see Design Decisions) is the theme layer's responsibility, not this component's; the text field's bezel/border follow the platform's own default rendering. |
| Differentiate Without Color | Not applicable: the field's content is the plain typed text itself; no state in this component is communicated by color alone. |

## Feature Flags

Not applicable: no feature-flag lookup or conditional gate applies; the row
always renders once constructed.

## Analytics

Not applicable: the component performs no analytics or telemetry.

## Privacy

- **Data collected**: Whatever the field's typed value is — an arbitrary
  string supplied and read by the caller through the view model. The
  component does not classify, mask, or redact this value; it displays it
  in full as plain text (unlike its secure variant) and holds it in the
  view model's committed value, passing it through unchanged.
- **Storage**: Not applicable within this component — it holds the value
  only in the text field and the view model's committed value for the
  component's lifetime. Persistence, when it happens, is owned entirely by
  the caller-supplied view model's backing setting, outside this
  component's own concern.
- **Transmission**: Not applicable — no networking occurs here. Where the
  committed value goes afterward is entirely owned by whatever consumes the
  view model's committed value.
- **Retention**: The value lives only in the text field and the view
  model's committed value for as long as the row is on screen and its view
  model is retained. No explicit zeroing or secure-erasure is performed on
  the string; the value is released along with the component and its view
  model like any other property.

## Logging

Not applicable: the component performs no logging.

## Platform Notes

- **SwiftUI**: Replace with an `HStack` pairing `Text(viewModel.title)`
  leading and a trailing `TextField("", text: $value)`, tracked through a
  local editing state. Commit the value back into the underlying setting
  on `.onSubmit` (Return) or when a `@FocusState` boolean bound to the
  field transitions from `true` to `false` (focus loss) — not on every
  keystroke via the binding setter — with an equality guard before
  assigning, mirroring skips-redundant-commits and the platform's own
  commit points. Give the field an explicit
  `.accessibilityLabel(viewModel.title)` — the SwiftUI analog of the
  source's label-to-field title link (titles-every-field-by-label) — and
  drive its font/color from the same semantic theme tokens (`.body`,
  `primaryText`, `placeholderText`) rather than fixed literals, mirroring
  applies-theme-styling/restyles-existing-placeholder. The subclass hooks
  (control view, editable-fields list, stored-value-changed and reload)
  have no SwiftUI counterpart: compose a variant instead, taking the
  trailing control as a `@ViewBuilder` parameter and reacting to a change
  of the setting from outside with `.onChange(of:)`.
- **Compose**: Use a `Row` with `Text(title)` leading and a trailing
  `OutlinedTextField(value = value, onValueChange = { value = it },
  singleLine = true)` backed by local text state. Commit to the backing
  state/view model only on focus loss (`Modifier.onFocusChanged`) or
  `ImeAction.Done`, not on every `onValueChange` call — `onValueChange`
  fires per keystroke — comparing against the previous value before
  writing, mirroring skips-redundant-commits and the platform's own commit
  points. Give it `Modifier.semantics { contentDescription = title }` (the
  Compose analog of titles-every-field-by-label). Compose variants by
  composition rather than the subclass hooks: take the trailing control as
  a `@Composable` slot parameter, and react to a change of the setting from
  outside with `LaunchedEffect(value)`.
- **React/Web**: A flex row (`display: flex; align-items: center;
  justify-content: space-between`) containing a `<label>` for the title
  and an `<input type="text">` whose `aria-labelledby` points at the
  title `<label>`'s `id` — the web analog of the source's label-to-field
  title link (titles-every-field-by-label). Track the typed value locally
  and commit the new value to the parent's setter only on the input's
  `blur` handler or Enter via `onKeyDown`, not on every `onChange` call —
  an `<input>` fires `onChange` per keystroke — comparing against the
  previous value before calling the parent's setter, mirroring
  skips-redundant-commits and the platform's own commit points; style the
  input's font/color and any placeholder from theme tokens equivalent to
  `.body`/`primaryText`/`placeholderText`, mirroring applies-theme-styling.
  Build variants by composition rather than the subclass hooks: pass the
  trailing control as a `children` or render prop, and react to a change
  of the setting from outside in a `useEffect` keyed on the value.
- **AppKit/UIKit** (source platform): Source file
  `packages/apple/AgenticDeveloperHubSDK/macOS/SystemIntegration/ComposableSettingsWindow/Views/TextEditView.swift`:
  a macOS-only, `@MainActor` `NSView` subclass inside the
  `ComposableSettings` namespace, `open` to subclassing through its
  `makeTextField(initialValue:)` factory — the mechanism
  `SecureTextEditView.swift` (in the same directory) uses to substitute
  `NSSecureTextField`. For every field in `editableFields`, the
  initializer sets `target` to the view itself and `action` to
  `#selector(textFieldChanged(_:))`, its module-internal `@objc` handler
  that performs the commit (see wires-text-field-action), and calls
  `setAccessibilityTitleUIElement(label)` (see
  titles-every-field-by-label).
  The component is constructed only via `init(with:)`: the
  fatal-erroring `init?(coder:)` and the frame-only `init(frame:)` are
  overridden to trap, so a caller cannot construct one without a view
  model. `@MainActor` confines construction and mutation to the main actor
  under Swift's concurrency checking. `TextEditView` conforms to
  `SettingsViewProtocol`, a marker protocol
  (`.../Views/SettingsViewProtocol.swift`) that `ComposableSettings` uses to
  type its row views; the protocol adds no requirements of its own beyond
  `NSView` conformance. The file is macOS-only (`import AppKit`); there is
  no UIKit code path in source. A UIKit port would replace `NSTextField`
  with a `UITextField` and the target/action pattern with
  `.addTarget(_:action:for: .editingDidEndOnExit)`. The frame-only and
  coder initializers trap with "has not been implemented"; the row is built
  only through `init(with:)`.
- **WinUI 3**: Build the row as a `Grid` with column definitions `Auto,*`:
  a `TextBlock` for the title in column 0 (`Auto`, sized to its content,
  the WinUI analog of the row's label), and a `TextBox` — the direct
  analog of the plain text field this class constructs — in column 1
  (the `*` column, which claims the row's leftover space), with
  `HorizontalAlignment="Stretch"` so the field, not the title, takes the
  leftover width the way expands-text-field-to-fill-row does. Set
  `AutomationProperties.LabeledBy` on the `TextBox` to the `TextBlock` —
  the WinUI analog of the source's label-to-field title link
  (titles-every-field-by-label). Commit on the `TextBox.LostFocus` event (or `KeyDown` on
  Enter, mirroring the platform's own commit-firing points), writing
  through a property setter that skips the assignment (and so skips
  raising `INotifyPropertyChanged`) when the incoming value already equals
  the current one, mirroring skips-redundant-commits. Bind
  `TextBox.Foreground` and `PlaceholderForeground`/`PlaceholderText` to
  theme resource brushes equivalent to `primaryText`/`placeholderText`
  rather than hardcoded colors, mirroring
  applies-theme-styling/restyles-existing-placeholder. For a secure
  variant, a `PasswordBox` is the WinUI analog to build against instead,
  the way the Secure Text Edit View overrides this class's factory. The
  other subclass hooks map to composition: a `ContentPresenter` in column 1
  for the control view, and a handler on the view model's
  `PropertyChanged` event for a change of the setting from outside.

## Reference Implementations

| Platform | Location | Conformance |
|----------|----------|-------------|
| apple | `packages/apple/AgenticDeveloperHubSDK/macOS/SystemIntegration/ComposableSettingsWindow/Views/TextEditView.swift` | confirmed (1.4.0) |

## Design Decisions

- **Decision**: Give the text field itself — not a control view a variant
  wraps it in — a horizontal content-hugging priority (AppKit:
  `NSLayoutConstraint.Priority(1)`) below the row spacer's, rather than
  leaving it at its default hugging.
  **Rationale**: per the source's own inline comment, this is "below the
  row spacer's hugging, so the field — not the gap — takes the width left
  over after the label. An empty field sized to its own content is a few
  points wide and unclickable." Without it, an empty text field would
  shrink to its own tiny intrinsic width and the spacer would absorb the
  row's slack instead. (AppKit source.)
  **Approved**: pending
- **Decision**: Declare the text-field construction point as an overridable
  factory (AppKit: `open class func makeTextField(initialValue:)`) instead
  of returning a fixed text field inline in the initializer.
  **Rationale**: this is the one seam the component designs in for
  variation — the secure variant overrides only this method to substitute
  a secure text-entry control, reusing every other line of the initializer
  (row layout, content-hugging, theme observation, commit wiring)
  unmodified.
  **Approved**: pending
- **Decision**: Attach theme-change styling inside the initializer rather
  than by returning an already-themed field type from the construction
  point.
  **Rationale**: per the source's own inline comment, "subclasses
  substitute their own field ... so the theme is attached here rather than
  by returning a `ThemedTextField` from the factory" — keeping theming in
  one place regardless of which control type the construction point
  returns. (AppKit source.)
  **Approved**: pending
- **Decision**: Style a placeholder when the `placeholder` option is set
  and on every later theme change, never on the construction-time apply.
  **Rationale**: the theme-observation mechanism (AppKit:
  `ThemePaletteObserver.init`) applies its closure immediately upon
  registration, which happens inside the initializer before any caller can
  set the `placeholder` option — so that first, construction-time apply
  always finds no placeholder set, and the restyling guard skips it.
  Setting the option therefore applies the theme to every editable field
  itself, at once, so the placeholder does not wait for a theme change to
  be styled.
  **Approved**: pending
- **Decision**: Perform no contrast check in the component, and accept that
  placeholder text is guaranteed only a 1.6:1 contrast floor against the
  background; the label and typed text (primary-text role) and the
  placeholder (placeholder-text role) take whatever the active theme
  resolves.
  **Rationale**: the theme layer's derivation for the placeholder-text role
  dims the theme's foreground toward its background with `minContrast:
  1.6` — below WCAG 2.1 SC 1.4.3's 4.5:1 floor for normal text. This is a
  theme-layer choice inherited by every themed field, including this one;
  the component neither sets nor can override it. Whether a given theme's
  resolved pairs reach 4.5:1 is not established by this component: closing
  the gap would take a theme-level audit (or an enforced minimum in the
  theme layer) of those roles against the backgrounds a settings row sits
  on, which no source or test does today. Recorded here as technical debt
  affecting accessibility correctness, per source-fidelity's requirement to
  document such debt rather than idealize it away.
  **Approved**: pending
- **Decision**: Link every editable field's accessible title to the label
  (AppKit: `setAccessibilityTitleUIElement(label)`), in the same loop that
  wires each field's commit path, the way the sibling checkbox row links
  its switch's accessibility title.
  **Rationale**: a bare text field has no name of its own, so without the
  link a screen reader announces it as an unnamed text field rather than by
  the row's title. Making the link per editable field, rather than on the
  text field alone, titles a variant's added fields (the secure row's
  revealed field) without the variant repeating it.
  **Approved**: pending
- **Decision**: Unconditionally overwrite the view model's change
  notification with the component's own handler during initialization,
  rather than chaining it after any previously registered handler.
  **Rationale**: the view model's change notification is a single callback
  property with no built-in multicast support; chaining would require a
  broader change to the shared view-model type, which is out of scope for
  this row component. The source accepts the tradeoff that one row (or
  other observer, including the secure variant) per view model instance is
  the supported usage (see **claims-sole-onchange-observer**).
  **Approved**: pending

## Compliance

| Check | Status | Category |
|-------|--------|----------|
| should-search-sdk-before-custom-control ([adc.principle.native-controls](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/dec7cf4a-449b-47fa-9d6e-f7e9376383a7)) | passed | Platform Compliance |
| [adc.guideline.implementing.ui.platform-design-languages](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/3741ed5e-0b67-48f2-b227-36ae152c0f4b) | passed | Platform Compliance |
| must-support-keyboard-and-switch-control ([adc.guideline.implementing.accessibility.accessibility](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/3d970d6a-2d71-48f3-9f84-69c1d823d6e8)) | passed | Accessibility |
| must-fully-support-screen-readers ([adc.guideline.implementing.accessibility.accessibility](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/3d970d6a-2d71-48f3-9f84-69c1d823d6e8)) | passed | Accessibility |
| should-make-operations-safe-to-repeat ([adc.principle.idempotency](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/39c2d053-006f-42c9-9db4-d991c1688024)) | passed | Reliability |
| should-separate-ui-logic-and-data ([adc.principle.separation-of-concerns](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/1357be12-5a58-4143-a570-849c114770c5)) | passed | Best Practices |
| must-unit-test-business-logic ([adc.guideline.implementing.testing.testing](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/42220186-4305-45cd-8e7d-a8d1172b6fbd)) | partial | Best Practices |

`should-search-sdk-before-custom-control` and `platform-design-languages` rest on the
text field being the platform's unmodified native text field with its
default bezel styling; `must-support-keyboard-and-switch-control` rests on the field's inherited,
unmodified native tab order (no custom key handling in source); `screen-
reader-support` rests on every editable field taking the label as its
accessible title (see Accessibility's Label requirements above);
`should-make-operations-safe-to-repeat` rests on skips-redundant-commits's equality check
before writing to the view model's committed value; `should-separate-ui-logic-and-data`
rests on the view holding no persistence or business logic of its own —
commits pass straight through to the caller-supplied view model's committed
value.

`must-unit-test-business-logic` is `partial` because `RecordFieldRefreshTests.swift` constructs `TextEditView` rows and asserts that a refresh shows a changed stored value, that a refresh leaves an in-progress edit alone and that a revert discards it, and `ConfigurationContributionPointTests.swift` counts it in the hierarchy; there is no dedicated test file and theming, placeholder restyling and the commit path are not asserted directly.

## Change History

| Version | Date | Author | Summary |
|---------|------|--------|---------|
| 1.0.0 | 2026-09-23 | Mike Fullerton | Initial creation |
| 1.1.0 | 2026-09-23 | Mike Fullerton | Lint pass: promote the onChange-overwrite edge case to a named claims-sole-onchange-observer requirement with a test vector and a pending design decision; reword the null-input edge case to drop normative language; state committed-edit routing and the field's content-hugging priority as observable outcomes instead of a private selector/literal, moving the selector name to Platform Notes; correct SwiftUI/Compose/React commit timing to submit-or-focus-loss instead of per-keystroke, matching NSTextField's target/action semantics; fix the WinUI Grid column order (Auto,*) so the TextBox actually stretches; remove the malformed fatalError decision and log it as a known source bug in Platform Notes instead; drop the "(the reason this recipe exists)" filler; reformat Design Decisions to the bold convention and add a pending accessibility-label decision; clarify test vectors 008 (spy-based write count) and 015 (compile-time check); title-case Compliance categories and add a supporting sentence; backfill the initial Change History row; records the unverified theme-token contrast as an open question. |
| 1.1.1 | 2026-09-24 | Mike Fullerton | Phase 6 lint: re-audited open-question markers against the marker rules; kept markers are one-line named bullets. |
| 1.1.2 | 2026-09-25 | Mike Fullerton | Moved into the library cookbook; added Reference Implementations. |
| 1.2.0 | 2026-09-27 | Mike Fullerton | Platform-neutral description; platform specifics in Platform Notes; moved to ui/settings/rows/. |
| 1.3.0 | 2026-10-04 | Mike Fullerton | Resolved the minimum-contrast-ratio NEEDS REVIEW marker against the source: restated as current behavior (no contrast check in the component) and recorded the gap as a pending Design Decision; added separation-of-concerns/unit-test-coverage Compliance rows. |
| 1.3.1 | 2026-10-04 | Mike Fullerton | UI-thread confinement restated as the shared confines-to-ui-thread requirement, with a test vector; the @MainActor mechanism is in Platform Notes. |
| 1.4.0 | 2026-11-19 | Mike Fullerton | Control-view, editable-fields and stored-value hooks for variants; a placeholder on every field |
| 1.4.1 | 2027-01-01 | Mike Fullerton | Compliance cites guideline rules in place of the retired compliance checks |
