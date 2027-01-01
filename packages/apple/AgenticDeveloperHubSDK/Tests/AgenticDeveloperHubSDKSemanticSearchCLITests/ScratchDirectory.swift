import Foundation

/// A directory of one test's own, under the temporary directory and deleted
/// with the value.
final class ScratchDirectory {
    private let url = FileManager.default.temporaryDirectory
        .appendingPathComponent("semantic-search-cli-\(UUID().uuidString)")

    init() throws {
        try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
    }

    deinit {
        try? FileManager.default.removeItem(at: url)
    }

    /// The path of `name` in the directory; nothing is made there.
    func path(_ name: String) -> String {
        url.appendingPathComponent(name).path
    }
}
