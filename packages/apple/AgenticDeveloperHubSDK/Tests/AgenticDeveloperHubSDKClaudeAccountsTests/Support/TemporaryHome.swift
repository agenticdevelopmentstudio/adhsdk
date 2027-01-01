import Foundation

/// A home folder of a test's own, with the two files Claude Code keeps in one,
/// and what is in it afterwards.
///
/// While `body` runs, this process's home folder is the temporary one, so a
/// file the code under test would write in the owner's home lands here. A path
/// some type worked out before that keeps its value, so nothing built this way
/// proves that code leaves the real home alone.
///
/// Preferences are not in it. The test runner's belong to every test bundle on
/// the Mac, so another run changes them in the middle of this one. That the
/// account code writes none is a rule on its sources
/// (`ClaudeAccountsSourceRulesTests.testTheAccountCodeUsesNoPreferences`).
enum TemporaryHome {
    static let settings = ".claude/settings.json"

    struct Snapshot: Equatable {
        /// Each file's contents, by its path in the home folder.
        let files: [String: Data]
    }

    /// The home folder before `body` and after it.
    static func during(_ body: () async throws -> Void) async throws -> (before: Snapshot, after: Snapshot) {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent("claude-accounts-home-\(UUID())")
        defer { try? FileManager.default.removeItem(at: root) }
        try FileManager.default.createDirectory(
            at: root.appendingPathComponent(".claude"), withIntermediateDirectories: true)
        try Data(#"{"env":{"STAND_IN":"1"}}"#.utf8).write(to: root.appendingPathComponent(settings))
        try Data(#"{"stand-in":true}"#.utf8).write(to: root.appendingPathComponent(".claude.json"))

        let names = ["HOME", "CFFIXED_USER_HOME"]
        let inherited = names.map { name in (name, getenv(name).map { String(cString: $0) }) }
        for name in names { setenv(name, root.path, 1) }
        defer {
            for (name, value) in inherited {
                if let value { setenv(name, value, 1) } else { unsetenv(name) }
            }
        }
        guard FileManager.default.homeDirectoryForCurrentUser.lastPathComponent == root.lastPathComponent else {
            throw CocoaError(.fileNoSuchFile, userInfo: [NSLocalizedDescriptionKey: "the home folder did not move"])
        }
        let before = try snapshot(of: root)
        try await body()
        return (before, try snapshot(of: root))
    }

    private static func snapshot(of root: URL) throws -> Snapshot {
        var files: [String: Data] = [:]
        for path in try FileManager.default.subpathsOfDirectory(atPath: root.path) {
            let file = root.appendingPathComponent(path)
            guard try file.resourceValues(forKeys: [.isRegularFileKey]).isRegularFile == true else { continue }
            files[path] = try Data(contentsOf: file)
        }
        return Snapshot(files: files)
    }
}
