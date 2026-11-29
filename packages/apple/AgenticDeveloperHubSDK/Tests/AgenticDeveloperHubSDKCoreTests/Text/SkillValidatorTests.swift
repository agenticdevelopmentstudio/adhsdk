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

        var string: String {
            switch self {
            case .text(let text): return text
            case .repeated(let unit, let count): return String(repeating: unit, count: count)
            case .paths, .generatedPaths: return ""
            }
        }

        var pathList: [String] {
            switch self {
            case .paths(let paths): return paths
            case .generatedPaths(let prefix, let count): return (0..<count).map { "\(prefix)\($0).md" }
            case .text, .repeated: return []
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

    private func check(_ vectors: [Vector], _ field: String, _ rule: (Value) -> String?) {
        #expect(!vectors.isEmpty)
        for vector in vectors {
            let problem = rule(vector.value)
            #expect((problem == nil) == vector.valid,
                    "\(field) vector \(vector.value) expected valid=\(vector.valid), got \(problem ?? "valid")")
        }
    }

    @Test func nameVectorsAgree() throws {
        check(try golden().name, "name") { SkillValidator.nameProblem($0.string) }
    }

    @Test func descriptionVectorsAgree() throws {
        check(try golden().description, "description") { SkillValidator.descriptionProblem($0.string) }
    }

    @Test func bodyVectorsAgree() throws {
        check(try golden().body, "body") { SkillValidator.bodyProblem($0.string) }
    }

    @Test func filePathVectorsAgree() throws {
        check(try golden().filePath, "filePath") { SkillValidator.filePathProblem($0.string) }
    }

    @Test func fileContentVectorsAgree() throws {
        check(try golden().fileContent, "fileContent") { SkillValidator.fileContentProblem($0.string) }
    }

    @Test func fileSetVectorsAgree() throws {
        check(try golden().fileSet, "fileSet") { SkillValidator.fileSetProblem($0.pathList) }
    }
}
