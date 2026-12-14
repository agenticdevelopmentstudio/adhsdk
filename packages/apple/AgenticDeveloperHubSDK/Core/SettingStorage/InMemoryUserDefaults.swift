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
/// core of it; `TestHomeDefaultsTests` holds that to be true.
/// `register(defaults:)` and `dictionaryRepresentation()` are overridden too:
/// left to `UserDefaults` they would register into, and read back, the app's
/// real search list, so a registered default would never be seen by
/// `object(forKey:)` here and the dictionary would show the owner's domain.
public final class InMemoryUserDefaults: UserDefaults {
    private let lock = NSLock()
    private var values: [String: Any] = [:]
    /// What `register(defaults:)` was given: answered when nothing was
    /// written under the key, never saved, as `UserDefaults`' registration
    /// domain is.
    private var registered: [String: Any] = [:]

    public init() {
        // `nil` names the app's own search list, which only the overrides
        // below ever stand in front of: nothing reaches it through `set`.
        super.init(suiteName: nil)!
    }

    public override func object(forKey defaultName: String) -> Any? {
        lock.withLock { values[defaultName] ?? registered[defaultName] }
    }

    public override func register(defaults registrationDictionary: [String: Any]) {
        lock.withLock { registered.merge(registrationDictionary) { _, new in new } }
    }

    /// The registered defaults overlaid by everything written, as
    /// `UserDefaults` answers it, and nothing from the owner's domain.
    public override func dictionaryRepresentation() -> [String: Any] {
        lock.withLock { registered.merging(values) { _, written in written } }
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
