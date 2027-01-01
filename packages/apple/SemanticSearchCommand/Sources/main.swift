import AgenticDeveloperHubSDKSemanticSearchCLI
import AgenticDeveloperHubSDKSemanticSearchStore
import Foundation

/// Stdin's lines as the bytes they hold, without their newlines. `readLine`
/// would replace the bytes that are not UTF-8.
struct StandardInputLines: Sequence, IteratorProtocol {
    private let stream = fdopen(STDIN_FILENO, "r")

    func next() -> Data? {
        guard let stream else { return nil }
        var line: UnsafeMutablePointer<CChar>?
        var capacity = 0
        defer { free(line) }
        let length = getline(&line, &capacity, stream)
        guard length > 0, let line else { return nil }
        let bytes = Data(bytes: line, count: length)
        return bytes.last == UInt8(ascii: "\n") ? bytes.dropLast() : bytes
    }
}

// Connects this process to the command, which is the library's. `commandVersion`
// is generated from VERSION by the build rule in project.yml.
let status = await SearchCommand.run(
    arguments: Array(CommandLine.arguments.dropFirst()),
    input: StandardInputLines(),
    program: "semantic-search",
    version: commandVersion,
    output: { print($0) },
    errorOutput: { FileHandle.standardError.write(Data(($0 + "\n").utf8)) },
    makeEmbedder: { try await ONNXEmbedder(bundleDirectory: $0) })
fflush(stdout)
exit(status.rawValue)
