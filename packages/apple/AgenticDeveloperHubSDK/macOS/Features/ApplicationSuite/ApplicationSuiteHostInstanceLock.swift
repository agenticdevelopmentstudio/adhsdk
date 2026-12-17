import CryptoKit
import Darwin
import Foundation

/// The claim one running host holds on its bundle: an exclusive `flock` on a
/// file in the host's folder of the data area, named for the host's bundle
/// path. A second host launched from the same bundle into the same data area
/// finds the claim taken and stands down, so the suite never has two status
/// items, two updaters or two daemon registrations, however many helpers
/// open the host at once.
///
/// Keyed by the canonical bundle path, never the name or bundle id: a Debug
/// worktree's copy runs from another URL and claims its own file. Kept in the
/// data area, so a host under a scratch home (`APP_TEST_HOME`) and a host on
/// the real home, from one Debug bundle, each hold their own claim. The
/// kernel takes the lock atomically and drops it when the process exits,
/// crash included, so exactly one claimant wins and a dead host leaves
/// nothing to clean up.
public final class ApplicationSuiteHostInstanceLock: Sendable {

    /// The lock file.
    public let url: URL

    private let descriptor: Int32

    private init(url: URL, descriptor: Int32) {
        self.url = url
        self.descriptor = descriptor
    }

    deinit {
        // Closing the descriptor releases the lock.
        close(descriptor)
    }
}

extension ApplicationSuiteHostInstanceLock {

    /// The lock file of the host at `hostBundleURL`, in the host's folder:
    /// `<folder>/host-instance-<first 16 hex digits of the SHA-256 of the
    /// bundle's canonical path>.lock`.
    public static func lockFileURL(hostFolder: URL, hostBundleURL: URL) -> URL {
        let path = WorkspaceApplicationSuiteProcessControl.canonical(hostBundleURL)
        let digest = SHA256.hash(data: Data(path.utf8))
        let hex = digest.prefix(8).map { String(format: "%02x", $0) }.joined()
        return hostFolder.appendingPathComponent("host-instance-\(hex).lock", isDirectory: false)
    }

    /// Takes the claim for the host at `hostBundleURL`, making the folder
    /// when absent. Nil when another process holds it. The claim lasts as
    /// long as the returned value (or the process) does.
    /// - Throws: a `POSIXError` when the file cannot be opened or locked for
    ///   any reason other than another holder.
    public static func claim(hostFolder: URL, hostBundleURL: URL) throws -> ApplicationSuiteHostInstanceLock? {
        try FileManager.default.createDirectory(at: hostFolder, withIntermediateDirectories: true)
        let url = lockFileURL(hostFolder: hostFolder, hostBundleURL: hostBundleURL)
        let descriptor = open(url.path, O_RDWR | O_CREAT | O_CLOEXEC, 0o644)
        guard descriptor >= 0 else { throw posixError(errno) }
        guard flock(descriptor, LOCK_EX | LOCK_NB) == 0 else {
            let code = errno
            close(descriptor)
            if code == EWOULDBLOCK { return nil }
            throw posixError(code)
        }
        // The holder's pid, for whoever reads the file; the lock is the claim.
        let pid = Data("\(getpid())\n".utf8)
        _ = ftruncate(descriptor, 0)
        _ = pid.withUnsafeBytes { write(descriptor, $0.baseAddress, $0.count) }
        return ApplicationSuiteHostInstanceLock(url: url, descriptor: descriptor)
    }

    private static func posixError(_ code: Int32) -> POSIXError {
        POSIXError(POSIXErrorCode(rawValue: code) ?? .EIO)
    }
}
