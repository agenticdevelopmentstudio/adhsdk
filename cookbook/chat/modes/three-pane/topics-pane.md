---
id: dcf1a793-0a47-466b-8b09-0bcf091fd55a
title: "Topics Pane"
type: ingredient
version: 1.1.3
status: review
language: en
created: 2026-09-22
modified: 2027-01-01
author: Mike Fullerton
copyright: 2026 Mike Fullerton
license: MIT
summary: "A pane displaying a list of selectable topics with active state indication and visibility control."
platforms:
  - typescript
  - web
tags:
  - ui-container
  - list
  - navigation
depends-on:
  - 8d76adce-493b-4e44-9b15-826c4899d3cd
related: []
references: []
approved-by: ""
approved-date: ""
---

# Topics Pane

## Overview

The Topics Pane is a container component that displays a list of topic items as selectable buttons within a labeled pane. It provides visibility toggling and active state selection, used in multi-pane layouts to navigate between topics or discussion threads. Each topic is rendered with its title and an associated connector anchor for visual linking in complex layouts.

## Behavioral Requirements

- **render-header**: Component MUST render a header section displaying the text "Topics".
- **render-topic-list**: Component MUST render all topics provided in the topics array as a list of button elements.
- **display-topic-title**: Component MUST display the `title` property of each topic within its button.
- **topic-selection-callback**: Component MUST invoke `onSelectTopic(index)` when a topic button is clicked, passing the zero-based index of that topic within the `topics` array.
- **indicate-active-topic**: Component MUST visually indicate which topic is currently active by comparing its index to the `activeIndex` prop and applying an "active" class when they match.
- **respect-visibility-state**: Component MUST apply a visibility class that changes between "pc-pane-visible" and "pc-pane-hidden" based on the `visible` prop.
- **render-connector-anchor**: Component MUST render a `ConnectorAnchor` child element within each topic button, with `id` set to `topic-<messageIndex>` (the literal string `"topic-"` concatenated with the topic's `messageIndex`, e.g. `topic-5`) and `className="pc-connector-anchor-out"`.

## Appearance

- **Container**: Pane with CSS classes `pc-topics-pane` and visibility modifier class; width and layout are defined by the stylesheet, not the component source
- **Header**: Styled section with CSS class `pc-panel-header` containing the text "Topics"
- **List**: Unordered list with CSS class `pc-topic-list` containing list items
- **Topic Item**: Button element with CSS class `pc-topic-item` and optional "active" class modifier
- **Connector Anchor**: Child component within each button with CSS class `pc-connector-anchor-out`
- **Active State**: Visually distinguished via "active" class when topic index matches `activeIndex`

## States

| State | Appearance Change |
|-------|------------------|
| Visible | Container displays with "pc-pane-visible" class applied |
| Hidden | Container displays with "pc-pane-hidden" class applied |
| Topic Default | Button rendered without "active" class |
| Topic Active | Button rendered with "active" class modifier |

## Accessibility

- Role: Container with a header and list of buttons for topic selection
- Label: The "Topics" header is visible text only; the source does not associate it with the container (no `aria-labelledby` or landmark role)
- Button elements: Each topic button SHOULD have an accessible label from its `title` text
- Active state: The "active" class on the selected topic button SHOULD be announced to screen readers or conveyed through semantic HTML attributes
- Keyboard navigation: Topic buttons SHOULD be keyboard accessible and focusable in tab order
- Minimum tap target: Topic buttons SHOULD maintain at least 24×24 CSS pixels (WCAG 2.5.8 Target Size Minimum) for this web component

## Conformance Test Vectors

| ID | Requirements | Input | Expected |
|----|-------------|-------|----------|
| topics-001 | render-header | topics=[], visible=true | Header element displays "Topics" text |
| topics-002 | render-topic-list | topics=[{title: "Topic 1", messageIndex: 1}], visible=true | Single list item with button containing "Topic 1" |
| topics-003 | display-topic-title | topics=[{title: "First", messageIndex: 1}, {title: "Second", messageIndex: 2}], visible=true | Both topic titles displayed in respective buttons |
| topics-004 | topic-selection-callback | topics=[{title: "Topic", messageIndex: 1}], user clicks button | onSelectTopic callback invoked with index 0 |
| topics-005 | indicate-active-topic | topics=[{title: "A", messageIndex: 1}, {title: "B", messageIndex: 2}], activeIndex=1, visible=true | Second button has "active" class; first button does not |
| topics-006 | respect-visibility-state | topics=[], visible=true | Root div has "pc-pane-visible" class |
| topics-007 | respect-visibility-state | topics=[], visible=false | Root div has "pc-pane-hidden" class |
| topics-008 | render-connector-anchor | topics=[{title: "Topic", messageIndex: 5}] | ConnectorAnchor component rendered with id="topic-5" and className="pc-connector-anchor-out" |
| topics-009 | indicate-active-topic | topics=[{title: "First", messageIndex: 1}], activeIndex=0 | Button contains "active" class |
| topics-010 | topic-selection-callback | topics=[{title: "A", messageIndex: 1}, {title: "B", messageIndex: 2}, {title: "C", messageIndex: 3}], user clicks second button | onSelectTopic callback invoked with index 1 |
| topics-011 | indicate-active-topic | topics=[{title: "A", messageIndex: 1}], activeIndex=-1 | No button has "active" class |
| topics-012 | indicate-active-topic | topics=[{title: "A", messageIndex: 1}], activeIndex=5 | No button has "active" class |
| topics-013 | render-topic-list | topics=[], visible=true | No `<li>` elements rendered; header still present |
| topics-014 | respect-visibility-state | topics=[{title: "A", messageIndex: 1}], visible=false | Root div has "pc-pane-hidden" class; the button remains in the DOM and is neither inert nor aria-hidden |
## Edge Cases

- **Empty topics array**: Component renders header and empty list when `topics` is an empty array. No buttons are rendered.
- **Negative or out-of-bounds activeIndex**: Component renders all topics without active class when `activeIndex` does not match any valid array index (e.g., activeIndex = -1 or activeIndex >= topics.length).
- **Large topic list**: Component renders all topics provided; no pagination or virtualization is implemented. Scrolling is handled by CSS/container layout.
- **Missing or undefined title**: `TopicData.title` is typed as a required `string` (see the `TopicData` interface), so a well-typed caller cannot omit it. If the type system is bypassed and `title` is `undefined` at runtime, React renders no text for that child, leaving the button visually empty; the component does not guard against this itself.
- **Visibility toggle**: Switching `visible` between true and false updates only the CSS class; underlying DOM elements remain in the tree, affecting accessibility and layout reflow.
- **Duplicate messageIndex values**: Two topics with the same `messageIndex` produce duplicate `topic-<n>` DOM ids for their `ConnectorAnchor` elements. The component does not disambiguate them; uniqueness of `messageIndex` across `topics` is a caller precondition.
- **Rapid selection changes**: Multiple rapid calls to `onSelectTopic` are processed sequentially; no debouncing or race condition handling is present in the component.

## Configuration

| Option | Type | Default | Description |
|--------|------|---------|-------------|
| topics | TopicData[] | required | Array of topic objects to display; each has `title` and `messageIndex`, plus other `TopicData` fields |
| activeIndex | number | required | Zero-based index of the currently active/selected topic, supplied and owned by the parent |
| onSelectTopic | (index: number) => void | required | Callback fired when a topic button is clicked with the selected topic's index |
| visible | boolean | required | Controls visibility state; true applies "pc-pane-visible", false applies "pc-pane-hidden" |

## Deep Linking

| Platform | Applicable |
|----------|-----------|
| Apple | Not applicable: selection state (`activeIndex`) is owned by the parent; deep-linking to a topic is the parent's routing responsibility |
| Android | Not applicable: selection state (`activeIndex`) is owned by the parent; deep-linking to a topic is the parent's routing responsibility |
| Windows | Not applicable: selection state (`activeIndex`) is owned by the parent; deep-linking to a topic is the parent's routing responsibility |
| Web | Deep linking is not implemented in the component; URL routing is handled by the consuming application |

## Localization

The header text is currently a hardcoded string literal in `TopicsPane.tsx` (see **render-header**), not read from a resource file. The key below is the recommended externalization target, not a key the current source reads.

| String Key | Default (en) | Context |
|-----------|-------------|---------|
| pane.header.topics | "Topics" | Header text for the topics pane |

## Accessibility Options

| Option | Behavior |
|--------|----------|
| Reduce Motion | Not implemented in source. Component does not respond to prefers-reduced-motion; CSS transitions applied by stylesheet may still animate |
| Increase Contrast | Not implemented in source. No adaptive color contrast logic in component |
| Differentiate Without Color | Not implemented in source. Active state is conveyed via "active" class; implementation details left to stylesheet |

## Feature Flags

None. The current source contains no feature-flag check.
## Analytics

None. The current source emits no analytics events.
## Privacy

- **Data collected**: None; renders caller-supplied props only.
- **Storage**: No data is persisted by the component; selections are passed to parent via callback.
- **Transmission**: Selections are passed to parent component; data transmission depends on parent implementation.
- **Retention**: No data is retained by the component.

## Logging

None. The current source contains no logging calls.
## Platform Notes

- **Web**: Source implementation uses React functional component with CSS class-based styling. Topics rendered as semantic `<button>` elements within `<ul><li>` structure. Visibility toggled via CSS classes `pc-pane-visible` and `pc-pane-hidden`.
- **SwiftUI**: Implement as a ScrollView containing a VStack of Button elements. Selection is parent-controlled: bind the active index to a value the parent owns (e.g. a passed-in parameter or `Binding<Int?>`) rather than local `@State`, mirroring the source's `activeIndex`/`onSelectTopic` props. Apply opacity or a visibility modifier based on the `visible` prop. Render a Text header above the list.
- **Compose**: Use a Column containing a Text header and a LazyColumn of Button composables. Selection is parent-controlled: hoist the active index to a parameter/callback pair supplied by the caller rather than local `mutableStateOf`, mirroring the source's `activeIndex`/`onSelectTopic` props. Apply alpha or visibility based on the `visible` prop.
- **AppKit / UIKit**: Implement as an NSView or UIView containing an NSTableView/UITableView or NSCollectionView/UICollectionView displaying topics as cells. Apply NSView.isHidden or UIView.alpha based on visible prop. Highlight the selected row from a parent-owned index rather than internally tracked selection state.
- **WinUI 3**: Implement as a Grid or StackPanel containing a TextBlock header and an ItemsControl displaying topics as Button elements (not a ListView, whose own selection would compete with the parent-owned index). Use the `Visibility` property (`Visible`/`Collapsed`) for the visibility state, mirroring the source's `pc-pane-visible`/`pc-pane-hidden` classes — not `IsEnabled`, which governs interactability rather than visibility. Apply visual state or highlight to the selected item via `ItemContainerStyle`, driven by a parent-owned selected index.

## Reference Implementations

| Platform | Location | Conformance |
|----------|----------|-------------|
| web | `packages/web/packages/chat/src/modes/three-pane/TopicsPane.tsx` | confirmed (1.1.2) |

## Design Decisions

**Decision**: Apply visibility and active state via CSS classes (`pc-pane-visible`/`pc-pane-hidden`, `active`) rather than inline styles.
**Rationale**: Delegates appearance control to stylesheets, supporting theme switching and design system consistency.
**Approved**: pending

**Decision**: Render a `ConnectorAnchor` child inside each topic button.
**Rationale**: Indicates this component participates in a visual linking/diagramming system where topics connect to other pane elements.
**Approved**: pending

**Decision**: Leave `activeIndex` allowed to be `undefined` or out-of-bounds, with no default active selection.
**Rationale**: Leaves the choice of a default selection to the parent component's own logic.
**Approved**: pending

**Decision**: Identify the active topic by its array index (`activeIndex`, `onSelectTopic(index)`) rather than by object identity or a stable key such as `messageIndex`.
**Rationale**: Keeps selection state simple and matches the source's array-index model. The cost is connascence of position: reordering or inserting topics can silently shift which topic `activeIndex` points at. This is recorded as known debt rather than fixed here, since the source does not implement stable-key selection.
**Approved**: pending
## Compliance

| Check | Status | Category |
|-------|--------|----------|
| should-follow-wai-aria-authoring-practices ([adc.guideline.implementing.accessibility.accessibility](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/3d970d6a-2d71-48f3-9f84-69c1d823d6e8)) | passed | Accessibility |
| must-support-keyboard-and-switch-control ([adc.guideline.implementing.accessibility.accessibility](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/3d970d6a-2d71-48f3-9f84-69c1d823d6e8)) | partial | Accessibility |
| must-fully-support-screen-readers ([adc.guideline.implementing.accessibility.accessibility](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/3d970d6a-2d71-48f3-9f84-69c1d823d6e8)) | partial | Accessibility |
| must-size-targets-for-accurate-input ([adc.guideline.implementing.ui.touch-click-targets](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/73b254b4-c611-434a-a9f4-67c8a7155576)) | partial | Accessibility |
| must-meet-wcag-aa-contrast ([adc.guideline.implementing.accessibility.accessibility](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/3d970d6a-2d71-48f3-9f84-69c1d823d6e8)) | partial | Accessibility |
| should-use-dynamic-type-throughout ([adc.guideline.implementing.accessibility.dynamic-type](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/9dae85c5-85ff-4dd1-9bc4-5e923452dba8)) | partial | Accessibility |
| must-make-user-facing-strings-localizable ([adc.guideline.implementing.internationalization.localization](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/57cbdb9d-4cf7-4a39-bdd8-99d28be983ca)) | failed | Internationalization |
| should-store-in-platform-resource-files ([adc.guideline.implementing.internationalization.localization](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/57cbdb9d-4cf7-4a39-bdd8-99d28be983ca)) | failed | Internationalization |
| should-separate-ui-logic-and-data ([adc.principle.separation-of-concerns](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/1357be12-5a58-4143-a570-849c114770c5)) | passed | Best Practices |
| must-unit-test-business-logic ([adc.guideline.implementing.testing.testing](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/42220186-4305-45cd-8e7d-a8d1172b6fbd)) | passed | Best Practices |

The passed `should-follow-wai-aria-authoring-practices` row rests on the source's use of semantic `<button>`, `<ul>`, and `<li>` elements whose accessible names come from topic title text content; `must-fully-support-screen-readers` is partial because the active topic is conveyed only by the `active` class, with no `aria-current` or `aria-pressed` attribute; `must-support-keyboard-and-switch-control` is partial because buttons in a `pc-pane-hidden` pane stay in the DOM and nothing in the source makes them inert or `aria-hidden`; other partial rows reflect that touch-target sizing, color contrast, and font scaling are defined in an external stylesheet this component's source does not show; the failed rows reflect the "Topics" header being a hardcoded string literal in `TopicsPane.tsx` rather than a resource lookup. `should-separate-ui-logic-and-data` passes because `TopicsPane.tsx` is pure presentation over its props with no business logic of its own, while `must-unit-test-business-logic` fails because no test exercises it.

## Change History

| Version | Date | Author | Summary |
|---------|------|--------|---------|
| 1.1.3 | 2027-01-01 | Mike Fullerton | Compliance cites guideline rules in place of the retired compliance checks |
| 1.1.2 | 2026-11-14 | Mike Fullerton | Downgraded screen-reader and keyboard compliance to partial, merged the duplicate index-selection decisions, cut flags, analytics and logging to None, fixed the privacy and label claims, added a Windows deep-linking row, a duplicate-messageIndex edge case and four test vectors, and chose ItemsControl for WinUI 3. |
| 1.1.1 | 2026-09-25 | Mike Fullerton | Added best-practices compliance rows (separation-of-concerns: passed, unit-test-coverage: failed). |
| 1.1.0 | 2026-09-22 | Mike Fullerton | Lint pass: renamed requirements to subject-only kebab-case; clarified the connector-anchor id format and reworded the selection-callback requirement; corrected Configuration to reflect that all props are required with no defaults; fixed the WinUI visibility API and made SwiftUI/Compose selection parent-controlled; rebuilt Compliance with valid checks and links; reformatted Design Decisions and recorded index-based selection as known debt; marked Feature Flags/Analytics/Logging as recommendations rather than observed behavior; corrected the web tap-target guidance to WCAG 2.5.8; resolved the Deep Linking/Platform Notes contradiction; clarified the Localization key as a recommended externalization target; and added connector-anchor to depends-on |
| 1.0.0 | 2026-09-22 | Claude Haiku 4.5 | Initial creation from source code analysis |
