import Foundation

/// The bundle that says which app this process is, and where that app is.
///
/// `Bundle.main`, always, in an app. The one exception is a test process that
/// runs an app's tests outside the app: a bare `xctest` loading
/// `<App>.app/Contents/PlugIns/<Tests>.xctest` (`dev.py test unit`), whose
/// `Bundle.main` is xctest's. Its tests hand the app bundle that hosts them to
/// ``use(_:)``, which refuses in any other process, and ``reset()`` puts
/// `Bundle.main` back.
///
/// The toolkit readers that follow it, and no others (an app may route its
/// own identity through it too, as ADCode's `AppIdentity.bundleIdentifier`
/// does):
/// - `AppStorageLocation.displayName` (the app's `CFBundleName`, so its
///   folder of the data area),
/// - `ApplicationSuiteDataRule.mainBundleAppGroup` (the suite's App Group),
/// - `ApplicationSuiteDefinition.mainBundle` (the suite),
/// - the default host location of `ApplicationSuiteHelperCatalog`,
///   `ApplicationSuiteHostAppDelegate` and
///   `ApplicationSuiteDaemonControllerFactory.make` (the app's
///   `bundleURL`, from which the suite's helpers and daemon are found), so
///   the suite and its location come from one bundle.
///
/// Every other reader of the process's own bundle stays on `Bundle.main`:
/// what it asks about is the executable that is running, not the app a test
/// stands in for (a window, a notification, a Safari extension host, a
/// pasteboard or Finder action are the process's own). Among them, on
/// purpose: `KeychainHelper.service` and `HubKeychainHelper.service` live in
/// frameworks below this one (and a test never reaches the Keychain);
/// `Permission`'s Notifications pane URL names the process macOS asks about;
/// and every logger's subsystem.
public enum RunningAppBundle {
    private static let lock = NSLock()
    nonisolated(unsafe) private static var replacement: Bundle?

    /// The bundle the running app's identity is read from: the one given to
    /// ``use(_:)``, else `Bundle.main`.
    public static var current: Bundle {
        lock.withLock { replacement } ?? .main
    }

    /// Reads the running app's identity from `bundle` until ``reset()``.
    ///
    /// - Throws: ``Refusal/notATestRunner(_:)`` unless this process is
    ///   `xctest` (``XCTestRunnerProcess``): a shipping app can never move
    ///   its own identity.
    public static func use(_ bundle: Bundle) throws {
        try use(bundle, processBundleIdentifier: Bundle.main.bundleIdentifier)
    }

    /// ``use(_:)`` for a process whose main bundle has
    /// `processBundleIdentifier`; the seam its tests use.
    static func use(_ bundle: Bundle, processBundleIdentifier: String?) throws {
        guard XCTestRunnerProcess.isRunner(bundleIdentifier: processBundleIdentifier) else {
            throw Refusal.notATestRunner(processBundleIdentifier)
        }
        lock.withLock { replacement = bundle }
    }

    /// Reads the running app's identity from `Bundle.main` again.
    public static func reset() {
        lock.withLock { replacement = nil }
    }
}

extension RunningAppBundle {

    /// Why ``use(_:)`` refused.
    public enum Refusal: Error, Equatable, CustomStringConvertible {
        /// The process is not `xctest`; its main bundle's identifier.
        case notATestRunner(String?)

        public var description: String {
            switch self {
            case .notATestRunner(let identifier):
                "RunningAppBundle.use refused: this process (\(identifier ?? "no bundle identifier")) "
                    + "is not the xctest runner"
            }
        }
    }
}
