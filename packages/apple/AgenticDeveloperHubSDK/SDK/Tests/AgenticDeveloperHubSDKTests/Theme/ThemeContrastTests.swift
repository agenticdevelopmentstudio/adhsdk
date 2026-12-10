import Testing
import Foundation
@testable import AgenticDeveloperHubSDK

/// Every theme meets WCAG AA, and its Increase Contrast pair meets more
/// (contract 10.1).
@Suite("Theme contrast")
struct ThemeContrastTests {

    @Test("every built-in theme meets WCAG AA", arguments: BuiltInThemes.all)
    func builtInThemesMeetAA(theme: ColorTheme) {
        let palette = SemanticPalette(theme: theme)
        #expect(palette.contrast == .standard)
        let shortfalls = palette.contrastShortfalls(for: .standard)
        #expect(shortfalls.isEmpty, "\(theme.name): \(shortfalls)")
    }

    @Test("every built-in theme's Increase Contrast pair meets the stronger table",
          arguments: BuiltInThemes.all)
    func increasedPairMeetsItsTable(theme: ColorTheme) {
        let palette = SemanticPalette(theme: theme, contrast: .increased)
        #expect(palette.contrast == .increased)
        let shortfalls = palette.contrastShortfalls(for: .increased)
        #expect(shortfalls.isEmpty, "\(theme.name): \(shortfalls)")
        // The pair is a pair: it meets the standard table too.
        #expect(palette.contrastShortfalls(for: .standard).isEmpty, "\(theme.name)")
    }

    @Test("the increased pair's primary text is at least as strong as the standard one",
          arguments: BuiltInThemes.all)
    func increasedIsNoWeaker(theme: ColorTheme) {
        let standard = SemanticPalette(theme: theme)
        let increased = SemanticPalette(theme: theme, contrast: .increased)
        let before = standard.color(.primaryText).contrastRatio(against: standard.color(.windowBackground))
        let after = increased.color(.primaryText).contrastRatio(against: increased.color(.windowBackground))
        #expect(after + 0.005 >= before, "\(theme.name): \(before) → \(after)")
    }

    /// The placeholder is a field's only label (a search field's Search), so
    /// it is held to AA on the field's fill in every theme, with and without
    /// Increase Contrast.
    @Test("every built-in theme's placeholder meets 4.5:1 on the control background",
          arguments: BuiltInThemes.all, [ThemeContrast.standard, .increased])
    func placeholderMeetsAA(theme: ColorTheme, level: ThemeContrast) {
        let palette = SemanticPalette(theme: theme, contrast: level)
        let window = palette.color(.windowBackground)
        let fill = palette.color(.controlBackground).composited(over: window)
        let ratio = palette.color(.placeholderText).composited(over: fill).contrastRatio(against: fill)
        #expect(ratio + 0.005 >= 4.5, "\(theme.name) \(level): \(ratio)")
        #expect(level.requirements.contains {
            $0.role == .placeholderText && $0.backdrops.contains(.controlBackground) && $0.minimum >= 4.5
        })
    }

    @Test("the increased table asks for more than the standard one")
    func tablesAreOrdered() {
        func minimum(_ level: ThemeContrast, _ role: ThemeRole) -> Double? {
            level.requirements.first { $0.role == role }?.minimum
        }
        #expect(minimum(.standard, .primaryText) == 4.5)
        #expect(minimum(.increased, .primaryText) == 7.0)
        #expect(minimum(.standard, .accent) == 3.0)
        #expect(minimum(.increased, .accent) == 4.5)
    }

    @Test("ensuringContrast leaves a colour that already passes alone")
    func passingColourUntouched() {
        let white = RGBAColor.opaqueWhite
        let black = RGBAColor.opaqueBlack
        #expect(black.ensuringContrast(4.5, against: white) == black)
    }

    @Test("ensuringContrast moves a failing colour until it passes")
    func failingColourMoves() {
        let backdrop = RGBAColor(red: 0.5, green: 0.5, blue: 0.5, alpha: 1)
        let faint = RGBAColor(red: 0.55, green: 0.55, blue: 0.55, alpha: 1)
        let fixed = faint.ensuringContrast(4.5, against: backdrop)
        #expect(fixed.contrastRatio(against: backdrop) + 0.005 >= 4.5)
    }

    @Test("a theme whose text is too faint is repaired, not reported")
    func faintThemeIsRepaired() {
        let grey = RGBAColor(red: 0.45, green: 0.45, blue: 0.45, alpha: 1)
        let theme = ColorTheme(
            name: "Faint", appearance: .dark,
            foreground: grey,
            background: RGBAColor(red: 0.3, green: 0.3, blue: 0.3, alpha: 1),
            cursor: grey,
            selection: grey,
            ansi: BuiltInThemes.all[0].ansi
        )
        #expect(SemanticPalette(theme: theme).contrastShortfalls(for: .standard).isEmpty)
        #expect(SemanticPalette(theme: theme, contrast: .increased).contrastShortfalls(for: .increased).isEmpty)
    }
}
