import AgenticDeveloperHubSDKCore
import Combine
import Foundation

/// The suite's shared preferences in one process: a defaults suite every app
/// of the suite opens, and the changes other processes make to it.
///
/// **Where.** Normally the group's defaults suite, `UserDefaults(suiteName:
/// <group id>)`. Under a scratch home (`APP_TEST_HOME`) it is the suite named
/// by the absolute path of a preferences file in the scratch data area
/// (`ApplicationSuiteDataArea.sharedPreferencesFileURL`), so a test run never
/// reads or writes the real group suite (``resolve(dataArea:realSuite:)``).
///
/// **Another process's change.** Key-value observing of a defaults suite
/// reports changes made by any process, but not for a key whose name holds a
/// dot, which KVO reads as a key path, and the shared keys' names hold dots
/// (`theme.active_theme_id`). So every shared write is followed by a new
/// value for ``changeStampKey``, which has none, and each process observes
/// that one key. When it changes, the process re-reads the shared keys and
/// publishes on ``changes`` the name of each whose value differs from the
/// last it saw. A process's own write is folded into that snapshot before the
/// stamp is written (``noteLocalChange(keys:)``), so it is not published
/// again; only the keys it wrote are folded, so another process's change
/// still waiting for its reload is published when that reload runs.
@MainActor
public final class ApplicationSuiteSharedPreferences {

    /// The dot-free key every shared write bumps, which each process observes.
    public nonisolated static let changeStampKey = "ApplicationSuiteChangeStamp"

    /// The defaults suite the shared values live in.
    public let defaults: UserDefaults

    /// Which keys are shared; only these are read back and published.
    public let sharedKeys: SharedSettingKeys

    private let observer: StampObserver
    private var snapshot: [String: Any] = [:]
    private let changeSubject = PassthroughSubject<String, Never>()

    /// Opens the shared preferences over `defaults` and starts observing the
    /// change stamp.
    public init(defaults: UserDefaults, sharedKeys: SharedSettingKeys = .applicationSuite) {
        self.defaults = defaults
        self.sharedKeys = sharedKeys
        let observer = StampObserver(defaults: defaults)
        self.observer = observer
        snapshot = currentValues()
        observer.start { [weak self] in
            Task { @MainActor in self?.reload() }
        }
    }

    /// The defaults suite for `dataArea`: under a scratch home the suite
    /// named by `dataArea.sharedPreferencesFileURL`'s path, otherwise
    /// `realSuite()`, which is never called under a scratch home.
    ///
    /// Under a scratch home the file's folder (`<area>/Library/Preferences`)
    /// is made first. Left to itself, the preferences system makes
    /// `<area>/Library` on the first write, and when the host and a helper
    /// start together the one that loses that race gets "File exists",
    /// reports the path not accessible, and from then on keeps its writes
    /// to itself and never sees another process's change stamp, so every
    /// change the other app makes is lost in it for its whole run.
    public static func resolve(
        dataArea: ApplicationSuiteDataArea,
        realSuite: () -> UserDefaults?
    ) -> UserDefaults? {
        if dataArea.isTestHome {
            let file = dataArea.sharedPreferencesFileURL
            try? FileManager.default.createDirectory(
                at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
            return UserDefaults(suiteName: file.path)
        }
        return realSuite()
    }

    /// The names of shared keys another process changed, one per change.
    public var changes: AnyPublisher<String, Never> {
        changeSubject.eraseToAnyPublisher()
    }

    /// Call after this process wrote or removed the shared keys `keys`: takes
    /// their new values into the snapshot (so they are not published again),
    /// then writes a new change stamp so every other process re-reads.
    ///
    /// Only `keys` are folded. Another process's change to any other key,
    /// made before this write and not yet reloaded, stays outside the
    /// snapshot, so the next ``reload()`` (its own stamp's, or the one this
    /// stamp starts) still publishes it.
    public func noteLocalChange(keys: [String]) {
        for key in keys where sharedKeys.contains(key) {
            snapshot[key] = defaults.object(forKey: key)
        }
        defaults.set(UUID().uuidString, forKey: Self.changeStampKey)
    }

    /// Re-reads the shared keys and publishes each whose value changed since
    /// the last snapshot. Runs on every change of the stamp; callable
    /// directly to catch up.
    public func reload() {
        let next = currentValues()
        let names = Set(snapshot.keys).union(next.keys)
        let changed = names.filter { !Self.same(snapshot[$0], next[$0]) }.sorted()
        snapshot = next
        changed.forEach { changeSubject.send($0) }
    }

    private func currentValues() -> [String: Any] {
        defaults.dictionaryRepresentation().filter { sharedKeys.contains($0.key) }
    }

    private static func same(_ lhs: Any?, _ rhs: Any?) -> Bool {
        switch (lhs, rhs) {
        case (nil, nil): return true
        case let (left?, right?): return (left as AnyObject).isEqual(right)
        default: return false
        }
    }
}

extension ApplicationSuiteSharedPreferences {

    /// The key-value observer of the change stamp. KVO calls it on whichever
    /// thread the change arrived on; it only hands the news on. It stops
    /// observing when it is released, with the preferences that hold it.
    final class StampObserver: NSObject, @unchecked Sendable {
        private let defaults: UserDefaults
        private var onChange: (@Sendable () -> Void)?
        private var isObserving = false

        init(defaults: UserDefaults) {
            self.defaults = defaults
        }

        /// Starts observing; call once, before any change can matter.
        func start(_ onChange: @escaping @Sendable () -> Void) {
            self.onChange = onChange
            defaults.addObserver(
                self, forKeyPath: ApplicationSuiteSharedPreferences.changeStampKey, options: [.new], context: nil)
            isObserving = true
        }

        deinit {
            if isObserving {
                defaults.removeObserver(self, forKeyPath: ApplicationSuiteSharedPreferences.changeStampKey)
            }
        }

        // Block-based KVO needs a Swift key path, and a defaults key is not one.
        // swiftlint:disable:next block_based_kvo
        override func observeValue(
            forKeyPath keyPath: String?,
            of object: Any?,
            change: [NSKeyValueChangeKey: Any]?,
            context: UnsafeMutableRawPointer?
        ) {
            onChange?()
        }
    }
}
