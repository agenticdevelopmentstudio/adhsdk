import Foundation

/// How much contrast a `SemanticPalette` guarantees between its text and the
/// surfaces the text is drawn on.
///
/// Every palette meets one of these by construction: after the roles resolve
/// (override or derived), any role that falls short of its requirement is
/// moved toward black or white, whichever reads better on its backdrop,
/// until it meets it. A theme that already meets them is drawn exactly as its
/// designer wrote it; an imported low-contrast scheme is made legible rather
/// than refused.
public enum ThemeContrast: String, CaseIterable, Sendable {
    /// WCAG 2.2 level AA: 4.5:1 for text (1.4.3), 3:1 for the accent and
    /// status colours and the focus outline (1.4.11). Placeholder text is
    /// held to 4.5:1 on the control background, the fill of every themed
    /// field: a search field's placeholder is its only label on screen
    /// (Search), so it is read, not merely hinted. Tertiary text is an
    /// inactive control's, which 1.4.3 exempts.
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

    private static func graphics(_ minimum: Double) -> [ContrastRequirement] {
        [ThemeRole.accent, .success, .warning, .danger, .info, .outline].map {
            ContrastRequirement($0, on: [.windowBackground], minimum: minimum)
        }
    }

    private static let standardRequirements: [ContrastRequirement] =
        graphics(3.0) + text(4.5, onFills: 4.5)
        + [ContrastRequirement(.placeholderText, on: [.controlBackground], minimum: 4.5)]

    private static let increasedRequirements: [ContrastRequirement] =
        graphics(4.5)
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
        var amount = 0.05
        while amount < 1 {
            let candidate = blended(withFraction: amount, of: target)
            if ratio(candidate) >= minimum { return candidate }
            amount += 0.05
        }
        return target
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
    static func enforce(_ requirements: [ContrastRequirement], on map: inout [ThemeRole: RGBAColor]) {
        guard let window = map[.windowBackground] else { return }
        for requirement in requirements {
            guard var color = map[requirement.role] else { continue }
            for backdropRole in requirement.backdrops {
                guard let backdrop = map[backdropRole] else { continue }
                color = color.ensuringContrast(requirement.minimum, against: backdrop.composited(over: window))
            }
            map[requirement.role] = color
        }
    }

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
