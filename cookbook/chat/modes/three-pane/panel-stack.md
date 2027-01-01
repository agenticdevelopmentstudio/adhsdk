---
id: 4c3c4287-95bd-47f5-9a07-2382e0db523b
title: "PanelStack"
type: ingredient
version: 1.1.3
status: review
language: en
created: 2026-09-22
modified: 2027-01-01
author: Mike Fullerton
copyright: 2026 Mike Fullerton
license: MIT
summary: "Container component that renders a collection of detail panes for visible topics."
platforms:
  - typescript
  - web
tags:
  - layout
  - container
depends-on:
  - 292f17e2-1df8-4126-a26c-4160e8e88708
related: []
references: []
approved-by: ""
approved-date: ""
---

# PanelStack

## Overview

PanelStack is a container component that renders multiple DetailPane components based on a set of visible topic indexes. It serves as a layout wrapper for displaying detail views in a multi-pane interface. The component forwards a ref to its root div element to allow parent components to interact with the container directly. The `topics` array element type, `TopicData`, is the Topic data model defined by [adhsdk.ingredient.chat.modes.three-pane.detail-pane](cookbook:292f17e2-1df8-4126-a26c-4160e8e88708) — see `depends-on`.

## Behavioral Requirements

- **render-visible-panes**: Component MUST render a DetailPane for each index in the `visibleTopicIndexes` array.
- **pass-topic-data**: Component MUST pass the topic object from the `topics` array to each rendered DetailPane.
- **pass-image-load-callback**: Component MUST pass the `onImageLoad` callback to each DetailPane instance.
- **skip-missing-topics**: Component MUST render nothing for any index in `visibleTopicIndexes` whose topic is missing from `topics` (out of bounds, negative, non-integer, or otherwise resolving to no topic); the stack itself and the panes for the other indexes still render.
- **mark-visible-state**: Component MUST pass `visible={true}` to each DetailPane it renders. Per DetailPane's `visibility-state` requirement ([adhsdk.ingredient.chat.modes.three-pane.detail-pane](cookbook:292f17e2-1df8-4126-a26c-4160e8e88708)), `visible` controls whether the child applies `pc-pane-visible` or `pc-pane-hidden` while staying mounted either way. PanelStack has no model for a hidden-but-mounted pane: an index is either present in `visibleTopicIndexes` (its DetailPane renders with `visible={true}`) or absent (no DetailPane exists for it at all) — `visible={false}` never occurs here.
- **use-message-index-as-key**: Component MUST use the topic's `messageIndex` as the React key when rendering each DetailPane. This preserves each DetailPane's instance identity across reorders of `visibleTopicIndexes` as long as the indexes it lists resolve to distinct `messageIndex` values. Distinct indexes are a precondition the caller MUST meet; see the **duplicate-indexes** edge case.
- **forward-ref**: Component MUST expose the root div element to its parent through a ref.
- **apply-class-name**: Component MUST apply the CSS class name `pc-panel-stack` to the root div.

## Appearance

- **Container**: Renders as a `div` element with class `pc-panel-stack`
- **Layout**: The component itself applies no inline or direct layout styles; the vertical arrangement described below comes entirely from the `pc-panel-stack` CSS class (`display: flex; flex-direction: column`), not from the component
- **Rendering model**: Vertical stack of DetailPane components, top-to-bottom in `visibleTopicIndexes` order

## States

| State | Appearance change |
|-------|------------------|
| Default | All visible panes rendered as DetailPane components |
| Empty | Empty div element when visibleTopicIndexes is empty or contains no valid indexes |

## Accessibility

The root `div` carries no ARIA role: PanelStack does not identify the stack as a landmark or a group to assistive technology, and it delegates all content semantics to the DetailPane children it renders (see Compliance: `semantic-markup`). PanelStack does not manage focus — it neither traps, moves, nor restores focus when `visibleTopicIndexes` changes and panes mount or unmount; the browser's default focus handling applies as elements enter and leave the DOM.

## Conformance Test Vectors

| ID | Requirements | Input | Expected |
|----|-------------|-------|----------|
| panel-stack-001 | render-visible-panes | `topics=[{messageIndex: 0}, {messageIndex: 1}]`, `visibleTopicIndexes=[0, 1]` | Two DetailPane components rendered in order |
| panel-stack-002 | pass-topic-data | `topics=[{messageIndex: 5, title: "Test"}]`, `visibleTopicIndexes=[0]` | DetailPane receives topic prop with messageIndex: 5 and title: "Test" |
| panel-stack-003 | pass-image-load-callback | `onImageLoad={mockFn}`, any visible panes | Each DetailPane receives onImageLoad callback |
| panel-stack-004 | skip-missing-topics | `topics=[{messageIndex: 0}]`, `visibleTopicIndexes=[0, 5, 10]` | Only first DetailPane renders; indexes 5 and 10 render nothing |
| panel-stack-005 | use-message-index-as-key | `topics=[{messageIndex: 3}, {messageIndex: 7}]`; render with `visibleTopicIndexes=[0, 1]` and capture the DOM node of the DetailPane whose topic has `messageIndex: 7`; then re-render with `visibleTopicIndexes=[1, 0]` (same topics) | The DetailPane whose topic has `messageIndex: 7` is the same DOM node instance (`===`) before and after the reorder, confirming instance identity follows `messageIndex` rather than array position |
| panel-stack-006 | forward-ref | a ref attached to the component | Ref resolves to root div element |
| panel-stack-007 | apply-class-name | any valid props | Root div has className `pc-panel-stack` |
| panel-stack-008 | skip-missing-topics | `topics=[{messageIndex: 0}]`, `visibleTopicIndexes=[5]` | Component renders empty div (no DetailPane rendered) |
| panel-stack-009 | mark-visible-state | `topics=[{messageIndex: 0}]`, `visibleTopicIndexes=[0]` | Rendered DetailPane receives `visible={true}` |
| panel-stack-010 | skip-missing-topics | `topics=[{messageIndex: 0}]`, `visibleTopicIndexes=[-1, 1.5, 0]` | Only one DetailPane renders, for index 0; the negative and non-integer indexes render nothing |
| panel-stack-011 | skip-missing-topics | `topics=[]`, `visibleTopicIndexes=[0, 1]` | Root div renders with no DetailPane children |
| panel-stack-012 | render-visible-panes | `topics=[{messageIndex: 0}]`, `visibleTopicIndexes=[]` | Root div renders with no DetailPane children |
## Edge Cases

- **Missing topic at an index**: Any index in `visibleTopicIndexes` whose topic is missing from `topics` renders nothing (see **skip-missing-topics**). This covers an empty `topics` array, out-of-bounds indexes, and negative or non-integer indexes, none of which resolve to a topic.
- **Empty visibleTopicIndexes array**: When `visibleTopicIndexes` is empty, component MUST render only the div container with no child DetailPane components.
- **Duplicate indexes**: Distinct indexes in `visibleTopicIndexes` are a precondition the caller MUST meet. The component does not dedupe: if the same index appears more than once, each appearance renders a DetailPane keyed on the same `messageIndex`, React logs a duplicate-key warning, and which instance keeps its identity across a reorder is left to React's reconciliation.
## Configuration

| Option | Type | Default | Description |
|--------|------|---------|-------------|
| `topics` | `TopicData[]` | Required | Array of topic objects to be rendered. Each topic is passed to a DetailPane component; the `TopicData` shape is the Topic data model defined by [adhsdk.ingredient.chat.modes.three-pane.detail-pane](cookbook:292f17e2-1df8-4126-a26c-4160e8e88708). |
| `visibleTopicIndexes` | `number[]` | Required | Array of indexes into the `topics` array indicating which topics should be rendered. |
| `onImageLoad` | `() => void` | Required | Callback function invoked when images in DetailPane components complete loading. |
| `ref` | `React.Ref<HTMLDivElement>` | Optional | Ref object forwarded to the root div element. |

## Deep Linking

Not applicable: Component is a layout container without a navigable destination. Deep linking is handled by the DetailPane components it renders.

## Localization

Not applicable: Component renders no user-facing text or labels.

## Accessibility Options

Not applicable: Component is a non-interactive container. Accessibility options (reduce motion, increase contrast, differentiate without color) are handled by DetailPane components and content.

## Feature Flags

Not applicable: Component is a simple container with no conditional behavior or optional features.

## Analytics

Not applicable: Component is a container with no interactive behavior or state changes to track.

## Privacy

Not applicable: Component processes no user data and collects no information.

## Logging

Not applicable: Component has no lifecycle events, errors, or state transitions requiring logging.

## Platform Notes

- **SwiftUI**: Use `ForEach` over the resolved visible-topics collection (the topics selected by `visibleTopicIndexes`) with `id: \.messageIndex` inside a `VStack` to render the DetailPane equivalent for each visible topic. For the measure/scroll access the ref is meant to provide, use `ScrollViewReader` with `.id(topic.messageIndex)` on each subview, or `GeometryReader` to read the container's frame.
- **Compose**: Use a `Column` (or `LazyColumn` for large lists) composable that iterates over `visibleTopicIndexes`, conditionally rendering the DetailPane equivalent for each valid index. Use the topic's `messageIndex` as the `key` parameter.
- **React/Web**: Expose the root `div` through a ref with `forwardRef` (React 19 also allows a plain `ref` prop). Map over `visibleTopicIndexes` and render a DetailPane for each valid index, using `messageIndex` as the React key.
- **AppKit / UIKit**: Use a vertical `NSStackView` (AppKit) or `UIStackView` (UIKit) as the container (native-controls), diffing its arranged subviews against the visible topics keyed on `messageIndex` so views are added, removed, or reordered without losing the internal state of views that persist across an update.
- **WinUI 3**: Use an `ItemsRepeater` (or `ItemsControl`) with a vertical `StackLayout`, binding `ItemsSource` to the resolved visible topics (the topics selected by `visibleTopicIndexes`) with a `DataTemplate` rendering the DetailPane equivalent for each item. `StackPanel.Children` cannot be data-bound directly, so avoid it here.

## Reference Implementations

| Platform | Location | Conformance |
|----------|----------|-------------|
| web | `packages/web/packages/chat/src/modes/three-pane/PanelStack.tsx` | confirmed (1.1.2) |

## Design Decisions

**Decision**: Use `messageIndex` as the React key instead of the array index.
**Rationale**: Keying on `messageIndex` preserves each DetailPane instance's identity across reorders of `visibleTopicIndexes` when the indexes resolve to distinct `messageIndex` values, maintaining focus and internal state; array-index keys would remount panes whenever the order changes. The guarantee depends on the distinct-indexes precondition in the **duplicate-indexes** edge case.
**Approved**: pending

**Decision**: The root div carries no ARIA role, by design.
**Rationale**: The stack is a layout wrapper and delegates all content semantics to its DetailPane children; adding a `group` role without a meaningful label would add noise for assistive technology (see Compliance: `semantic-markup`).
**Approved**: pending

**Decision**: When a topic does not exist at a given index, render nothing (null) rather than an error placeholder.
**Rationale**: This allows parent components to control error handling and prevents cascading errors if index arrays become stale.
**Approved**: pending

**Decision**: The root div's ref is exposed to the parent (see **forward-ref**); the mechanism, `forwardRef` or a `ref` prop, is a platform choice recorded in Platform Notes.
**Rationale**: Allows parent components to measure, scroll, or manipulate the container directly.
**Approved**: pending

## Compliance

| Check | Status | Category |
|-------|--------|----------|
| should-follow-wai-aria-authoring-practices ([adc.guideline.implementing.accessibility.accessibility](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/3d970d6a-2d71-48f3-9f84-69c1d823d6e8)) | passed | Accessibility |
| should-separate-ui-logic-and-data ([adc.principle.separation-of-concerns](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/1357be12-5a58-4143-a570-849c114770c5)) | passed | Best Practices |
| must-unit-test-business-logic ([adc.guideline.implementing.testing.testing](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/42220186-4305-45cd-8e7d-a8d1172b6fbd)) | passed | Best Practices |

The root `div` renders with only a class name and no ARIA role or landmark; the stack is a layout wrapper that delegates content semantics to its children and takes no role by design (see Design Decisions), so `should-follow-wai-aria-authoring-practices` is scored passed; `PanelStack.tsx` only maps `visibleTopicIndexes` to `DetailPane` children with no state or data logic of its own (should-separate-ui-logic-and-data: passed), and `PanelStack.test.tsx` renders the component and asserts the rendered panel order matches `visibleTopicIndexes` (must-unit-test-business-logic: passed).

## Change History

| Version | Date | Author | Summary |
|---------|------|--------|---------|
| 1.1.3 | 2027-01-01 | Mike Fullerton | Compliance cites guideline rules in place of the retired compliance checks |
| 1.1.2 | 2026-11-14 | Mike Fullerton | Made distinct indexes a documented precondition, merged the missing-topic edge cases, added vectors 010 to 012, recorded the no-role decision and scored semantic-markup passed, made forward-ref mechanism-neutral, and fixed the SwiftUI and Compose notes. |
| 1.1.1 | 2026-09-25 | Mike Fullerton | Added best-practices compliance rows (separation-of-concerns: passed, unit-test-coverage: passed). |
| 1.1.0 | 2026-09-22 | Mike Fullerton | Lint pass: renamed requirements to subject-only kebab-case everywhere they're cited, added the DetailPane dependency and linked TopicData to its definition, resolved the duplicate-indexes/use-message-index-as-key conflict and the vertical-layout/no-direct-styles wording, clarified the always-true visible prop, added the negative/non-integer index edge case, rewrote test vector 005 as an observable behavioral check and added one for visible state, corrected the SwiftUI/AppKit-UIKit/WinUI 3 platform notes, reformatted Design Decisions into Decision/Rationale/Approved form, and replaced the placeholder Compliance row with an applicable accessibility check |
| 1.0.0 | 2026-09-22 | Claude Haiku 4.5 | Initial creation from source analysis (model: Claude Haiku 4.5) |
