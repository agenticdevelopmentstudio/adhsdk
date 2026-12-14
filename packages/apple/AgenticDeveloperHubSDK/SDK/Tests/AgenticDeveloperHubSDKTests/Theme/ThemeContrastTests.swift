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

    /// Tertiary text carries information (a note's preview line, a card's
    /// subtitle, a caption), so it is held to AA on every text surface in
    /// every theme, with and without Increase Contrast.
    @Test("every built-in theme's tertiary text meets 4.5:1 on every text surface",
          arguments: BuiltInThemes.all, [ThemeContrast.standard, .increased])
    func tertiaryTextMeetsAA(theme: ColorTheme, level: ThemeContrast) {
        let palette = SemanticPalette(theme: theme, contrast: level)
        let window = palette.color(.windowBackground)
        for backdrop in ThemeContrast.textBackdrops {
            let fill = palette.color(backdrop).composited(over: window)
            let ratio = palette.color(.tertiaryText).composited(over: fill).contrastRatio(against: fill)
            #expect(ratio + 0.005 >= 4.5, "\(theme.name) \(level) on \(backdrop): \(ratio)")
        }
    }

    @Test("the increased table asks for more than the standard one")
    func tablesAreOrdered() {
        func minimum(_ level: ThemeContrast, _ role: ThemeRole) -> Double? {
            level.requirements.first { $0.role == role }?.minimum
        }
        #expect(minimum(.standard, .primaryText) == 4.5)
        #expect(minimum(.increased, .primaryText) == 7.0)
        #expect(minimum(.standard, .accent) == 4.5)
        #expect(minimum(.standard, .outline) == 3.0)
        #expect(minimum(.increased, .accent) == 4.5)
        #expect(minimum(.increased, .outline) == 4.5)
    }

    @Test("accent and status colours read as text on every text surface", arguments: BuiltInThemes.all, [ThemeContrast.standard, .increased])
    func colouredInkMeetsText(theme: ColorTheme, level: ThemeContrast) {
        let palette = SemanticPalette(theme: theme, contrast: level)
        let window = palette.color(.windowBackground)
        for role in [ThemeRole.accent, .success, .warning, .danger, .info] {
            for backdrop in ThemeContrast.textBackdrops {
                let fill = palette.color(backdrop).composited(over: window)
                let ratio = palette.color(role).composited(over: fill).contrastRatio(against: fill)
                #expect(ratio + 0.005 >= 4.5, "\(theme.name) \(level) \(role) on \(backdrop): \(ratio)")
            }
        }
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

    @Test("a role the pass moves lands clear of its minimum, so the screen's rounding keeps it there",
          arguments: BuiltInThemes.all)
    func movedRoleHasHeadroom(theme: ColorTheme) {
        let adjusted = SemanticPalette(theme: theme)
        let unadjusted = SemanticPalette(theme: theme, contrast: .unadjusted)
        let window = adjusted.color(.windowBackground)
        for requirement in ThemeContrast.standard.requirements
        where adjusted.color(requirement.role) != unadjusted.color(requirement.role) {
            let ink = adjusted.color(requirement.role)
            for backdropRole in requirement.backdrops {
                let backdrop = adjusted.color(backdropRole).composited(over: window)
                let ratio = ink.composited(over: backdrop).contrastRatio(against: backdrop)
                // Black or white may top out below the headroom on a mid-tone
                // fill; the minimum itself still holds there.
                let best = backdrop.bestTextColor().contrastRatio(against: backdrop)
                let floor = Swift.min(requirement.minimum + SemanticPalette.renderingHeadroom, best)
                #expect(ratio + 0.005 >= floor,
                        "\(theme.name) \(requirement.role) on \(backdropRole): \(ratio)")
            }
        }
    }
}

/// Every colour drawn as text but chosen by the theme rather than by the role
/// table (the sixteen ANSI colours, and through `legibleText(_:)` the syntax
/// colours) meets 4.5:1 on the backdrops it is drawn on, in every built-in
/// theme, with and without Increase Contrast, its hue kept (contract 10.1).
@Suite("Ink contrast")
struct InkContrastTests {

    /// The backdrops code and terminal text sit on: the window, and the
    /// surface a source editor's caret line is painted with.
    static func backdrops(_ palette: SemanticPalette) -> [RGBAColor] {
        let window = palette.color(.windowBackground)
        return [window, palette.color(.surface).composited(over: window)]
    }

    /// The worst ratio `ink` has on any of `backdrops`.
    static func worst(_ ink: RGBAColor, on backdrops: [RGBAColor]) -> Double {
        backdrops.map { ink.composited(over: $0).contrastRatio(against: $0) }.min() ?? 0
    }

    @Test("every ANSI colour, as drawn, meets 4.5:1 on the window and the surface",
          arguments: BuiltInThemes.all, [ThemeContrast.standard, .increased])
    func ansiMeetsAA(theme: ColorTheme, level: ThemeContrast) {
        let palette = SemanticPalette(theme: theme, contrast: level)
        let backdrops = Self.backdrops(palette)
        #expect(palette.ansi.count == palette.theme.ansi.count)
        for (slot, ink) in palette.ansi.enumerated() {
            let ratio = Self.worst(ink, on: backdrops)
            #expect(ratio + 0.005 >= 4.5, "\(theme.name) \(level) ansi \(slot) \(ink.hexString): \(ratio)")
        }
    }

    @Test("an ANSI colour keeps its hue and saturation: only its lightness moves",
          arguments: BuiltInThemes.all, [ThemeContrast.standard, .increased])
    func ansiKeepsHue(theme: ColorTheme, level: ThemeContrast) {
        let palette = SemanticPalette(theme: theme, contrast: level)
        for (slot, pair) in zip(palette.theme.ansi, palette.ansi).enumerated() where pair.0 != pair.1 {
            let (written, drawn) = pair
            // Alpha is kept, unless no shade reaches the minimum at it: then
            // the colour is made opaque (a theme's transparent black).
            #expect(drawn.alpha == written.alpha || drawn.alpha == 1)
            // A colour pushed to the very end of the lightness range is white
            // or black, which has no hue left to compare.
            guard drawn.hslLightness > 0.01, drawn.hslLightness < 0.99, written.hslSaturation > 0.05 else { continue }
            let shift = abs(drawn.hslHue - written.hslHue)
            #expect(min(shift, 360 - shift) < 3,
                    "\(theme.name) \(level) ansi \(slot): \(written.hexString) → \(drawn.hexString)")
            #expect(abs(drawn.hslSaturation - written.hslSaturation) < 0.05,
                    "\(theme.name) \(level) ansi \(slot): \(written.hexString) → \(drawn.hexString)")
        }
    }

    @Test("an ANSI colour that already clears the line with headroom is drawn exactly as the theme wrote it",
          arguments: BuiltInThemes.all)
    func passingANSIUntouched(theme: ColorTheme) {
        let palette = SemanticPalette(theme: theme)
        let backdrops = Self.backdrops(palette)
        for (written, drawn) in zip(palette.theme.ansi, palette.ansi) where Self.worst(written, on: backdrops) >= 4.5 + SemanticPalette.renderingHeadroom {
            #expect(drawn == written, "\(theme.name): \(written.hexString)")
        }
    }

    @Test("Solarized Dark's bright black, its own background, becomes a legible slate")
    func solarizedBrightBlack() {
        let palette = SemanticPalette(theme: BuiltInThemes.solarizedDark)
        let written = palette.theme.ansi[8]
        let window = palette.color(.windowBackground)
        #expect(written.contrastRatio(against: window) < 1.5)
        let drawn = palette.ansi[8]
        #expect(drawn.contrastRatio(against: window) + 0.005 >= 4.5)
        #expect(drawn.hslLightness > written.hslLightness)
    }

    @Test("an unadjusted palette draws the theme's ANSI colours as written")
    func unadjustedKeepsANSI() {
        let palette = SemanticPalette(theme: BuiltInThemes.solarizedDark, contrast: .unadjusted)
        #expect(palette.ansi == palette.theme.ansi)
        #expect(ThemeContrast.unadjusted.inkMinimum == nil)
        #expect(ThemeContrast.standard.inkMinimum == 4.5)
        #expect(ThemeContrast.increased.inkMinimum == 4.5)
    }

    @Test("legibleText holds any ink to the minimum on both backdrops",
          arguments: BuiltInThemes.all, [ThemeContrast.standard, .increased])
    func legibleTextMeetsAA(theme: ColorTheme, level: ThemeContrast) {
        let palette = SemanticPalette(theme: theme, contrast: level)
        let backdrops = Self.backdrops(palette)
        // The backdrop itself, the worst ink there is, and a mid grey.
        for ink in [palette.color(.windowBackground), palette.color(.surface),
                    RGBAColor(red: 0.5, green: 0.5, blue: 0.5, alpha: 1)] {
            let ratio = Self.worst(palette.legibleText(ink), on: backdrops)
            #expect(ratio + 0.005 >= 4.5, "\(theme.name) \(level) \(ink.hexString): \(ratio)")
        }
    }

    @Test("lightness round-trips: setting a colour's own lightness gives the colour back")
    func lightnessRoundTrips() throws {
        for hex in ["DC322FFF", "859900FF", "268BD2FF", "6C71C4FF", "002B36FF", "FDF6E3FF", "808080FF"] {
            let color = try #require(RGBAColor(hexString: hex))
            let back = color.withHSLLightness(color.hslLightness)
            #expect(abs(back.red - color.red) < 1e-9 && abs(back.green - color.green) < 1e-9
                && abs(back.blue - color.blue) < 1e-9, "\(hex)")
        }
    }

    @Test("ensuringContrastByLightness lightens on a dark backdrop and darkens on a light one, hue kept")
    func lightnessDirection() throws {
        let blue = try #require(RGBAColor(hexString: "1E3A8AFF"))
        let dark = try #require(RGBAColor(hexString: "101010FF"))
        let lighter = blue.ensuringContrastByLightness(4.5, against: [dark])
        #expect(lighter.contrastRatio(against: dark) + 0.005 >= 4.5)
        #expect(lighter.hslLightness > blue.hslLightness)
        #expect(abs(lighter.hslHue - blue.hslHue) < 1)

        let yellow = try #require(RGBAColor(hexString: "FDE68AFF"))
        let darker = yellow.ensuringContrastByLightness(4.5, against: [.opaqueWhite])
        #expect(darker.contrastRatio(against: .opaqueWhite) + 0.005 >= 4.5)
        #expect(darker.hslLightness < yellow.hslLightness)
        #expect(abs(darker.hslHue - yellow.hslHue) < 1)

        // Already passing: untouched.
        #expect(RGBAColor.opaqueWhite.ensuringContrastByLightness(4.5, against: [dark]) == .opaqueWhite)
    }
}
