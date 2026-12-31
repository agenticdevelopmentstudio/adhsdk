@testable import AgenticDeveloperHubSDKClaudeAccountsCLI
import AgenticDeveloperHubSDK
import AgenticDeveloperHubSDKClaudeAccounts
import Foundation
import XCTest

/// The shell function run in real shells, with a stand-in program behind it and
/// an environment made for the test.
final class ClaudeShellInitTests: XCTestCase {

    private let outranking = [
        "ANTHROPIC_API_KEY", "ANTHROPIC_AUTH_TOKEN",
        "CLAUDE_CODE_USE_BEDROCK", "CLAUDE_CODE_USE_VERTEX", "CLAUDE_CODE_USE_FOUNDRY", "CLAUDE_CODE_USE_MANTLE",
        "CLAUDE_CODE_USE_ANTHROPIC_AWS", "CLAUDE_CODE_USE_ANTHROPIC_GOOGLE_CLOUD", "CLAUDE_CODE_SIMPLE"
    ]

    func testUseLeavesNothingClaudeCodePrefersToTheToken() async throws {
        for shell in ["/bin/zsh", "/bin/bash"] {
            let used = try await environment(in: shell, after: "claude-accounts use work")
            XCTAssertEqual(used["CLAUDE_CODE_OAUTH_TOKEN"], "the-token", shell)
            XCTAssertEqual(outranking.filter { used[$0] != nil }, [], shell)
            XCTAssertNil(used["CLAUDE_ACCOUNTS_CLEARED"], shell)
            XCTAssertEqual(used["NODE_OPTIONS"], "set", "a shell's own runtime options are not a credential")
        }
    }

    func testClearUnpins() async throws {
        for shell in ["/bin/zsh", "/bin/bash"] {
            let cleared = try await environment(in: shell, after: "claude-accounts use work; claude-accounts clear")
            XCTAssertNil(cleared["CLAUDE_CODE_OAUTH_TOKEN"], shell)
            XCTAssertNotNil(cleared["CLAUDE_ACCOUNTS_CLEARED"], shell)
        }
    }

    /// A shell that failed to load the function would unset nothing.
    func testTheVariablesAreThereBeforeUse() async throws {
        let before = try await environment(in: "/bin/zsh", after: ":")
        XCTAssertEqual(outranking.filter { before[$0] == nil }, [])
    }

    /// What `commands` leave exported, in a shell that starts with every
    /// variable in question set.
    private func environment(in shell: String, after commands: String) async throws -> [String: String] {
        let bin = FileManager.default.temporaryDirectory.appendingPathComponent("shell-init-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: bin) }
        try FileManager.default.createDirectory(at: bin, withIntermediateDirectories: true)
        let program = bin.appendingPathComponent("claude-accounts")
        try "#!/bin/sh\n[ \"$1\" = use ] && echo the-token\nexit 0\n"
            .write(to: program, atomically: true, encoding: .utf8)
        try FileManager.default.setAttributes([.posixPermissions: 0o700], ofItemAtPath: program.path)
        var variables = ["PATH": bin.path + ":/usr/bin:/bin", "HOME": bin.path]
        for name in outranking + ["NODE_OPTIONS", "CLAUDE_ACCOUNTS_CLEARED"] { variables[name] = "set" }
        let script = ClaudeShellInit.script(for: .claudeAccounts) + commands + "\n/usr/bin/env\n"
        let environment = variables
        let outcome = try await BlockingWork.run(qos: .default, enforcedQoS: .default) {
            let process = Process()
            process.executableURL = URL(fileURLWithPath: shell)
            process.arguments = ["-c", script]
            process.environment = environment
            return try CommandRunner.runToCompletion(process, input: Data(), timeout: 30)
        }
        XCTAssertEqual(outcome.status, 0, String(bytes: outcome.standardError, encoding: .utf8) ?? "")
        let output = String(bytes: outcome.standardOutput, encoding: .utf8) ?? ""
        return Dictionary(output.split(separator: "\n").compactMap { line in
            let parts = line.split(separator: "=", maxSplits: 1, omittingEmptySubsequences: false)
            return parts.count == 2 ? (String(parts[0]), String(parts[1])) : nil
        }, uniquingKeysWith: { first, _ in first })
    }
}
