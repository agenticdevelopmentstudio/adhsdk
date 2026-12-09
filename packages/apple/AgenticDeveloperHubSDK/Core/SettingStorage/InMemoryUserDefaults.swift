import Foundation

/// A `UserDefaults` that keeps every write in memory and saves nothing.
///
/// For a code path that writes its own flags to a `UserDefaults` it was handed
/// (a permission ledger, a migration marker, a file-type list): a copy run under
/// `APP_TEST_HOME` hands it one of these, so it behaves as it does for the
/// owner but never changes the owner's domain, and starts empty each launch.
///
/// Every typed setter (`set(true, forKey:)`, `set(3, forKey:)`) and getter
/// (`bool(forKey:)`, `data(forKey:)`) of `UserDefaults` goes through
/// `set(_:forKey:)` and `object(forKey:)`, so overriding those three is the
/// whole of it; `TestHomeDefaultsTests` holds that to be true.
public final class InMemoryUserDefaults: UserDefaults {
    private let lock = NSLock()
    private var values: [String: Any] = [:]

    public init() {
        // `nil` names the app's own search list, which only the overrides
        // below ever stand in front of: nothing reaches it through `set`.
        super.init(suiteName: nil)!
    }

    public override func object(forKey defaultName: String) -> Any? {
        lock.withLock { values[defaultName] }
    }

    public override func set(_ value: Any?, forKey defaultName: String) {
        lock.withLock { values[defaultName] = value }
    }

    public override func removeObject(forKey defaultName: String) {
        lock.withLock { values[defaultName] = nil }
    }

    /// The keys written so far, for tests.
    public var storedKeys: [String] {
        lock.withLock { values.keys.sorted() }
    }
}
