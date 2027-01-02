import AgenticDeveloperHubSDKSemanticSearch
import Foundation

/// The `semantic-search` command, whole: arguments, protocol and operations.
/// The process around it (stdin, stdout, stderr, exiting, loading the real
/// model) is the caller's, so an executable, a native tool and a test run the
/// same code. Spec: `cookbook/ingredients/semantic-search/search-command`.
public enum SearchCommand {
    /// Loads the embedding model from a bundle directory.
    public typealias EmbedderFactory = @Sendable (URL) async throws -> any TextEmbedder

    /// Runs the command once.
    ///
    /// - Parameters:
    ///   - arguments: the command line without the program's own name.
    ///   - input: gives the next line of stdin, with the bytes it has and
    ///     without its newline; nil only when stdin was read to its end. It
    ///     throws when stdin cannot be read, which ends the run with
    ///     ``SearchExitStatus/badInput``. Called only by an operation that
    ///     takes input.
    ///   - program: the name `--version` prints.
    ///   - version: the version `--version` prints.
    ///   - output: receives each stdout line, without its newline.
    ///   - errorOutput: receives each stderr line, without its newline.
    ///   - makeEmbedder: loads the model `--model` names.
    /// - Returns: the status the process exits with.
    public static func run(
        arguments: [String], input: () throws -> Data?, program: String, version: String,
        output: (String) -> Void, errorOutput: (String) -> Void, makeEmbedder: EmbedderFactory
    ) async -> SearchExitStatus {
        do throws(SearchCommandFailure) {
            switch arguments.first {
            case "--version":
                output("\(program) \(version)")
            case "status":
                let flags = try SearchArguments(flags: arguments.dropFirst(), allowsIDs: true)
                try await StatusOperation.run(flags, output: output, makeEmbedder: makeEmbedder)
            case "index":
                let flags = try SearchArguments(flags: arguments.dropFirst())
                try await IndexOperation.run(
                    flags, input: input, output: output, errorOutput: errorOutput, makeEmbedder: makeEmbedder)
            case "search":
                let flags = try SearchArguments(flags: arguments.dropFirst())
                try await SearchOperation.run(flags, input: input, output: output, makeEmbedder: makeEmbedder)
            case let unknown?:
                throw SearchCommandFailure(.badInput, "unknown operation '\(unknown)'")
            case nil:
                throw SearchCommandFailure(.badInput, "no operation given")
            }
            return .success
        } catch {
            errorOutput(JSONLine.error(error.reason))
            return error.status
        }
    }
}
