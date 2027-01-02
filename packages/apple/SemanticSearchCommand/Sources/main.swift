import AgenticDeveloperHubSDKSemanticSearchCLI
import AgenticDeveloperHubSDKSemanticSearchStore
import Foundation

// A write to a pipe whose reader is gone then fails, instead of ending the process.
signal(SIGPIPE, SIG_IGN)

// Connects this process to the command, which is the library's. `commandVersion`
// is generated from VERSION by the build rule in project.yml.
let status = await SearchCommand.run(
    arguments: Array(CommandLine.arguments.dropFirst()),
    input: DescriptorLines(STDIN_FILENO).next,
    program: "semantic-search",
    version: commandVersion,
    output: DescriptorWriter(STDOUT_FILENO).write,
    errorOutput: DescriptorWriter(STDERR_FILENO).write,
    makeEmbedder: { try await ONNXEmbedder(bundleDirectory: $0) })
exit(status.rawValue)
