import Foundation

/// Why the host could not launch a helper.
public enum ApplicationSuiteLaunchError: Error, Equatable, LocalizedError {

    /// The suite definition names no helper called this.
    case unknownHelper(String)

    /// The definition names the helper, but its bundle is not at its path
    /// inside the host.
    case helperNotInBundle(name: String, path: String)

    /// The host is installing an update, which replaces the helper's bundle:
    /// no helper is launched until the install ends.
    case updateInstalling(String)

    public var errorDescription: String? {
        switch self {
        case .unknownHelper(let name):
            "The suite has no helper named \(name)."
        case .helperNotInBundle(let name, let path):
            "\(name) is not installed in the suite: there is no bundle at \(path)."
        case .updateInstalling(let name):
            "\(name) cannot be opened while an update is being installed."
        }
    }
}
