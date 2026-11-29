import Foundation

/// The rules a persona skill and its files must meet, as the device applies them before a write
/// reaches the hub.
///
/// The hub's `lib/skills/validation.ts` is the source of truth (personas phase 3, design section
/// 2.3). This file mirrors it, and the golden set
/// `Tests/AgenticDeveloperHubSDKCoreTests/Fixtures/skill-validation.json` is the contract both
/// sides test against, so a rule changed on one side without the other fails a test rather than
/// surfacing as a 400 from a sync push.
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
        // a leading, trailing or doubled hyphen.
        let runs = name.split(separator: "-", omittingEmptySubsequences: false)
        let runIsValid: (Substring) -> Bool = { run in
            !run.isEmpty && run.unicodeScalars.allSatisfy {
                ("a"..."z").contains($0) || ("0"..."9").contains($0)
            }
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

    /// A path relative to the skill's folder: no leading `/`, no `..` segment, no backslash. A
    /// segment that merely contains dots (`a..b.md`, `.hidden`) is fine.
    public static func filePathProblem(_ path: String) -> String? {
        if path.isEmpty { return "path is required" }
        if path.utf16.count > filePathMax { return "path must be at most \(filePathMax) characters" }
        if path.hasPrefix("/") { return "path must be relative" }
        if path.contains("\\") { return "path must not contain a backslash" }
        if path.split(separator: "/", omittingEmptySubsequences: false).contains("..") {
            return "path must not contain a .. segment"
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
