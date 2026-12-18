import Foundation

/// Whether this process is Xcode's bare test runner, `xctest`
/// (`com.apple.dt.xctest.tool`), which loads a test bundle with no app around
/// it, so its `Bundle.main` is xctest's own.
public enum XCTestRunnerProcess {

    /// The bundle identifier of `xctest`.
    public static let bundleIdentifier = "com.apple.dt.xctest.tool"

    /// Whether a process whose main bundle has `bundleIdentifier` is `xctest`.
    public static func isRunner(bundleIdentifier: String?) -> Bool {
        bundleIdentifier == Self.bundleIdentifier
    }

    /// Whether this process is `xctest`.
    public static var isCurrent: Bool {
        isRunner(bundleIdentifier: Bundle.main.bundleIdentifier)
    }
}
