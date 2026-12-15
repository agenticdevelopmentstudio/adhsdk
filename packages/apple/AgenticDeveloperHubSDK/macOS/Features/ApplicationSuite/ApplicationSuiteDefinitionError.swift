import Foundation

/// Why `ApplicationSuiteDefinition.validate()` refused a definition: every
/// member whose bundle id does not follow the suite's scheme.
public struct ApplicationSuiteDefinitionError: Error, Sendable, Hashable {

    /// The members that do not follow the scheme, in the order the
    /// definition lists them (host, helpers, daemon).
    public let mismatches: [Mismatch]

    public init(mismatches: [Mismatch]) {
        self.mismatches = mismatches
    }

    /// The names of the members that do not follow the scheme.
    public var memberNames: [String] { mismatches.map(\.name) }
}

extension ApplicationSuiteDefinitionError {

    /// What a member is to its suite.
    public enum Role: String, Sendable, Hashable {
        case host
        case helper
        case daemon
    }

    /// One member whose bundle id is not the one the scheme gives it.
    public struct Mismatch: Sendable, Hashable {
        public let role: Role
        public let name: String
        public let expected: String
        public let found: String

        public init(role: Role, name: String, expected: String, found: String) {
            self.role = role
            self.name = name
            self.expected = expected
            self.found = found
        }
    }
}

extension ApplicationSuiteDefinitionError: CustomStringConvertible {
    public var description: String {
        let lines = mismatches.map {
            "the \($0.role.rawValue) \($0.name)'s bundle id \($0.found) does not follow "
                + "the suite's scheme (expected \($0.expected))"
        }
        return lines.joined(separator: "; ")
    }
}

extension ApplicationSuiteDefinitionError: LocalizedError {
    public var errorDescription: String? { description }
}
