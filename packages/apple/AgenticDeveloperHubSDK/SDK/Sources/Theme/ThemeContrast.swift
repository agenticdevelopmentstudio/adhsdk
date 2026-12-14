import Foundation

/// How much contrast a `SemanticPalette` guarantees between its text and the
/// surfaces the text is drawn on.
///
/// Every palette meets one of these by construction: after the roles resolve
/// (override or derived), any role that falls short of its requirement is
/// moved toward black or white, whichever reads better on its backdrop,
/// until it clears it by `SemanticPalette.renderingHeadroom`, the margin the
/// screen's colour management and rounding take back. A theme that already
/// clears them is drawn exactly as its designer wrote it; an imported low-contrast scheme is made legible rather
/// than refused.
public enum ThemeContrast: String, CaseIterable, Sendable {
    /// WCAG 2.2 level AA: 4.5:1 for text (1.4.3), the accent and status
    /// colours included, since they are drawn as text too, and 3:1 for the
    /// focus outline (1.4.11). Placeholder text is
    /// held to 4.5:1 on the control background, the fill of every themed
    /// field: a search field's placeholder is its only label on screen
    /// (Search), so it is read, not merely hinted. Tertiary text is held to
    /// 4.5:1 on every text surface too: it carries information (a note's
    /// preview line, a card's subtitle, a caption), not only an inactive
    /// control's label, which 1.4.3 would exempt.
    case standard
    /// The Increase Contrast pair of every theme, used while the system's
    /// Increase Contrast setting is on: the backdrop and the ink are each
    /// moved halfway to their extremes (`ColorTheme.increasingContrast()`),
    /// then text is held to 7:1 (WCAG AAA, 1.4.6), tertiary and placeholder
    /// text to 4.5:1, and the accents, borders and outline to the 3:1 and
    /// 4.5:1 below. Text on a coloured fill (the selection, an accent
    /// button, the send button) stays at 4.5:1: the fill is the theme's own
    /// colour, kept so it still reads as the accent, and on a mid-tone fill
    /// even black or white can top out near 5:1.
    case increased
    /// The theme's roles exactly as they resolve, no role moved: what the
    /// cross-platform `semantic-palette-*` conformance vectors pin, since
    /// they specify the derivation, which the contrast pass then adjusts.
    /// No app draws with it.
    case unadjusted

    /// What this level holds the palette to.
    public var requirements: [ContrastRequirement] {
        switch self {
        case .standard: return Self.standardRequirements
        case .increased: return Self.increasedRequirements
        case .unadjusted: return []
        }
    }

    /// The ratio every *ink* colour is held to against the backdrops it is
    /// drawn on: the sixteen ANSI colours as the terminal draws them, and the
    /// syntax colours as the source editor and the code highlighter draw
    /// them (`SemanticPalette.legibleText(_:)`). WCAG 1.4.3's 4.5:1 at both
    /// levels: these colours carry meaning by hue (a string is green, an
    /// error red), so they are moved in lightness only, and the 7:1 the
    /// Increase Contrast pair asks of body text would wash most of them out
    /// to near white or black. `nil` at `.unadjusted`, which moves nothing.
    public var inkMinimum: Double? {
        switch self {
        case .standard, .increased: return 4.5
        case .unadjusted: return nil
        }
    }

    /// The surfaces body text is drawn on.
    static let textBackdrops: [ThemeRole] =
        [.windowBackground, .surface, .elevatedSurface, .controlBackground, .card]

    private static func text(_ minimum: Double, onFills fillMinimum: Double) -> [ContrastRequirement] {
        [
            ContrastRequirement(.primaryText, on: textBackdrops, minimum: minimum),
            ContrastRequirement(.secondaryText, on: textBackdrops, minimum: minimum),
            ContrastRequirement(.personaText, on: [.personaBubble], minimum: minimum),
            ContrastRequirement(.userText, on: [.userBubble], minimum: minimum),
            ContrastRequirement(.personaName, on: [.chatSurface], minimum: minimum),
            ContrastRequirement(.userName, on: [.chatSurface], minimum: minimum),
            ContrastRequirement(.timestampText, on: [.chatSurface], minimum: minimum),
            ContrastRequirement(.thinkingDoneText, on: [.chatSurface], minimum: minimum),
            ContrastRequirement(.thinkingIdleText, on: [.chatSurface], minimum: minimum),
            ContrastRequirement(.selectionText, on: [.selection], minimum: fillMinimum),
            ContrastRequirement(.onAccentText, on: [.accent], minimum: fillMinimum),
            ContrastRequirement(.sendButtonText, on: [.sendButton], minimum: fillMinimum),
        ]
    }

    /// The accent and status colours are drawn as text as well as graphics
    /// (a link, a tinted button's title, a status label), so they are held
    /// to the 4.5:1 text minimum (1.4.3) on every text surface, at both
    /// levels; the 3:1 graphics minimum alone left Solarized Dark's accent
    /// text at 4.08:1 on screen.
    private static let colouredInk: [ContrastRequirement] =
        [ThemeRole.accent, .success, .warning, .danger, .info].map {
            ContrastRequirement($0, on: textBackdrops, minimum: 4.5)
        }

    private static func outline(_ minimum: Double) -> [ContrastRequirement] {
        [ContrastRequirement(.outline, on: [.windowBackground], minimum: minimum)]
    }

    private static let standardRequirements: [ContrastRequirement] =
        colouredInk + outline(3.0) + text(4.5, onFills: 4.5)
        + [
            ContrastRequirement(.tertiaryText, on: textBackdrops, minimum: 4.5),
            ContrastRequirement(.placeholderText, on: [.controlBackground], minimum: 4.5),
        ]

    private static let increasedRequirements: [ContrastRequirement] =
        colouredInk + outline(4.5)
        + [ContrastRequirement(.border, on: [.windowBackground], minimum: 3.0)]
        + text(7.0, onFills: 4.5)
        + [
            ContrastRequirement(.tertiaryText, on: textBackdrops, minimum: 4.5),
            ContrastRequirement(.placeholderText, on: [.controlBackground], minimum: 4.5),
        ]
}

/// One role held to a contrast ratio against each of the roles it is drawn on.
public struct ContrastRequirement: Equatable, Sendable {
    public let role: ThemeRole
    public let backdrops: [ThemeRole]
    public let minimum: Double

    public init(_ role: ThemeRole, on backdrops: [ThemeRole], minimum: Double) {
        self.role = role
        self.backdrops = backdrops
        self.minimum = minimum
    }
}

/// A requirement a palette does not meet: `role` on `backdrop` at `ratio`.
public struct ContrastShortfall: Equatable, Sendable, CustomStringConvertible {
    public let role: ThemeRole
    public let backdrop: ThemeRole
    public let ratio: Double
    public let minimum: Double

    public var description: String {
        "\(role.rawValue) on \(backdrop.rawValue): \(String(format: "%.2f", ratio)) < \(minimum)"
    }
}

extension RGBAColor {
    /// `self`, or `self` moved toward black or white (whichever reads better
    /// on `backdrop`) just far enough to reach `minimum` against it. A
    /// translucent `self` is measured composited over `backdrop`. When even
    /// black or white falls short (a mid-grey backdrop at 7:1), that extreme
    /// is the answer: as close as the backdrop allows.
    public func ensuringContrast(_ minimum: Double, against backdrop: RGBAColor) -> RGBAColor {
        func ratio(_ color: RGBAColor) -> Double {
            color.composited(over: backdrop).contrastRatio(against: backdrop)
        }
        if ratio(self) >= minimum { return self }
        let target = backdrop.bestTextColor()
        // Steps of 0.01, so a colour moves only as far as it must: 0.05 could
        // overshoot past a dimmer role the theme ranks above it.
        var amount = 0.01
        while amount < 1 {
            let candidate = blended(withFraction: amount, of: target)
            if ratio(candidate) >= minimum { return candidate }
            amount += 0.01
        }
        return target
    }
}

extension RGBAColor {
    /// The colour's HSL lightness (0 = black, 1 = white).
    public var hslLightness: Double {
        (Swift.max(red, green, blue) + Swift.min(red, green, blue)) / 2
    }

    /// The colour's HSL hue in degrees (0 ..< 360), 0 for a grey.
    public var hslHue: Double {
        let maxC = Swift.max(red, green, blue)
        let delta = maxC - Swift.min(red, green, blue)
        guard delta > 0 else { return 0 }
        var hue: Double
        switch maxC {
        case red: hue = ((green - blue) / delta).truncatingRemainder(dividingBy: 6)
        case green: hue = (blue - red) / delta + 2
        default: hue = (red - green) / delta + 4
        }
        hue *= 60
        return hue < 0 ? hue + 360 : hue
    }

    /// The colour's HSL saturation (0 = grey).
    public var hslSaturation: Double {
        let maxC = Swift.max(red, green, blue)
        let delta = maxC - Swift.min(red, green, blue)
        guard delta > 0 else { return 0 }
        return Swift.min(1, delta / (1 - abs(2 * hslLightness - 1)))
    }

    /// `self` with its HSL lightness set to `lightness` (clamped 0…1), its hue,
    /// saturation and alpha kept: the same colour, lighter or darker.
    public func withHSLLightness(_ lightness: Double) -> RGBAColor {
        let hue = hslHue
        let lightness = Swift.min(1, Swift.max(0, lightness))
        let chroma = (1 - abs(2 * lightness - 1)) * hslSaturation
        let second = chroma * (1 - abs((hue / 60).truncatingRemainder(dividingBy: 2) - 1))
        let base = lightness - chroma / 2
        let (red, green, blue): (Double, Double, Double)
        switch hue {
        case ..<60: (red, green, blue) = (chroma, second, 0)
        case ..<120: (red, green, blue) = (second, chroma, 0)
        case ..<180: (red, green, blue) = (0, chroma, second)
        case ..<240: (red, green, blue) = (0, second, chroma)
        case ..<300: (red, green, blue) = (second, 0, chroma)
        default: (red, green, blue) = (chroma, 0, second)
        }
        return RGBAColor(red: red + base, green: green + base, blue: blue + base, alpha: alpha)
    }

    /// `self`, or `self` made lighter or darker, its hue and saturation kept,
    /// just far enough to reach `minimum` against every one of `backdrops`.
    ///
    /// It moves toward white on a dark first backdrop and toward black on a
    /// light one, in steps of 0.005 of lightness, so the answer is the
    /// nearest passing shade of the same colour. When even the extreme falls
    /// short, the extreme is the answer: as close as the backdrops allow. A
    /// translucent `self` is measured composited over each backdrop; when no
    /// lightness reaches `minimum` at its own alpha (a theme's transparent
    /// "black", which is only ever the backdrop showing through), the colour
    /// is made opaque and searched again, because ink nobody can see is no
    /// colour to keep.
    public func ensuringContrastByLightness(_ minimum: Double, against backdrops: [RGBAColor]) -> RGBAColor {
        guard let first = backdrops.first else { return self }
        func worst(_ color: RGBAColor) -> Double {
            backdrops.map { color.composited(over: $0).contrastRatio(against: $0) }.min() ?? .infinity
        }
        if worst(self) >= minimum { return self }
        let lighter = first.bestTextColor() == .opaqueWhite
        func nearestPassing(_ start: RGBAColor) -> RGBAColor? {
            let step = 0.005
            var lightness = start.hslLightness
            while lighter ? lightness < 1 : lightness > 0 {
                lightness = lighter ? Swift.min(1, lightness + step) : Swift.max(0, lightness - step)
                let candidate = start.withHSLLightness(lightness)
                if worst(candidate) >= minimum { return candidate }
            }
            return nil
        }
        if let passing = nearestPassing(self) { return passing }
        let opaque = RGBAColor(red: red, green: green, blue: blue, alpha: 1)
        if alpha < 1, worst(opaque) >= minimum { return opaque }
        if alpha < 1, let passing = nearestPassing(opaque) { return passing }
        return opaque.withHSLLightness(lighter ? 1 : 0)
    }
}

extension ColorTheme {
    /// The roles that are surfaces, which Increase Contrast moves with the
    /// backdrop; every other declared role is ink and moves the other way.
    static let surfaceRoles: Set<ThemeRole> = [
        .windowBackground, .surface, .elevatedSurface, .controlBackground, .card,
        .chatSurface, .chatInputBackground, .personaBubble, .userBubble, .selection,
    ]

    /// This theme's Increase Contrast pair: the backdrop (and every surface it
    /// declares) moved halfway to black on a dark theme or white on a light
    /// one, and the ink (the foreground and every declared text or line role)
    /// halfway to the other. The ANSI table and the accents stay, held to
    /// `ThemeContrast.increased` by the palette. Same id, name and typography:
    /// it is the same theme, read with the setting on.
    public func increasingContrast() -> ColorTheme {
        let dark = background.isDark
        let backdropExtreme: RGBAColor = dark ? .opaqueBlack : .opaqueWhite
        let inkExtreme: RGBAColor = dark ? .opaqueWhite : .opaqueBlack
        var result = self
        result.background = background.blended(withFraction: 0.5, of: backdropExtreme)
        result.foreground = foreground.blended(withFraction: 0.5, of: inkExtreme)
        var overrides: [String: RGBAColor] = [:]
        for (key, color) in roleOverrides {
            guard let role = ThemeRole(rawValue: key) else {
                overrides[key] = color
                continue
            }
            switch role {
            case _ where Self.surfaceRoles.contains(role):
                overrides[key] = color.blended(withFraction: 0.5, of: backdropExtreme)
            case .accent, .success, .warning, .danger, .info, .cursor, .selectionEdge,
                 .sendButton, .sendButtonHover, .chatInputFocus:
                overrides[key] = color
            default:
                overrides[key] = color.blended(withFraction: 0.5, of: inkExtreme)
            }
        }
        result.roleOverrides = overrides
        return result
    }
}

extension SemanticPalette {
    /// Moves every role that falls short of `requirements` until it meets
    /// them, in the table's order (a backdrop before what is drawn on it).
    ///
    /// A role with several backdrops is passed over them again and again:
    /// moving it to clear one backdrop can undo what it had against an earlier
    /// one, so one pass is not enough. It stops when the colour meets every
    /// backdrop's ratio, when a pass changes nothing (no further move helps),
    /// or after `maximumEnforcePasses`, so a pair of backdrops that pull it
    /// opposite ways cannot loop for ever.
    static func enforce(_ requirements: [ContrastRequirement], on map: inout [ThemeRole: RGBAColor]) {
        guard let window = map[.windowBackground] else { return }
        for requirement in requirements {
            guard var color = map[requirement.role] else { continue }
            let backdrops = requirement.backdrops.compactMap { map[$0]?.composited(over: window) }
            func meets(_ minimum: Double) -> Bool {
                backdrops.allSatisfy { color.composited(over: $0).contrastRatio(against: $0) >= minimum }
            }
            // Aimed `renderingHeadroom` above the minimum, and a role already
            // there is the theme's own colour, kept exactly.
            let target = requirement.minimum + renderingHeadroom
            if meets(target) { continue }
            for _ in 0..<maximumEnforcePasses {
                let before = color
                for backdrop in backdrops {
                    color = color.ensuringContrast(target, against: backdrop)
                }
                if meets(target) || color == before { break }
            }
            map[requirement.role] = color
        }
    }

    /// The most passes `enforce` makes over one role's backdrops.
    static let maximumEnforcePasses = 8

    /// How far above its minimum `enforce` holds a role, and `legible` an ink:
    /// a colour that clears minimum plus headroom is left as the theme wrote
    /// it, and any other is moved just far enough to clear it. The ratio is
    /// computed on the palette's sRGB values, but the screen shows them colour-managed and
    /// rounded to 8 bits, which cost a role that sat exactly on 4.5:1 a
    /// hundredth: Solarized Dark's primary text on its elevated surface, the
    /// selected settings row, measured 4.49:1 on screen. The headroom keeps
    /// the pixels, not only the model, at or above the WCAG line.
    /// `contrastShortfalls` still judges against the minimum itself.
    static let renderingHeadroom = 0.1

    /// Every requirement of `level` this palette does not meet; empty for
    /// every palette built at that level, which is what the theme tests hold
    /// each built-in theme to.
    public func contrastShortfalls(for level: ThemeContrast) -> [ContrastShortfall] {
        let window = color(.windowBackground)
        var result: [ContrastShortfall] = []
        for requirement in level.requirements {
            for backdropRole in requirement.backdrops {
                let backdrop = color(backdropRole).composited(over: window)
                let ratio = color(requirement.role).composited(over: backdrop).contrastRatio(against: backdrop)
                // A hair under, from the 5 % steps, is not a shortfall a reader sees.
                if ratio + 0.005 < requirement.minimum {
                    result.append(ContrastShortfall(
                        role: requirement.role, backdrop: backdropRole,
                        ratio: ratio, minimum: requirement.minimum))
                }
            }
        }
        return result
    }
}
