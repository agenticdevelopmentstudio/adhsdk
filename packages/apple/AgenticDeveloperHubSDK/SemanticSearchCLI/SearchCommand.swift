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
    ///   - output: writes a stdout line, given without its newline. It throws
    ///     when it cannot, which ends the run with ``SearchExitStatus/output``.
    ///   - errorOutput: writes a stderr line, given without its newline. What
    ///     it throws is dropped: an event that cannot be written changes nothing.
    ///   - makeEmbedder: loads the model `--model` names.
    /// - Returns: the status the process exits with.
    public static func run(
        arguments: [String], input: () throws -> Data?, program: String, version: String,
        output: (String) throws -> Void, errorOutput: (String) throws -> Void, makeEmbedder: EmbedderFactory
    ) async -> SearchExitStatus {
        func report(_ event: String) { try? errorOutput(event) }

        do throws(SearchCommandFailure) {
            // The whole answer before its first line is written, so a failure of the operation
            // prints no part of it. Only a failure to write can come after a part was written.
            let answer: [String]
            switch arguments.first {
            case "--version":
                answer = ["\(program) \(version)"]
            case "status":
                let flags = try SearchArguments(flags: arguments.dropFirst(), allowsIDs: true)
                answer = try await StatusOperation.run(flags, makeEmbedder: makeEmbedder)
            case "index":
                let flags = try SearchArguments(flags: arguments.dropFirst())
                answer = [try await IndexOperation.run(flags, input: input, report: report, makeEmbedder: makeEmbedder)]
            case "search":
                let flags = try SearchArguments(flags: arguments.dropFirst())
                answer = try await SearchOperation.run(flags, input: input, makeEmbedder: makeEmbedder)
            case let unknown?:
                throw SearchCommandFailure(.badInput, "unknown operation '\(unknown)'")
            case nil:
                throw SearchCommandFailure(.badInput, "no operation given")
            }
            do {
                try answer.forEach(output)
            } catch {
                throw SearchCommandFailure(.output, "the answer cannot be written to stdout: \(error)")
            }
            return .success
        } catch {
            report(JSONLine.error(error.reason))
            return error.status
        }
    }
}
