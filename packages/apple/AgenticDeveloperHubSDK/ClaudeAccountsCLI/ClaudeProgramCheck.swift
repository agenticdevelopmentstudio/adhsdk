import Darwin
import Foundation
import Security

/// Finds the `claude` a start would run and says whether it is Anthropic's.
///
/// A start hands the program an account's token, so the program is looked for
/// once, resolved to one real file, checked, and that same file is started by
/// its path. Nothing searches `PATH` a second time, and pointing a link
/// elsewhere afterwards changes nothing about this start.
///
/// It keeps a stand-in `claude` out. It does not close the gap between the
/// check and the start, in which the file itself could be replaced.
public struct ClaudeProgramCheck: Sendable {

    public enum Outcome: Sendable, Equatable {
        /// The resolved file to start. It passed.
        case passed(path: String)
        /// The resolved file a start would have run. It is not Anthropic's.
        case refused(path: String)
        /// There is no `claude` on the search path.
        case notFound
    }

    /// Says whether the file at an absolute, resolved path may be started.
    public typealias Verifier = @Sendable (String) -> Bool

    private let searchPath: String?
    private let workingDirectory: String
    private let verify: Verifier

    /// - Parameters:
    ///   - searchPath: `PATH` as this process has it; nil or empty finds nothing.
    ///   - workingDirectory: what an empty or relative entry is relative to.
    ///   - verify: the real signature check; a test passes a stand-in.
    public init(
        searchPath: String? = ProcessInfo.processInfo.environment["PATH"],
        workingDirectory: String = FileManager.default.currentDirectoryPath,
        verify: @escaping Verifier = ClaudeProgramCheck.isSignedByAnthropic
    ) {
        self.searchPath = searchPath
        self.workingDirectory = workingDirectory
        self.verify = verify
    }

    /// Checks the first `claude` on the search path, and only that one: a
    /// later one that would pass is not a reason to skip a first one that
    /// doesn't.
    public func run() -> Outcome {
        guard let path = firstCandidate() else { return .notFound }
        return verify(path) ? .passed(path: path) : .refused(path: path)
    }

    // MARK: - Finding

    /// The first `<entry>/claude` this user may execute, every link followed.
    /// What isn't a regular executable file is passed over, as `execvp` does.
    private func firstCandidate() -> String? {
        guard let searchPath, !searchPath.isEmpty else { return nil }
        for entry in searchPath.split(separator: ":", omittingEmptySubsequences: false) {
            let directory = entry.hasPrefix("/") ? String(entry) : "\(workingDirectory)/\(entry)"
            // A deleted working directory reads as "": its entries lead nowhere.
            guard entry.hasPrefix("/") || workingDirectory.hasPrefix("/"),
                  let resolved = Self.realPath("\(directory)/claude"), Self.isExecutableFile(resolved)
            else { continue }
            return resolved
        }
        return nil
    }

    private static func realPath(_ path: String) -> String? {
        guard let resolved = realpath(path, nil) else { return nil }
        defer { free(resolved) }
        return String(cString: resolved)
    }

    private static func isExecutableFile(_ path: String) -> Bool {
        var info = stat()
        guard stat(path, &info) == 0, info.st_mode & S_IFMT == S_IFREG else { return false }
        return access(path, X_OK) == 0
    }

    // MARK: - Checking

    /// What a `claude` of Anthropic's satisfies: a certificate chain that ends
    /// at Apple's root, issued to Anthropic's team, on the program that calls
    /// itself Claude Code.
    static let anthropicRequirement = """
        anchor apple generic and certificate leaf[subject.OU] = "Q6L2SF6YDW" \
        and identifier "com.anthropic.claude-code"
        """

    /// The real check.
    public static let isSignedByAnthropic: Verifier = { satisfies(anthropicRequirement, path: $0) }

    /// Whether the file at `path`, and not merely a bundle around it, carries a
    /// valid signature that meets `requirement`. Any error is a no.
    static func satisfies(_ requirement: String, path: String) -> Bool {
        var parsed: SecRequirement?
        guard SecRequirementCreateWithString(requirement as CFString, [], &parsed) == errSecSuccess,
              let parsed else { return false }
        var code: SecStaticCode?
        let url = URL(fileURLWithPath: path, isDirectory: false)
        guard SecStaticCodeCreateWithPath(url as CFURL, [], &code) == errSecSuccess, let code else { return false }
        let flags = SecCSFlags(
            rawValue: kSecCSStrictValidate | kSecCSCheckAllArchitectures | kSecCSCheckNestedCode)
        guard SecStaticCodeCheckValidityWithErrors(code, flags, parsed, nil) == errSecSuccess else { return false }
        return mainExecutable(of: code) == path
    }

    /// The file a signature vouches for as the program, links resolved.
    private static func mainExecutable(of code: SecStaticCode) -> String? {
        var information: CFDictionary?
        guard SecCodeCopySigningInformation(code, [], &information) == errSecSuccess,
              let values = information as? [String: Any],
              let url = values[kSecCodeInfoMainExecutable as String] as? URL else { return nil }
        return realPath(url.path)
    }
}
