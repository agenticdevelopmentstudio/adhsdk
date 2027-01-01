import AgenticDeveloperHubSDKSemanticSearch
import Foundation

/// Why the model made no usable vector. A type of its own, so that a failure
/// of the model is told from one of the database it is embedding for.
struct ModelFailure: Error {
    let reason: String
}

/// Embeds with `model`, and throws a ``ModelFailure`` for whatever it throws
/// and for a vector of another length than it says. The store would keep such
/// a vector, and every later search would fail on it.
struct CheckedEmbedder: TextEmbedder {
    let model: any TextEmbedder

    /// The model in `directory`, for an operation that cannot do without it.
    static func load(
        _ directory: String, with makeEmbedder: SearchCommand.EmbedderFactory
    ) async throws(SearchCommandFailure) -> CheckedEmbedder {
        do {
            return CheckedEmbedder(model: try await makeEmbedder(URL(fileURLWithPath: directory)))
        } catch {
            throw SearchCommandFailure(.model, "cannot load the model at \(directory): \(error)")
        }
    }

    var stamp: String { model.stamp }
    var dimensions: Int { model.dimensions }

    func tokenCount(_ text: String, task: EmbeddingTask) throws -> Int {
        try model.tokenCount(text, task: task)
    }

    func embed(_ text: String, task: EmbeddingTask) async throws -> [Float] {
        let vector: [Float]
        do {
            vector = try await model.embed(text, task: task)
        } catch {
            throw ModelFailure(reason: String(describing: error))
        }
        guard vector.count == dimensions else {
            throw ModelFailure(reason: "it returned \(vector.count) numbers for a vector of \(dimensions)")
        }
        return vector
    }
}
