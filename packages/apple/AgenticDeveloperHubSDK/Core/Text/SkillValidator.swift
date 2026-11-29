import Foundation

/// The rules a persona skill and its files must meet, mirrored on the device.
///
/// Where it is applied: adh-daemon's `MirrorServer` runs these functions on an offline create or
/// update of `persona.skills` or `persona.skill_files` (its `MirrorWriteValidators`), before the
/// write is staged, and answers a refused write with a 400. Nothing in this SDK calls it: the
/// generic sync push sends rows as they are, so a skill row staged by any other path is checked
/// only by the hub's push hooks, and a bad one comes back as that op's `invalid_data`.
///
/// The hub's `lib/skills/validation.ts` is the source of truth (personas phase 3, design section
/// 2.3). This file mirrors it, and the golden set
/// `Tests/AgenticDeveloperHubSDKCoreTests/Fixtures/skill-validation.json` is the contract both
/// sides test against, so a rule changed on one side without the other fails a test.
///
/// Every function answers `nil` for a valid value and a short reason otherwise. Lengths are UTF-16
/// code units, because the hub counts JavaScript string length and a `Character` count would
/// disagree on emoji and combining marks.
public enum SkillValidator {
    public static let nameMax = 64
    public static let descriptionMax = 1024
    public static let bodyMax = 100_000
    public static let filePathMax = 255
    public static let fileContentMax = 256_000
    public static let filesMax = 32

    public static func nameProblem(_ name: String) -> String? {
        if name.isEmpty { return "name is required" }
        if name.utf16.count > nameMax { return "name must be at most \(nameMax) characters" }
        // Lowercase ASCII letters and digits in runs joined by single hyphens: an empty run means
        // a leading, trailing or doubled hyphen. The split is on the hyphen's UTF-16 unit, as the
        // hub's pattern sees it; a `Character` split misses a hyphen a combining mark has joined.
        let runs = Array(name.utf16).split(separator: Unit.hyphen, omittingEmptySubsequences: false)
        let runIsValid: (ArraySlice<UInt16>) -> Bool = { run in
            !run.isEmpty && run.allSatisfy { (0x61...0x7A).contains($0) || (0x30...0x39).contains($0) }
        }
        guard runs.allSatisfy(runIsValid) else {
            return "name must be lowercase letters and digits joined by single hyphens"
        }
        return nil
    }

    /// Not blank: at least one non-whitespace character. The value is stored as given; the trim
    /// only decides blankness.
    public static func descriptionProblem(_ description: String) -> String? {
        if description.unicodeScalars.allSatisfy(isJavaScriptWhitespace) {
            return "description is required"
        }
        if description.utf16.count > descriptionMax {
            return "description must be at most \(descriptionMax) characters"
        }
        return nil
    }

    /// An empty body is allowed: a skill may be all description and files.
    public static func bodyProblem(_ body: String) -> String? {
        body.utf16.count > bodyMax ? "body must be at most \(bodyMax) characters" : nil
    }

    /// A path relative to the skill's folder: no leading `/`, no `..` segment, no backslash, no
    /// empty segment (`a//b`, a trailing `/`) and no `.` segment (`.`, `./x`, `a/./b`). The last
    /// two name the same file on disk as a shorter path, so two accepted paths would collide in a
    /// device's mirror. A segment that merely contains dots (`a..b.md`, `.hidden`, `...`) is fine.
    /// Same checks, in the same order, as the hub's `skillFilePathProblem`.
    ///
    /// All the separator checks run on UTF-16 units, as the hub's `startsWith`, `includes` and
    /// `split` do. Swift's `hasPrefix`, `contains` and `split` compare `Character`s, and a
    /// combining mark right after `/` or `\` joins it into a different `Character`, so
    /// `/\u{301}etc` or `../\u{301}x` would slip past them.
    public static func filePathProblem(_ path: String) -> String? {
        if path.isEmpty { return "path is required" }
        let units = Array(path.utf16)
        if units.count > filePathMax { return "path must be at most \(filePathMax) characters" }
        if units.first == Unit.slash { return "path must be relative" }
        if units.contains(Unit.backslash) { return "path must not contain a backslash" }
        let segments = units.split(separator: Unit.slash, omittingEmptySubsequences: false)
        if segments.contains(where: { $0.elementsEqual(Unit.dotDot) }) {
            return "path must not contain a .. segment"
        }
        if segments.contains(where: \.isEmpty) {
            return "path must not contain an empty segment or end with /"
        }
        if segments.contains(where: { $0.elementsEqual(Unit.dot) }) {
            return "path must not contain a . segment"
        }
        return nil
    }

    public static func fileContentProblem(_ content: String) -> String? {
        content.utf16.count > fileContentMax
            ? "content must be at most \(fileContentMax) characters" : nil
    }

    /// A whole file set: the count, and no path twice.
    ///
    /// Two paths are the same only when their UTF-16 code units are, as JavaScript's `===` and
    /// Postgres's unique index decide it. Swift's `String` equality is canonical equivalence, so a
    /// `Set<String>` would call a precomposed "é" and a decomposed "e\u{301}" one path and refuse a
    /// set the hub accepts.
    public static func fileSetProblem(_ paths: [String]) -> String? {
        if paths.count > filesMax { return "a skill may have at most \(filesMax) files" }
        var seen = Set<[UInt16]>()
        for path in paths where !seen.insert(Array(path.utf16)).inserted {
            return "path \(path) appears twice"
        }
        return nil
    }

    /// The UTF-16 units the name and path rules split and compare on.
    private enum Unit {
        static let hyphen: UInt16 = 0x2D
        static let slash: UInt16 = 0x2F
        static let backslash: UInt16 = 0x5C
        static let dot: [UInt16] = [0x2E]
        static let dotDot: [UInt16] = [0x2E, 0x2E]
    }

    /// ECMAScript `String.prototype.trim` strips WhiteSpace and LineTerminator code points. That
    /// is a different set from Foundation's `whitespacesAndNewlines` (it includes U+FEFF and
    /// excludes U+0085), so the hub's blankness rule is spelled out here.
    private static func isJavaScriptWhitespace(_ scalar: Unicode.Scalar) -> Bool {
        switch scalar.value {
        case 0x09...0x0D, 0x20, 0xA0, 0x1680, 0x2000...0x200A, 0x2028, 0x2029, 0x202F, 0x205F,
             0x3000, 0xFEFF:
            return true
        default:
            return false
        }
    }
}
