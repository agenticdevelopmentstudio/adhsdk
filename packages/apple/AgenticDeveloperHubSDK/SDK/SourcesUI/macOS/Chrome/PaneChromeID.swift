import Foundation

/// The accessibility identifiers a pane's chrome carries: `pane.<pane>.<part>`.
///
/// A window holds several panes, and every one of them has a close button, a
/// title and a gear. A bare `pane.close` on each made the identifier name a
/// *kind* of control rather than a control, so an accessibility client or a UI
/// test that asked for it got whichever pane its walk reached first, and the
/// accessibility audit reported every window with more than one pane as
/// carrying duplicate identifiers. Qualifying each with the pane's own id makes
/// every identifier name exactly one control in its window.
///
/// The pane's id goes in the middle, never at the end, so the part stays the
/// suffix: a client that wants "a pane's close button" and does not care which
/// pane matches `pane.` … `.close` (`matches(_:part:)`, or `pane.*.close` as a
/// `dev.py ax` glob) without pinning an id. A view with no pane id — a title bar
/// built on its own, outside any pane — keeps the bare `pane.<part>`.
///
/// One answer for every piece of chrome, spelled here once (`dry`): the title
/// bar, its control cluster, the minimized strip and the pane's gear all ask.
public enum PaneChromeID {

    /// Every piece of chrome that carries an identifier per pane. The raw value
    /// is the identifier's last component(s).
    public enum Part: String, CaseIterable, Sendable {
        case title
        case icon
        case close
        case minimize
        case restore
        case zoom
        case move
        case fit
        case options
        case minimizedGlyph = "minimized.glyph"
    }

    /// `pane.<pane>.<part>`, or `pane.<part>` when there is no pane id.
    ///
    /// The pane id is reduced to letters, digits and hyphens, so a dot inside
    /// it can never be read as a component boundary and a suffix match stays
    /// exact.
    public static func identifier(_ part: Part, pane: String?) -> String {
        guard let scope = sanitized(pane) else { return "pane.\(part.rawValue)" }
        return "pane.\(scope).\(part.rawValue)"
    }

    /// Whether `identifier` names `part` of some pane, scoped or not — the
    /// "find a pane's close button by suffix" a caller that does not know the
    /// pane id uses.
    public static func matches(_ identifier: String, part: Part) -> Bool {
        guard identifier.hasPrefix("pane.") else { return false }
        if identifier == "pane.\(part.rawValue)" { return true }
        guard identifier.hasSuffix(".\(part.rawValue)") else { return false }
        let scope = identifier.dropFirst("pane.".count).dropLast(part.rawValue.count + 1)
        return !scope.isEmpty && !scope.contains(".")
    }

    /// The pane id an identifier was scoped with, or `nil` for a bare one or
    /// one that is not pane chrome.
    public static func pane(of identifier: String, part: Part) -> String? {
        guard matches(identifier, part: part), identifier != "pane.\(part.rawValue)" else { return nil }
        return String(identifier.dropFirst("pane.".count).dropLast(part.rawValue.count + 1))
    }

    private static func sanitized(_ pane: String?) -> String? {
        guard let pane else { return nil }
        let allowed = CharacterSet.alphanumerics.union(CharacterSet(charactersIn: "-"))
        let scalars = pane.unicodeScalars.map { allowed.contains($0) ? Character($0) : "-" }
        let cleaned = String(scalars).trimmingCharacters(in: CharacterSet(charactersIn: "-"))
        return cleaned.isEmpty ? nil : cleaned
    }
}
