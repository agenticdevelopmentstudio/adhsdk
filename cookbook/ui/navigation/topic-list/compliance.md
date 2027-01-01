
| Check | Status | Category |
|-------|--------|----------|
| should-separate-ui-logic-and-data ([adc.principle.separation-of-concerns](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/1357be12-5a58-4143-a570-849c114770c5)) | passed | Best Practices |
| must-unit-test-business-logic ([adc.guideline.implementing.testing.testing](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/42220186-4305-45cd-8e7d-a8d1172b6fbd)) | partial | Best Practices |
| must-support-keyboard-and-switch-control ([adc.guideline.implementing.accessibility.accessibility](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/3d970d6a-2d71-48f3-9f84-69c1d823d6e8)) | partial | Accessibility |
| must-fully-support-screen-readers ([adc.guideline.implementing.accessibility.accessibility](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/3d970d6a-2d71-48f3-9f84-69c1d823d6e8)) | partial | Accessibility |
| should-use-dynamic-type-throughout ([adc.guideline.implementing.accessibility.dynamic-type](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/9dae85c5-85ff-4dd1-9bc4-5e923452dba8)) | partial | Accessibility |
| must-meet-wcag-aa-contrast ([adc.guideline.implementing.accessibility.accessibility](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/3d970d6a-2d71-48f3-9f84-69c1d823d6e8)) | partial | Accessibility |
| must-support-platform-theming ([adc.guideline.implementing.ui.theming](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/5cc9773e-78de-493e-891c-2a819baf9b60)) | passed | Platform Compliance |
| should-store-in-platform-resource-files ([adc.guideline.implementing.internationalization.localization](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/57cbdb9d-4cf7-4a39-bdd8-99d28be983ca)) | passed | Internationalization |

must-support-keyboard-and-switch-control is partial: `NSOutlineView`'s default arrow-key row
navigation is never disabled or overridden, and `shouldSelectItem` gates
keyboard-driven selection the same way it gates a click; every item row's
accessible name is also its own title text, with a stable, title-derived
accessibility identifier alongside it. But drag and drop, the row context
menu and the double-click callback have no keyboard path (see **Keyboard
and assistive-technology paths** under Accessibility). must-fully-support-screen-readers is partial:
labels and an `AXPress` path exist, but no announcement is posted when
`setSections(_:)` changes the visible row set, and a disabled item is
distinguished from an enabled one by color alone with no secondary cue (see
**Announce state changes** under Accessibility and **Differentiate Without
Color** under Accessibility Options).
should-use-dynamic-type-throughout is partial because `CellMetrics.itemFont`/`headerFont`/
`titleFont` all read live palette fonts (`palette.font(.body)` etc.) rather
than a fixed point size, but this file cannot confirm whether
`SemanticPalette.font(_:)` itself scales with the system's text-size
setting. must-meet-wcag-aa-contrast is partial because every color comes from
`SemanticPalette` tokens whose actual contrast values are not stated in this
file's source. must-support-platform-theming passes because the root view, `contentStack`,
`headerView`, `footerContainer`, title label, and outline/scroll backgrounds
all repaint from `SemanticPalette` on every `ThemePaletteObserver` change
(see **repaint-on-theme-change**). should-store-in-platform-resource-files passes because
this file defines no user-facing string literal of its own - every
displayed string is caller-supplied data. `touch-target-size` is not listed:
AppKit's `.default` row-size style yields a row height well under 44×44pt,
but that check governs touch surfaces and this is a pointer/keyboard-driven
macOS list - not a defect, and not an applicable check for this control (the
44×44pt/48×48dp threshold does apply to the touch-platform translations
described in Platform Notes).

should-separate-ui-logic-and-data is passed: `TopicListViewController` renders sections and rows from `TopicListItemProtocol` values handed to it and reports selection outward, with no domain knowledge of what a topic is or what selecting it does. must-unit-test-business-logic is partial. `TopicListViewControllerTests.swift` covers preferred-width measurement, badges and emphasis (030, 031), selection applied before the view loads, the item and header context menus and the double-click callback (032-035), and drag payloads, drop validation and delivery, and the outline's pasteboard registration (036-038). `TopicListSubtitleTests.swift` covers the subtitle's drawing, its tertiary color on a disabled item, the single-line row without one, the taller subtitled row, a reused cell dropping its subtitle, and the subtitle's share of the preferred width (039-041). `TopicListSelectionTests.swift` covers the turned-off focus ring and the outlined selection row. Disabled rows' label and icon colors, selection gating, the accessibility press, user-driven selection callbacks, selection restore across a grouped-setter call on a loaded list or across a theme change, theme repaint, and the section accessibility identifier (042) have no tests in these files.

