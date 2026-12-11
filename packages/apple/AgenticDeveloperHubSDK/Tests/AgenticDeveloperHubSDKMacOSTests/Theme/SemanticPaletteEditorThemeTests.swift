import Testing
import AppKit
// The suite names `EditorTheme.Attribute` outright, which the transitive
// import through `AgenticDeveloperHubSDKMacOS` does not bring into scope.
import CodeEditSourceEditor
@testable import AgenticDeveloperHubSDKCore
@testable import AgenticDeveloperHubSDKCoreMacOS
@testable import AgenticDeveloperHubSDKMacOS
import AgenticDeveloperHubSDKLanguage
import Foundation

/// The source editor is themed by the app's theme, not by a palette of its own.
/// These pin the two halves of that: chrome comes from the semantic roles, and
/// syntax comes from the theme's own ANSI colors, so a theme switch — including
/// to an imported `.itermcolors` scheme — actually repaints the editor.
@MainActor
@Suite("SemanticPalette → EditorTheme")
struct SemanticPaletteEditorThemeTests {

    private func palette(_ theme: ColorTheme) -> SemanticPalette { SemanticPalette(theme: theme) }

    @Test("chrome comes from the semantic roles")
    func chrome() {
        let palette = palette(BuiltInThemes.dracula)
        let editor = palette.editorTheme

        #expect(editor.background == palette.nsColor(.windowBackground))
        #expect(editor.text.color == palette.nsColor(.primaryText))
        #expect(editor.insertionPoint == palette.nsColor(.cursor))
        #expect(editor.selection == palette.nsColor(.selection))
        #expect(editor.lineHighlight == palette.nsColor(.surface))
    }

    @Test("syntax colors come from the theme's own ANSI palette, as drawn")
    func syntax() {
        let theme = BuiltInThemes.dracula
        let resolved = palette(theme)
        let editor = resolved.editorTheme
        let ansi = resolved.ansi

        #expect(editor.keywords.color == NSColor(ansi[5]))
        #expect(editor.strings.color == NSColor(ansi[2]))
        #expect(editor.characters.color == editor.strings.color)
        #expect(editor.types.color == NSColor(ansi[6]))
        #expect(editor.numbers.color == NSColor(ansi[9]))
    }

    @Test("keywords are bold and comments italic, so weight survives a theme swap")
    func emphasis() {
        let editor = palette(BuiltInThemes.solarizedLight).editorTheme
        #expect(editor.keywords.bold)
        #expect(editor.comments.italic)
        #expect(editor.text.bold == false)
    }

    @Test("switching themes changes the editor theme")
    func followsTheTheme() {
        #expect(palette(BuiltInThemes.dracula).editorTheme != palette(BuiltInThemes.solarizedLight).editorTheme)
    }

    /// A hand-authored or partially imported scheme need not carry all 16 ANSI
    /// slots. A missing slot must fall back to a semantic role rather than
    /// blanking out a whole syntax class.
    @Test("a theme short of ANSI colors falls back to semantic roles")
    func shortPalette() {
        var theme = BuiltInThemes.dracula
        theme.ansi = []
        let palette = palette(theme)
        let editor = palette.editorTheme

        #expect(editor.keywords.color == palette.nsColor(.accent))
        #expect(editor.strings.color == palette.nsColor(.success))
        #expect(editor.numbers.color == palette.nsColor(.danger))
        #expect(editor.types.color == palette.nsColor(.info))
    }

    // MARK: - Themes that state their syntax colors outright

    /// A theme imported from VS Code says what code looks like (`tokenColors`),
    /// and that beats the ANSI derivation role by role. Every built-in theme
    /// declares none, which is why every assertion above still holds unchanged.
    private func declaring(_ styles: [SyntaxRole: SyntaxStyle]) -> ColorTheme {
        BuiltInThemes.dracula.withSyntaxStyles(styles)
    }

    private func color(_ hex: String) throws -> RGBAColor {
        try #require(RGBAColor(hexString: hex))
    }

    /// **A declared style is authoritative, including its absences.** The
    /// derived `keywords` is hardcoded bold, which is the right default for a
    /// terminal-derived scheme — it has no opinion about weight. A theme that
    /// declares `keywords` as italic and nothing else has said "italic, not
    /// bold", and the hardcoded default must not add the bold back.
    @Test("a declared style beats the hardcoded emphasis, absences included")
    func declaredStyleBeatsHardcodedBold() throws {
        let declared = try color("C792EAFF")
        let resolved = palette(declaring([.keywords: SyntaxStyle(color: declared, italic: true)]))
        let editor = resolved.editorTheme

        #expect(editor.keywords.color == NSColor(resolved.legibleText(declared)))
        #expect(editor.keywords.italic)
        #expect(editor.keywords.bold == false)
    }

    /// The "No Italics" case, and the reason emphasis is carried at all:
    /// "Night Owl" and "Night Owl (No Italics)" differ in exactly one thing —
    /// `comments` is italic in one and unstyled in the other, every colour in
    /// both being identical. Drop the emphasis and the two shipped themes
    /// import to the same bytes.
    @Test("a declared style with no flags is not italic, even for comments")
    func declaredCommentsAreNotItalicByDefault() throws {
        let declared = try color("637777FF")
        let italics = declaring([.comments: SyntaxStyle(color: declared, italic: true)])
        let noItalics = declaring([.comments: SyntaxStyle(color: declared)])

        #expect(palette(noItalics).editorTheme.comments.color == NSColor(palette(noItalics).legibleText(declared)))
        #expect(palette(noItalics).editorTheme.comments.italic == false)
        #expect(palette(italics).editorTheme.comments.italic)
        #expect(palette(italics).editorTheme != palette(noItalics).editorTheme)
    }

    /// A theme need not declare all ten. A role it leaves out derives exactly
    /// as it did before any of this existed, hardcoded emphasis intact — a
    /// partial `tokenColors` must not blank out the rest of the editor.
    @Test("undeclared roles still come from the ANSI derivation, emphasis intact")
    func undeclaredRolesStillDerive() throws {
        let declared = try color("ADDB67FF")
        let theme = declaring([.strings: SyntaxStyle(color: declared, bold: true)])
        let resolved = palette(theme)
        let editor = resolved.editorTheme
        let derived = palette(BuiltInThemes.dracula).editorTheme

        #expect(editor.strings.color == NSColor(resolved.legibleText(declared)))
        #expect(editor.strings.bold)

        // `characters` shares `strings`' ANSI slot but was not declared, so it
        // keeps the derived colour rather than following its neighbour.
        #expect(editor.characters == derived.characters)
        #expect(editor.keywords == derived.keywords)
        #expect(editor.keywords.bold)
        #expect(editor.comments == derived.comments)
        #expect(editor.comments.italic)

        // Chrome is untouched: `tokenColors` has nothing to say about it.
        #expect(editor.background == derived.background)
        #expect(editor.text == derived.text)
        #expect(editor.selection == derived.selection)
        #expect(editor.insertionPoint == derived.insertionPoint)
        #expect(editor.lineHighlight == derived.lineHighlight)
        #expect(editor.invisibles == derived.invisibles)
    }

    /// The ten roles are the ten `EditorTheme` syntax fields, so a theme that
    /// declares every one of them leaves nothing deriving.
    @Test("a theme declaring all ten roles replaces every syntax field")
    func allTenRolesAreReachable() throws {
        var styles: [SyntaxRole: SyntaxStyle] = [:]
        for (index, role) in SyntaxRole.allCases.enumerated() {
            styles[role] = SyntaxStyle(color: try color(String(format: "%02X00FFFF", index)))
        }
        let resolved = palette(declaring(styles))
        let editor = resolved.editorTheme

        let painted: [SyntaxRole: EditorTheme.Attribute] = [
            .keywords: editor.keywords, .commands: editor.commands, .types: editor.types,
            .attributes: editor.attributes, .variables: editor.variables, .values: editor.values,
            .numbers: editor.numbers, .strings: editor.strings, .characters: editor.characters,
            .comments: editor.comments
        ]
        for (role, style) in styles {
            #expect(painted[role]?.color == NSColor(resolved.legibleText(style.color)),
                    "\(role.rawValue) did not take its declared colour, as drawn")
            #expect(painted[role]?.bold == false)
            #expect(painted[role]?.italic == false)
        }
    }
}

/// Every colour the source editor, the TextMate highlighter and the Git line
/// viewer draw text in meets 4.5:1 against what it is drawn on, in every
/// built-in theme, with and without Increase Contrast (contract 10.1). The
/// terminal's sixteen ANSI colours are walked in the SDK's `InkContrastTests`.
@MainActor
@Suite("Ink contrast in the editors")
struct EditorInkContrastTests {

    nonisolated static let levels: [ThemeContrast] = [.standard, .increased]

    /// The window, and the surface the caret line is painted with.
    private func backdrops(_ palette: SemanticPalette) -> [RGBAColor] {
        let window = palette.color(.windowBackground)
        return [window, palette.color(.surface).composited(over: window)]
    }

    private func worst(_ ink: RGBAColor, on backdrops: [RGBAColor]) -> Double {
        backdrops.map { ink.composited(over: $0).contrastRatio(against: $0) }.min() ?? 0
    }

    private func rgba(_ color: NSColor) throws -> RGBAColor {
        let srgb = try #require(color.usingColorSpace(.sRGB))
        return RGBAColor(red: Double(srgb.redComponent), green: Double(srgb.greenComponent),
                         blue: Double(srgb.blueComponent), alpha: Double(srgb.alphaComponent))
    }

    @Test("every syntax role's colour meets 4.5:1 on the window and the caret line",
          arguments: BuiltInThemes.all, levels)
    func syntaxRolesMeetAA(theme: ColorTheme, level: ThemeContrast) {
        let palette = SemanticPalette(theme: theme, contrast: level)
        let backdrops = backdrops(palette)
        for role in SyntaxRole.allCases {
            let ratio = worst(palette.syntaxStyle(for: role).color, on: backdrops)
            #expect(ratio + 0.005 >= 4.5, "\(theme.name) \(level) \(role.rawValue): \(ratio)")
        }
    }

    @Test("every text colour of the source editor's theme meets 4.5:1 on its background and caret line",
          arguments: BuiltInThemes.all, levels)
    func editorThemeMeetsAA(theme: ColorTheme, level: ThemeContrast) throws {
        let editor = SemanticPalette(theme: theme, contrast: level).editorTheme
        let background = try rgba(editor.background)
        let backdrops = [background, try rgba(editor.lineHighlight).composited(over: background)]
        let inks: [(String, EditorTheme.Attribute)] = [
            ("text", editor.text), ("keywords", editor.keywords), ("commands", editor.commands),
            ("types", editor.types), ("attributes", editor.attributes), ("variables", editor.variables),
            ("values", editor.values), ("numbers", editor.numbers), ("strings", editor.strings),
            ("characters", editor.characters), ("comments", editor.comments)
        ]
        for (name, attribute) in inks {
            let ratio = worst(try rgba(attribute.color), on: backdrops)
            #expect(ratio + 0.01 >= 4.5, "\(theme.name) \(level) \(name): \(ratio)")
        }
    }

    @Test("every foreground of the TextMate code theme meets 4.5:1 on the window and the surface",
          arguments: BuiltInThemes.all, levels)
    func codeThemeMeetsAA(theme: ColorTheme, level: ThemeContrast) throws {
        let palette = SemanticPalette(theme: theme, contrast: level)
        let code = CodeTheme(palette: palette)
        let backdrops = backdrops(palette)
        #expect(worst(code.foreground, on: backdrops) + 0.005 >= 4.5, "\(theme.name) \(level) foreground")
        let rules = try #require(
            try JSONSerialization.jsonObject(with: Data(code.tokenColorsJSON.utf8)) as? [[String: Any]])
        for rule in rules {
            guard let settings = rule["settings"] as? [String: Any],
                  let hex = settings["foreground"] as? String else { continue }
            let ink = try #require(VSCodeThemeImporter.color(fromHex: hex), "\(hex)")
            let ratio = worst(ink, on: backdrops)
            #expect(ratio + 0.005 >= 4.5, "\(theme.name) \(level) \(rule["scope"] ?? "") \(hex): \(ratio)")
        }
    }

    /// The diff, blame and merge views draw syntax runs over a tinted row (an
    /// added line's green, a removed line's red) and a changed word's
    /// stronger tint over that. Each ink is held to 4.5:1 on that composite.
    @Test("every syntax colour meets 4.5:1 on every Git line-viewer row and highlight",
          arguments: BuiltInThemes.all, levels)
    func lineViewerRowsMeetAA(theme: ColorTheme, level: ThemeContrast) {
        let palette = SemanticPalette(theme: theme, contrast: level)
        let rows: [LineViewerBackground] = [.none, .added, .removed, .header, .filler]
        let inks = [palette.color(.primaryText)] + SyntaxRole.allCases.map { palette.syntaxStyle(for: $0).color }
        for row in rows {
            for highlight in [nil, LineViewerBackground.emphasis] {
                let backdrop = LineViewerView.backdrop(rowBackground: row, highlight: highlight, palette: palette)
                for ink in inks {
                    let drawn = LineViewerView.legible(ink, rowBackground: row, highlight: highlight,
                                                       palette: palette)
                    let ratio = drawn.composited(over: backdrop).contrastRatio(against: backdrop)
                    let place = "\(theme.name) \(level) row \(row) highlight \(String(describing: highlight))"
                    #expect(ratio + 0.005 >= 4.5, "\(place) \(ink.hexString) → \(drawn.hexString): \(ratio)")
                }
            }
        }
    }
}
