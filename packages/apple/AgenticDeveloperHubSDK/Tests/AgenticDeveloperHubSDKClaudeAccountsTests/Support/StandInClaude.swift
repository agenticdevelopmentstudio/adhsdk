@testable import AgenticDeveloperHubSDKClaudeAccountsCLI
import Foundation

/// A directory of programs named `claude` that nothing ever runs, and a
/// stand-in for the signature check that records each file it was asked about.
///
/// The directory is deleted with the last reference, and the check it hands
/// out holds one.
final class StandInClaude: @unchecked Sendable {
    /// The directory, links resolved (`/var` is a link on macOS).
    let root: URL
    /// The paths the check was asked about, in order.
    let checked = FakeLog()
    /// Called when a file is being checked, before the answer.
    var onCheck: (@Sendable (String) -> Void)?
    private let accepts: @Sendable (String) -> Bool

    init(accepts: @escaping @Sendable (String) -> Bool = { _ in true }) throws {
        self.accepts = accepts
        let created = FileManager.default.temporaryDirectory
            .appendingPathComponent("stand-in-claude-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: created, withIntermediateDirectories: true)
        guard let resolved = realpath(created.path, nil) else { throw CocoaError(.fileNoSuchFile) }
        defer { free(resolved) }
        root = URL(fileURLWithPath: String(cString: resolved), isDirectory: true)
    }

    deinit { try? FileManager.default.removeItem(at: root) }

    /// A `claude` in the directory `name`, and its path.
    @discardableResult
    func install(in name: String, executable: Bool = true) throws -> String {
        let file = try directory(name).appendingPathComponent("claude")
        try Data("#!/bin/sh\nexit 1\n".utf8).write(to: file)
        try FileManager.default.setAttributes(
            [.posixPermissions: executable ? 0o755 : 0o644], ofItemAtPath: file.path)
        return file.path
    }

    /// Points `<name>/claude` at `destination`, replacing what was there.
    func link(in name: String, to destination: String) throws {
        let link = try directory(name).appendingPathComponent("claude")
        try? FileManager.default.removeItem(at: link)
        try FileManager.default.createSymbolicLink(atPath: link.path, withDestinationPath: destination)
    }

    @discardableResult
    func directory(_ name: String) throws -> URL {
        let directory = root.appendingPathComponent(name)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        return directory
    }

    /// The check over a search path of these directories, in order.
    func check(path names: [String]) -> ClaudeProgramCheck {
        check(searchPath: names.map { root.appendingPathComponent($0).path }.joined(separator: ":"))
    }

    func check(searchPath: String?, workingDirectory: String? = nil) -> ClaudeProgramCheck {
        ClaudeProgramCheck(searchPath: searchPath, workingDirectory: workingDirectory ?? root.path) { path in
            self.checked.append(path)
            self.onCheck?(path)
            return self.accepts(path)
        }
    }

    /// A check that finds one `claude`, which passes when `passes` says so.
    static func one(passes: Bool = true) throws -> (check: ClaudeProgramCheck, path: String) {
        let claude = try StandInClaude { _ in passes }
        let path = try claude.install(in: "bin")
        return (claude.check(path: ["bin"]), path)
    }
}
