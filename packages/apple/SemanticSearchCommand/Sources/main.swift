import AgenticDeveloperHubSDKSemanticSearchCLI
import AgenticDeveloperHubSDKSemanticSearchStore
import Foundation

// Connects this process to the command, which is the library's. `commandVersion`
// is generated from VERSION by the build rule in project.yml.
let status = await SearchCommand.run(
    arguments: Array(CommandLine.arguments.dropFirst()),
    // Sendable, because the library reads stdin off the main actor, which this file's closures belong to.
    input: AnyIterator { @Sendable in readLine(strippingNewline: true) },
    program: "semantic-search",
    version: commandVersion,
    output: { print($0) },
    errorOutput: { FileHandle.standardError.write(Data(($0 + "\n").utf8)) },
    makeEmbedder: { try await ONNXEmbedder(bundleDirectory: $0) })
fflush(stdout)
exit(status.rawValue)
