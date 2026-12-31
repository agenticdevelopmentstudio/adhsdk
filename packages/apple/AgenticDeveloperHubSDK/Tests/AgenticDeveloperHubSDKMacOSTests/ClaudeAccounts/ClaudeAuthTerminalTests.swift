@testable import AgenticDeveloperHubSDKMacOS
import Foundation
import XCTest

/// The script the login window runs, run here with `/usr/bin/env` for its
/// command. No window is opened and nothing is written outside the test's
/// own directory.
final class ClaudeAuthTerminalTests: XCTestCase {

    func testTheLoginWindowStartsWithNoOtherCredential() throws {
        let cleared = [
            "CLAUDE_CODE_OAUTH_TOKEN", "ANTHROPIC_API_KEY", "ANTHROPIC_AUTH_TOKEN",
            "CLAUDE_CODE_USE_BEDROCK", "CLAUDE_CODE_USE_VERTEX", "CLAUDE_CODE_USE_FOUNDRY", "CLAUDE_CODE_USE_MANTLE",
            "CLAUDE_CODE_USE_ANTHROPIC_AWS", "CLAUDE_CODE_USE_ANTHROPIC_GOOGLE_CLOUD", "CLAUDE_CODE_SIMPLE"
        ]
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/bin/sh")
        process.arguments = ["-c", ClaudeAuthTerminal.script(for: "/usr/bin/env", appName: "Test App")]
        process.environment = Dictionary(uniqueKeysWithValues: (cleared + ["UNRELATED"]).map { ($0, "set") })
        let outcome = try CommandRunner.runToCompletion(process, input: Data(), timeout: 30)
        let lines = String(bytes: outcome.standardOutput, encoding: .utf8)?.components(separatedBy: "\n") ?? []
        XCTAssertEqual(cleared.filter { name in lines.contains { $0.hasPrefix(name + "=") } }, [])
        XCTAssertTrue(lines.contains("UNRELATED=set"), "\(lines)")
        XCTAssertTrue(lines.contains("Finished (exit 0). You can close this window."), "\(lines)")
    }
}
