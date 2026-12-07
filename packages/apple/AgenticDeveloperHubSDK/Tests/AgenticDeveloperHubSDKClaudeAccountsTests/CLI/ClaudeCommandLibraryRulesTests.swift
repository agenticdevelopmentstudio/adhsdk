import Foundation
import XCTest

/// Source-scanning rules for the account command's library: it holds the whole
/// command, and it names neither DaemonKit nor any Stenographer type nor the
/// word "steno", so any program can wear it.
final class ClaudeCommandLibraryRulesTests: XCTestCase {

    // MARK: - Where the pieces live

    func testCommandRunLivesInTheLibrary() throws {
        let source = try read("ClaudeAccountsCLI/ClaudeCommand.swift")
        XCTAssertTrue(source.contains("struct ClaudeCommandRun"))
        XCTAssertTrue(source.contains("static func run("))
    }

    func testLibraryHoldsEveryPortedPiece() throws {
        XCTAssertTrue(try combinedSource().contains("ClaudeCredentialRef"), "the presentation")
        XCTAssertTrue(try combinedSource().contains("protocol ClaudeTerminal"), "the terminal")
        XCTAssertTrue(try combinedSource().contains("enum ClaudeShellInit"), "the shell-init script")
        XCTAssertTrue(try combinedSource().contains("protocol ClaudeAccountsTransport"), "the transport")
    }

    // MARK: - What it must not name

    func testLibraryNamesNoDaemonKitOrStenographerType() throws {
        let banned = ["DaemonKit", "StenoXPC", "StenoDaemonError", "StenographerXPCProtocol"]
        for file in try librarySources() {
            let text = try String(contentsOf: file, encoding: .utf8)
            for word in banned {
                XCTAssertFalse(text.contains(word), "\(file.lastPathComponent) names \(word)")
            }
        }
    }

    func testLibraryTargetDependsOnNoDaemonKitOrStenographerTarget() throws {
        let block = try targetBlock(named: "AgenticDeveloperHubSDKClaudeAccountsCLI")
        let dependencies = dependencyLines(in: block)
        XCTAssertFalse(dependencies.isEmpty, "the target declares its dependencies")
        for line in dependencies {
            XCTAssertFalse(line.contains("DaemonKit"), line)
            XCTAssertFalse(line.contains("Stenographer"), line)
            XCTAssertFalse(line.contains("XPC"), line)
        }
    }

    func testLibraryDependsOnNoCore() throws {
        let dependencies = dependencyLines(in: try targetBlock(named: "AgenticDeveloperHubSDKClaudeAccountsCLI"))
        XCTAssertFalse(dependencies.contains { $0.contains("AgenticDeveloperHubSDKCore") }, "\(dependencies)")
        for file in try librarySources() {
            let text = try String(contentsOf: file, encoding: .utf8)
            XCTAssertFalse(text.contains("import AgenticDeveloperHubSDKCore"), "\(file.lastPathComponent) imports Core")
        }
    }

    func testNoStenoLiteralInLibrarySource() throws {
        for file in try librarySources() {
            let text = try String(contentsOf: file, encoding: .utf8)
            for (index, line) in text.components(separatedBy: "\n").enumerated()
            where line.range(of: "steno", options: .caseInsensitive) != nil {
                XCTFail("\(file.lastPathComponent):\(index + 1) says steno: \(line)")
            }
        }
    }

    // MARK: - Scanning

    /// The SDK package directory: the nearest parent of this file with a
    /// `project.yml`.
    private func sdkDirectory(file: StaticString = #filePath) throws -> URL {
        var directory = URL(fileURLWithPath: "\(file)").deletingLastPathComponent()
        while directory.path != "/" {
            if FileManager.default.fileExists(atPath: directory.appendingPathComponent("project.yml").path) {
                return directory
            }
            directory.deleteLastPathComponent()
        }
        throw XCTSkip("no project.yml above \(file)")
    }

    private func read(_ relativePath: String) throws -> String {
        try String(contentsOf: sdkDirectory().appendingPathComponent(relativePath), encoding: .utf8)
    }

    private func librarySources() throws -> [URL] {
        let root = try sdkDirectory().appendingPathComponent("ClaudeAccountsCLI")
        let enumerator = FileManager.default.enumerator(at: root, includingPropertiesForKeys: nil)
        let files = (enumerator?.allObjects as? [URL] ?? []).filter { $0.pathExtension == "swift" }
        XCTAssertFalse(files.isEmpty, "no sources under \(root.path)")
        return files
    }

    private func combinedSource() throws -> String {
        try librarySources().map { try String(contentsOf: $0, encoding: .utf8) }.joined(separator: "\n")
    }

    /// The lines of `project.yml` from `  <name>:` up to the next target.
    private func targetBlock(named name: String) throws -> [String] {
        let lines = try read("project.yml").components(separatedBy: "\n")
        guard let start = lines.firstIndex(of: "  \(name):") else {
            XCTFail("project.yml has no \(name) target")
            return []
        }
        let rest = lines[(start + 1)...]
        let end = rest.firstIndex { line in
            line.hasPrefix("  ") && !line.hasPrefix("   ") && line.hasSuffix(":")
        } ?? lines.endIndex
        return Array(lines[start..<end])
    }

    /// The `dependencies:` entries of a target block, comments excluded.
    private func dependencyLines(in block: [String]) -> [String] {
        guard let start = block.firstIndex(where: { $0.trimmingCharacters(in: .whitespaces) == "dependencies:" })
        else { return [] }
        var found: [String] = []
        for line in block[(start + 1)...] {
            let trimmed = line.trimmingCharacters(in: .whitespaces)
            if trimmed.isEmpty || trimmed.hasPrefix("#") { continue }
            guard trimmed.hasPrefix("-") || trimmed.hasPrefix("embed") || trimmed.hasPrefix("codeSign")
                || trimmed.hasPrefix("link") else { break }
            found.append(trimmed)
        }
        return found
    }
}
