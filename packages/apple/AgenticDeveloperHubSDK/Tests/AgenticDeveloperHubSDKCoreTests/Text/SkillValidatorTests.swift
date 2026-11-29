import Foundation
import Testing
@testable import AgenticDeveloperHubSDKCore

/// Runs the golden set shared with adhbackend (`test/skill-validation-vectors.test.ts` reads the
/// same file), so the device and the hub cannot drift apart on what a valid skill is.
struct SkillValidatorTests {

    private struct Golden: Decodable {
        let name: [Vector]
        let description: [Vector]
        let body: [Vector]
        let filePath: [Vector]
        let fileContent: [Vector]
        let fileSet: [Vector]
    }

    private struct Vector: Decodable {
        let value: Value
        let valid: Bool
    }

    /// A literal string, a repeat spec, a path list, or a generated path list.
    private enum Value: Decodable {
        case text(String)
        case repeated(String, Int)
        case paths([String])
        case generatedPaths(String, Int)

        private enum Keys: String, CodingKey { case repeatText = "repeat", count, repeatPaths }

        init(from decoder: Decoder) throws {
            let single = try decoder.singleValueContainer()
            if let text = try? single.decode(String.self) {
                self = .text(text)
            } else if let paths = try? single.decode([String].self) {
                self = .paths(paths)
            } else {
                let keys = try decoder.container(keyedBy: Keys.self)
                let count = try keys.decode(Int.self, forKey: .count)
                if let unit = try keys.decodeIfPresent(String.self, forKey: .repeatText) {
                    self = .repeated(unit, count)
                } else {
                    self = .generatedPaths(try keys.decode(String.self, forKey: .repeatPaths), count)
                }
            }
        }

        /// The value as a string, or `nil` when the vector holds a path list. Never a default: a
        /// list put in a string field must fail the test, not run as the empty string.
        var string: String? {
            switch self {
            case .text(let text): return text
            case .repeated(let unit, let count): return String(repeating: unit, count: count)
            case .paths, .generatedPaths: return nil
            }
        }

        /// The value as a path list, or `nil` when the vector holds a string.
        var pathList: [String]? {
            switch self {
            case .paths(let paths): return paths
            case .generatedPaths(let prefix, let count): return (0..<count).map { "\(prefix)\($0).md" }
            case .text, .repeated: return nil
            }
        }
    }

    private final class BundleToken {}

    private func golden() throws -> Golden {
        let url = try #require(
            Bundle(for: BundleToken.self).url(forResource: "skill-validation", withExtension: "json"),
            "skill-validation.json is not in the test bundle; check project.yml's resources entry")
        return try JSONDecoder().decode(Golden.self, from: Data(contentsOf: url))
    }

    /// `rule` answers `nil` when the vector's value is the wrong type for the field, which fails the
    /// test; otherwise it answers the validator's result (itself `nil` for a valid value).
    private func check(_ vectors: [Vector], _ field: String, _ rule: (Value) -> String??) {
        #expect(!vectors.isEmpty)
        for vector in vectors {
            guard let problem = rule(vector.value) else {
                Issue.record("\(field) vector \(vector.value) is the wrong type for this field")
                continue
            }
            #expect((problem == nil) == vector.valid,
                    "\(field) vector \(vector.value) expected valid=\(vector.valid), got \(problem ?? "valid")")
        }
    }

    @Test func nameVectorsAgree() throws {
        check(try golden().name, "name") { $0.string.map(SkillValidator.nameProblem) }
    }

    @Test func descriptionVectorsAgree() throws {
        check(try golden().description, "description") { $0.string.map(SkillValidator.descriptionProblem) }
    }

    @Test func bodyVectorsAgree() throws {
        check(try golden().body, "body") { $0.string.map(SkillValidator.bodyProblem) }
    }

    @Test func filePathVectorsAgree() throws {
        check(try golden().filePath, "filePath") { $0.string.map(SkillValidator.filePathProblem) }
    }

    @Test func fileContentVectorsAgree() throws {
        check(try golden().fileContent, "fileContent") { $0.string.map(SkillValidator.fileContentProblem) }
    }

    @Test func fileSetVectorsAgree() throws {
        check(try golden().fileSet, "fileSet") { $0.pathList.map(SkillValidator.fileSetProblem) }
    }
}
