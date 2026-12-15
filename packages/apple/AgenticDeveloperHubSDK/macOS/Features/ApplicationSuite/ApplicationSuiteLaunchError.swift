import Foundation

/// Why the host could not launch a helper.
public enum ApplicationSuiteLaunchError: Error, Equatable, LocalizedError {

    /// The suite definition names no helper called this.
    case unknownHelper(String)

    /// The definition names the helper, but its bundle is not at its path
    /// inside the host.
    case helperNotInBundle(name: String, path: String)

    public var errorDescription: String? {
        switch self {
        case .unknownHelper(let name):
            "The suite has no helper named \(name)."
        case .helperNotInBundle(let name, let path):
            "\(name) is not installed in the suite: there is no bundle at \(path)."
        }
    }
}
