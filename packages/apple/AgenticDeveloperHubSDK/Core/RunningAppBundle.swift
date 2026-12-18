import Foundation

/// The bundle whose Info.plist says which app this process is: its name
/// (`AppStorageLocation.displayName`), its suite App Group
/// (`ApplicationSuiteDataRule.mainBundleAppGroup`) and its suite
/// (`ApplicationSuiteDefinition.mainBundle`).
///
/// `Bundle.main`, always, in an app. The one exception is a test process that
/// runs an app's tests outside the app: a bare `xctest` loading
/// `<App>.app/Contents/PlugIns/<Tests>.xctest` (`dev.py test unit`), whose
/// `Bundle.main` is xctest's. Its tests hand the app bundle that hosts them to
/// ``use(_:)``, so every reader of the app's identity reads that app's
/// Info.plist, as they would inside it, and ``use(_:)`` with nil puts
/// `Bundle.main` back.
public enum RunningAppBundle {
    private static let lock = NSLock()
    nonisolated(unsafe) private static var replacement: Bundle?

    /// The bundle the running app's identity is read from: the one given to
    /// ``use(_:)``, else `Bundle.main`.
    public static var current: Bundle {
        lock.withLock { replacement } ?? .main
    }

    /// Reads the running app's identity from `bundle` until the next call;
    /// nil goes back to `Bundle.main`. For a test process only.
    public static func use(_ bundle: Bundle?) {
        lock.withLock { replacement = bundle }
    }
}
