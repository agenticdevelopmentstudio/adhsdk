import Testing
import AppKit
import AgenticDeveloperHubSDK
@testable import AgenticDeveloperHubSDKUI

/// Relocated from AgenticDeveloperHubSDK's `Tests/AgenticDeveloperHubSDKMacOSTests/Theme/`.
/// It tests the `Themed*` view family (`ThemedLabel`, `ThemedButton`,
/// `ThemedTextField`, `ThemedBox`, `ThemedTableRowView`, `ThemedTableView`,
/// `ThemedScrollView`), which moved here in the same step — its old home
/// stopped compiling it once those types (and their `internal` `palette`
/// property, reached only through `@testable import AgenticDeveloperHubSDKUI`)
/// no longer lived in `AgenticDeveloperHubSDKMacOS` itself.
@MainActor
@Suite("Themed controls (color + typography + border)")
struct ThemedControlsTests {

    private var palette: SemanticPalette { SemanticPalette(theme: BuiltInThemes.solarizedDark) }
    private var lightPalette: SemanticPalette { SemanticPalette(theme: BuiltInThemes.solarizedLight) }

    @Test("ThemedLabel applies its color role and typography role")
    func label() {
        let label = ThemedLabel(string: "Hi", role: .secondaryText, textRole: .caption)
        label.applyTheme(palette)
        #expect(label.textColor == palette.nsColor(.secondaryText))
        #expect(label.font?.pointSize == palette.font(.caption).pointSize)
    }

    @Test("ThemedButton uses onAccent text and the button font")
    func button() {
        let button = ThemedButton(title: "Go")
        button.applyTheme(palette)
        let attrs = button.attributedTitle.attributes(at: 0, effectiveRange: nil)
        #expect((attrs[.foregroundColor] as? NSColor) == palette.onAccentTextColor)
        #expect((attrs[.font] as? NSFont)?.pointSize == palette.font(.button).pointSize)
    }

    @Test("ThemedSearchField keeps the caller's control size while a regular bezel holds the text")
    func searchFieldKeepsChosenControlSize() {
        let regular = NSFont.systemFontSize(for: .regular)
        #expect(ThemedSearchField.controlSize(forPointSize: regular, chosen: .regular) == .regular)
        #expect(ThemedSearchField.controlSize(forPointSize: regular, chosen: .small) == .small)
        #expect(ThemedSearchField.controlSize(forPointSize: regular + 1, chosen: .mini) == .mini)
    }

    @Test("ThemedSearchField grows its bezel with large text, never shrinking a chosen size")
    func searchFieldGrowsWithText() {
        // Just past what a regular bezel holds, and well past what a large one does.
        let bigger = NSFont.systemFontSize(for: .regular) + 2
        #expect(ThemedSearchField.controlSize(forPointSize: bigger, chosen: .regular) == .large)
        #expect(ThemedSearchField.controlSize(forPointSize: bigger, chosen: .small) == .large)
        let huge = ThemedSearchField.controlSize(
            forPointSize: NSFont.systemFontSize(for: .large) + 6, chosen: .regular)
        if #available(macOS 26.0, *) {
            #expect(huge == .extraLarge)
            #expect(ThemedSearchField.controlSize(forPointSize: bigger, chosen: .extraLarge) == .extraLarge)
        } else {
            #expect(huge == .large)
        }
    }

    @Test("ThemedSearchField at the default text size keeps a caller's small control size")
    func searchFieldKeepsSmallAtDefaultText() {
        let field = ThemedSearchField(placeholder: "Find")
        field.controlSize = .small
        field.applyTheme(palette)
        if palette.font(.body).pointSize <= NSFont.systemFontSize(for: .regular) + 1 {
            #expect(field.controlSize == .small)
        }
        #expect(field.font?.pointSize == palette.font(.body).pointSize)
    }

    /// The stock bezel is a tint of what is behind it, which the palette
    /// never sees; the placeholder's contrast is measured on the control
    /// background, so that is what the field is filled with.
    @Test("ThemedSearchField fills its bezel with the control background")
    func searchFieldFillsFromPalette() throws {
        let field = ThemedSearchField(placeholder: "Search")
        field.applyTheme(palette)
        #expect(field.fill == palette.controlBackgroundColor)
        #expect(field.edge == palette.borderColor)
        #expect(field.layer?.backgroundColor == palette.controlBackgroundColor.cgColor)
        #expect(field.layer?.borderColor == palette.borderColor.cgColor)
        #expect(!field.isBezeled)
        let color = field.placeholderAttributedString?
            .attribute(.foregroundColor, at: 0, effectiveRange: nil) as? NSColor
        #expect(color == palette.placeholderTextColor)
        field.applyTheme(lightPalette)
        #expect(field.fill == lightPalette.controlBackgroundColor)
        #expect(field.layer?.backgroundColor == lightPalette.controlBackgroundColor.cgColor)
    }

    /// Unbezeled, a search field cell put the text edge to edge and the field
    /// editor over the magnifier; the themed cell keeps both between the
    /// buttons, a padded line tall, at the largest text size too.
    @Test("ThemedSearchField keeps its text, drawn or edited, between the buttons and inside the bezel")
    func searchFieldPlacesTextBetweenButtons() throws {
        let field = ThemedSearchField(placeholder: "Search")
        field.applyTheme(palette)
        // xxxLarge's body size; set after the theme, which sets the font.
        field.font = NSFont.systemFont(ofSize: 13 * 1.6)
        let cell = try #require(field.cell as? ThemedSearchFieldCell)
        #expect(cell.placesTextForLayerBezel)
        let font = try #require(field.font)
        let line = ceil(font.ascender - font.descender + font.leading)
        #expect(field.intrinsicContentSize.height >= line + 2 * ThemedSearchFieldCell.verticalPadding)

        field.frame = NSRect(x: 0, y: 0, width: 240, height: field.intrinsicContentSize.height)
        let text = cell.searchTextRect(forBounds: field.bounds)
        #expect(text.minX >= cell.searchButtonRect(forBounds: field.bounds).maxX)
        #expect(text.maxX <= cell.cancelButtonRect(forBounds: field.bounds).minX)
        #expect(text.minY > field.bounds.minY && text.maxY < field.bounds.maxY)
        #expect(cell.drawingRect(forBounds: field.bounds) == text)

        let window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 260, height: 80),
            styleMask: [.borderless], backing: .buffered, defer: true)
        window.contentView?.addSubview(field)
        #expect(window.makeFirstResponder(field))
        let editor = try #require(field.currentEditor())
        let editedFrame = try #require(editor.superview).frame
        #expect(editedFrame.minX >= text.minX - 1)
        #expect(editedFrame.maxX <= text.maxX + 1)
    }

    @Test("ThemedSearchFieldCell's text rect is one centred line between the buttons")
    func searchFieldCellTextRect() {
        let rect = ThemedSearchFieldCell.textRect(
            bounds: NSRect(x: 0, y: 0, width: 200, height: 34), lineHeight: 26,
            searchButton: NSRect(x: 2, y: 4, width: 26, height: 26),
            cancelButton: NSRect(x: 172, y: 4, width: 26, height: 26))
        #expect(rect == NSRect(x: 32, y: 4, width: 136, height: 26))
    }

    @Test("ThemedTextField uses the control background and body font")
    func textField() {
        let field = ThemedTextField(string: "x")
        field.applyTheme(palette)
        #expect(field.backgroundColor == palette.controlBackgroundColor)
        #expect(field.font?.pointSize == palette.font(.body).pointSize)
    }

    @Test("ThemedBox strokes only when a stroke role is set, and tracks the palette")
    func box() {
        let bordered = ThemedBox(fill: .surface, stroke: .outline)
        bordered.applyTheme(palette)
        #expect(bordered.layer?.borderWidth == 1)
        let darkFill = bordered.layer?.backgroundColor
        bordered.applyTheme(lightPalette)
        #expect(bordered.layer?.backgroundColor != darkFill)   // wired to the palette

        let plain = ThemedBox(fill: .surface, stroke: nil)
        plain.applyTheme(palette)
        #expect(plain.layer?.borderWidth == 0)
    }

    @Test("ThemedTableRowView tracks the palette across a theme change")
    func tableRow() {
        let row = ThemedTableRowView(frame: .zero)
        // A reused, pooled row must adopt the new palette (its selection fill
        // would otherwise stay frozen at the palette captured when it was created).
        row.applyTheme(lightPalette)
        #expect(row.palette == lightPalette)
        row.applyTheme(palette)
        #expect(row.palette == palette)
    }

    @Test("ThemedTableView paints its role, not the system control background")
    func tableView() {
        let table = ThemedTableView(role: .surface)
        table.applyTheme(palette)
        #expect(table.backgroundColor == palette.nsColor(.surface))
        #expect(table.gridColor == palette.nsColor(.divider))
        // Banding comes from a system color pair the palette cannot reach.
        #expect(table.usesAlternatingRowBackgroundColors == false)
    }

    /// AppKit copies header cells (`NSCell` is `NSCopying`) with a bitwise
    /// `NSCopyObject`, which hands the copy the original's Swift references
    /// without retaining them, so any reference the cell stored was freed
    /// under whichever cell let go second — a SIGSEGV in
    /// `ThemedTableHeaderView.draw(_:)`. Whether a use-after-free shows up
    /// depends on the allocator, so this checks the cause instead: the cell
    /// stores nothing, and a copy draws with the palette of the header view
    /// it is drawn in.
    @Test("ThemedTableHeaderCell stores nothing a bitwise copy could over-release")
    func headerCellCopyHoldsNoReferences() throws {
        let original = ThemedTableHeaderCell(textCell: "Name")
        #expect(Mirror(reflecting: original).children.isEmpty)
        let copy = try #require(original.copy() as? ThemedTableHeaderCell)
        let header = ThemedTableHeaderView()
        header.applyTheme(palette)
        #expect(copy.palette(in: header) == palette)
        header.applyTheme(lightPalette)
        #expect(copy.palette(in: header) == lightPalette)
        #expect(copy.palette(in: NSTableHeaderView()) == nil)
    }

    @Test("the themed header cell keeps the accessibility identifier and label of the cell it replaces")
    func themedHeaderCellKeepsAccessibility() {
        let plain = NSTableHeaderCell(textCell: "")
        plain.setAccessibilityIdentifier("billing.repos.table.header.icon")
        plain.setAccessibilityLabel("Icon")

        let themed = ThemedTableHeaderView.themedCell(replacing: plain, title: "")

        #expect(themed.accessibilityIdentifier() == "billing.repos.table.header.icon")
        #expect(themed.accessibilityLabel() == "Icon")
    }

    @Test("ThemedSeparatorView is an auto layout view, hairline height and all")
    func separator() {
        let separator = ThemedSeparatorView(role: .divider)
        separator.applyTheme(palette)
        #expect(separator.layer?.backgroundColor == palette.nsColor(.divider).cgColor)

        // It activates a height constraint on itself in `init`, so it only
        // works under auto layout — and a caller who left the autoresizing
        // translation on got a hairline nailed to (0, 0, 0, 0) by required
        // constraints, which dragged everything positioned off its edges to
        // zero with it. `InlineChatView`'s composer was crushed to nothing
        // that way, on screen, with no constraint conflict logged.
        #expect(separator.translatesAutoresizingMaskIntoConstraints == false)
        let heights = separator.constraints.filter { $0.firstAttribute == .height }
        #expect(heights.count == 1)
        #expect(heights.first?.constant == 1)
    }

    @Test("ThemedTableView leaves the role of the scroll view hosting it alone")
    func tableViewDoesNotRestyleItsHost() {
        // A table fills its clip view, so the host's backdrop is the host's
        // business. Reaching out to recolor it would override a deliberately
        // different role (a `.surface` list inside a `.windowBackground` scroll
        // view) — and only from the *second* theme change onward, since
        // `enclosingScrollView` is still nil when the observer first fires.
        let table = ThemedTableView(role: .surface)
        let scroll = ThemedScrollView(frame: .zero)
        scroll.documentView = table
        // Theme the host explicitly: its constructor seeds from the ambient
        // `ThemeManager.shared`, which another suite in this process may have
        // pointed at a different theme. The claim under test is that the table
        // does not *change* the host, so pin the host first and re-check it.
        scroll.applyTheme(palette)
        table.applyTheme(palette)
        #expect(scroll.backgroundColor == palette.nsColor(.windowBackground))
        #expect(table.backgroundColor == palette.nsColor(.surface))
    }
}
